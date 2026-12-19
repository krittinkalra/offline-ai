import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../multi_device/data/ggml_backends.dart';
import '../../../multi_device/data/helper_session.dart';
import '../../domain/entities/message.dart' as app;
import '../../domain/services/local_model_service_interface.dart';
import 'llama_engine.dart';
import 'llama_ffi_bindings.dart' show LlamaFFI;

/// Local chat on iOS, macOS and Android through the bundled llama.cpp.
///
/// The model is loaded on the first message (in a background isolate, see
/// [LlamaEngine]) and stays loaded, with its KV cache, between messages.
/// With helper devices paired (see [HelperSession]) it is split across them.
class LocalModelServiceImpl implements LocalModelServiceInterface {
  LocalModelServiceImpl({HelperSession? helpers})
    : _helpers = helpers ?? HelperSession() {
    _helpers.onHelperLost = _onHelperLost;
  }

  // Completion marker to signal end of response
  static const String completionMarker = "<<DONE>>";

  final HelperSession _helpers;
  var _engine = LlamaEngine();
  StreamController<String>? _responseController;
  StreamSubscription<String>? _reply;

  /// The model the user picked, and the one the engine has loaded (with
  /// the helper set it was loaded for).
  String? _modelPath;
  String? _loadedPath;
  int? _loadedHelpers;
  bool _isDisposing = false;

  @override
  Stream<String> get responseStream {
    _responseController ??= StreamController<String>.broadcast();
    return _responseController!.stream;
  }

  @override
  bool get isModelLoaded => _modelPath != null;

  @override
  Future<bool> loadModel(String modelPath) async {
    await cancelCurrentRequest();
    if (_responseController == null || _responseController!.isClosed) {
      _responseController = StreamController<String>.broadcast();
    }
    try {
      if (!await File(modelPath).exists()) {
        throw Exception(
          'Model file not found: ${modelPath.split('/').last}\n\n'
          'The saved model path is invalid. Please:\n'
          '1. Go to Settings → Select Model\n'
          '2. Choose a model file from your device\n'
          '3. Or download a model using the Download Manager',
        );
      }
      if (!LlamaFFI.isAvailable) {
        throw Exception(
          'The bundled llama.cpp library could not be loaded. '
          'Rebuild the app so it is packaged, then try again.',
        );
      }
      if (modelPath != _loadedPath) {
        await _engine.unload();
        _loadedPath = null;
        _helpers.split.value = const [];
      }
      _modelPath = modelPath;
      return true;
    } catch (e) {
      debugPrint('Error loading model: $e');
      _modelPath = null;
      _responseController?.addError(
        'Failed to load model: $e\n\n'
        'Remote APIs (OpenAI, Claude, AI4Chat) are still available!',
      );
      return false;
    }
  }

  @override
  Future<void> cancelCurrentRequest() async {
    _engine.cancel();
    await _reply?.cancel();
    _reply = null;
  }

  @override
  Future<void> sendMessages(List<app.Message> messages) async {
    if (_isDisposing) {
      _responseController?.addError('Model service is shutting down');
      return;
    }
    final path = _modelPath;
    if (path == null) {
      _responseController?.addError('Model not loaded');
      return;
    }
    await cancelCurrentRequest();
    try {
      if (_loadedPath != path || _loadedHelpers != _helpers.version) {
        final helpers = [
          for (final l in _helpers.links)
            (endpoint: l.endpoint, name: l.helper.name),
        ];
        // Only after helpers were used, so models that ran alone before
        // keep doing so.
        if (helpers.isEmpty && _helpers.version > 0) _checkFitsAlone(path);
        _loadedPath = null;
        _helpers.split.value = await _engine.load(path, helpers: helpers);
        _loadedPath = path;
        _loadedHelpers = _helpers.version;
      }
    } catch (e) {
      _responseController?.addError(
        'Inference error: $e\n\n'
        'Remote APIs (OpenAI, Claude, AI4Chat) are still available!',
      );
      return;
    }

    final chat = [
      for (final m in messages)
        if (m.content.trim().isNotEmpty)
          (role: m.role.name, content: m.content),
    ];
    _reply = _engine
        .generate(chat)
        .listen(
          (text) => _responseController?.add(text),
          onError:
              (Object e) =>
                  _responseController?.addError('Inference error: $e'),
          onDone: () => _responseController?.add('\n$completionMarker'),
        );
  }

  /// Without helpers, a model much bigger than this device's memory would
  /// get the app killed, so refuse it with an explanation instead.
  void _checkFitsAlone(String path) {
    final ggml = GgmlBackends();
    final room = ggml.memory(ggml.localDevice()).total * 0.8;
    if (File(path).lengthSync() > room) {
      throw Exception(
        'This model is too big for this device on its own. Pair a helper '
        'device in Settings → Multiple devices, or pick a smaller model.',
      );
    }
  }

  void _onHelperLost(HelperLink link) {
    if (_loadedPath == null) return;
    debugPrint('Helper lost: restarting the engine without it');
    // The engine may be waiting on the helper forever; start a new one.
    _engine.abandon(
      '${link.helper.name} disconnected. Send your message again to '
      'continue without it.',
    );
    _engine = LlamaEngine();
    _reply = null;
    _loadedPath = null;
    _helpers.split.value = const [];
  }

  @override
  void dispose() {
    if (_isDisposing) return;
    _isDisposing = true;
    _reply?.cancel();
    _engine.dispose();
    _modelPath = null;
    _loadedPath = null;
    if (_responseController != null && !_responseController!.isClosed) {
      _responseController!.close();
      _responseController = null;
    }
  }
}
