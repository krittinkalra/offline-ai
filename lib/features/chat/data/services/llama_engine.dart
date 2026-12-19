import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

import '../../../multi_device/data/ggml_backends.dart';
import 'llama_ffi_bindings.dart';

/// One chat message for the engine: role is 'system', 'user' or 'assistant'.
typedef ChatTurn = ({String role, String content});

/// A device the model runs on, and the share of the model it holds.
typedef DeviceShare = ({String name, double share});

/// A helper device's llama.cpp RPC endpoint ("host:port") and its name.
typedef HelperEndpoint = ({String endpoint, String name});

/// Runs llama.cpp in its own isolate, so loading a model or generating a
/// reply never blocks the UI. The model and its KV cache stay in the isolate
/// between messages; each reply only processes what is new in the chat.
class LlamaEngine {
  Isolate? _isolate;
  SendPort? _commands;
  ReceivePort? _replies;
  final _pending = <int, Completer<Object?>>{};
  final _streams = <int, StreamController<String>>{};
  int _nextId = 0;

  Future<void> _start() async {
    if (_commands != null) return;
    final replies = ReceivePort();
    final ready = Completer<SendPort>();
    replies.listen((message) {
      if (message is SendPort) {
        ready.complete(message);
        return;
      }
      final [String kind, int id, Object? data] = message as List;
      switch (kind) {
        case 'token':
          _streams[id]?.add(data! as String);
        case 'done':
          _streams.remove(id)?.close();
          _pending.remove(id)?.complete(data);
        case 'error':
          _streams.remove(id)
            ?..addError(data!)
            ..close();
          _pending.remove(id)?.completeError(data!);
      }
    });
    _replies = replies;
    _isolate = await Isolate.spawn(
      _EngineIsolate.main,
      replies.sendPort,
      debugName: 'llama',
    );
    _commands = await ready.future;
  }

  Future<Object?> _call(String kind, [Object? data]) async {
    await _start();
    final id = _nextId++;
    final done = Completer<Object?>();
    _pending[id] = done;
    _commands!.send([kind, id, data]);
    return done.future;
  }

  /// Loads the model, replacing any model already loaded. With [helpers],
  /// the model's layers are split between this device and them, in
  /// proportion to their memory. Returns how the model was split.
  Future<List<DeviceShare>> load(
    String modelPath, {
    List<HelperEndpoint> helpers = const [],
  }) async {
    final plan = await _call('load', [
      modelPath,
      [
        for (final h in helpers) [h.endpoint, h.name],
      ],
    ]);
    return [
      for (final [String name, double share] in (plan! as List).cast<List>())
        (name: name, share: share),
    ];
  }

  /// Frees the model and its context.
  Future<void> unload() async {
    if (_commands == null) return;
    await _call('unload');
  }

  /// Streams the assistant's reply to [chat] (which ends with the user's
  /// message), piece by piece.
  Stream<String> generate(List<ChatTurn> chat, {int maxTokens = 1024}) {
    final id = _nextId++;
    final controller = StreamController<String>(
      onCancel: () => _commands?.send(['cancel', id, null]),
    );
    _streams[id] = controller;
    _start().then(
      (_) => _commands!.send([
        'generate',
        id,
        [
          [
            for (final t in chat) [t.role, t.content],
          ],
          maxTokens,
        ],
      ]),
      onError: (Object e) {
        _streams.remove(id)
          ?..addError(e)
          ..close();
      },
    );
    return controller.stream;
  }

  /// Stops the reply being generated, if any.
  void cancel() => _commands?.send(['cancel', -1, null]);

  /// Gives up on the isolate without waiting for it, for when a helper
  /// device has gone: the isolate may be stuck in a call to it for good.
  /// Its memory is not freed until the app quits.
  void abandon(String reason) {
    for (final s in _streams.values) {
      s
        ..addError(reason)
        ..close();
    }
    for (final p in _pending.values) {
      p.completeError(reason);
    }
    _streams.clear();
    _pending.clear();
    _isolate?.kill(priority: Isolate.immediate);
    _replies?.close();
    _isolate = null;
    _commands = null;
    _replies = null;
  }

  Future<void> dispose() async {
    final commands = _commands;
    if (commands != null) {
      try {
        await _call('exit').timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('llama engine did not exit cleanly: $e');
      }
    }
    _isolate?.kill(priority: Isolate.immediate);
    _replies?.close();
    _isolate = null;
    _commands = null;
    _replies = null;
  }
}

final class _ChatMessage extends Struct {
  external Pointer<Utf8> role;
  external Pointer<Utf8> content;
}

final class _SamplerChainParams extends Struct {
  @Bool()
  external bool noPerf;
}

/// Everything below runs inside the engine isolate.
class _EngineIsolate {
  _EngineIsolate(this._out);

  final SendPort _out;
  final _lib = LlamaFFI.library;

  Pointer<Void> _model = nullptr;
  Pointer<Void> _vocab = nullptr;
  Pointer<Void> _ctx = nullptr;
  int _nCtx = 0;

  /// Tokens currently held in the KV cache, in order.
  final _cached = <int>[];

  /// Id of the reply being generated, and whether it was cancelled.
  int? _generating;
  bool _cancelled = false;

  static void main(SendPort out) {
    final commands = ReceivePort();
    out.send(commands.sendPort);
    final engine = _EngineIsolate(out);
    // One command at a time, except 'cancel', which must reach a reply
    // that is still being generated.
    var queue = Future<void>.value();
    commands.listen((message) {
      final [String kind, int id, Object? data] = message as List;
      if (kind == 'cancel') {
        engine._cancel(id);
      } else {
        queue = queue.then((_) => engine._handle(kind, id, data, commands));
      }
    });
  }

  Future<void> _handle(
    String kind,
    int id,
    Object? data,
    ReceivePort commands,
  ) async {
    try {
      Object? result;
      switch (kind) {
        case 'load':
          final [String path, List helpers] = data! as List;
          result = _load(path, [
            for (final [String endpoint, String name] in helpers.cast<List>())
              (endpoint: endpoint, name: name),
          ]);
        case 'unload':
          _unload();
        case 'generate':
          final [List chat, int maxTokens] = data! as List;
          await _generate(id, [
            for (final [String role, String content] in chat.cast<List>())
              (role: role, content: content),
          ], maxTokens);
        case 'exit':
          _unload();
          _lib.lookupFunction<Void Function(), void Function()>(
            'llama_backend_free',
          )();
          _out.send(['done', id, null]);
          commands.close();
          return;
      }
      _out.send(['done', id, result]);
    } catch (e) {
      _out.send(['error', id, e.toString()]);
    }
  }

  void _cancel(int id) {
    if (id == -1 || id == _generating) _cancelled = true;
  }

  // ---- model and context ----

  late final _modelDefaultParams = _lib
      .lookupFunction<LlamaModelParams Function(), LlamaModelParams Function()>(
        'llama_model_default_params',
      );
  late final _loadFromFile = _lib.lookupFunction<
    Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
    Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
  >('llama_model_load_from_file');
  late final _modelFree = _lib.lookupFunction<
    Void Function(Pointer<Void>),
    void Function(Pointer<Void>)
  >('llama_model_free');
  late final _getVocab = _lib.lookupFunction<
    Pointer<Void> Function(Pointer<Void>),
    Pointer<Void> Function(Pointer<Void>)
  >('llama_model_get_vocab');
  late final _nCtxTrain = _lib.lookupFunction<
    Int32 Function(Pointer<Void>),
    int Function(Pointer<Void>)
  >('llama_model_n_ctx_train');
  late final _contextDefaultParams = _lib.lookupFunction<
    LlamaContextParams Function(),
    LlamaContextParams Function()
  >('llama_context_default_params');
  late final _initFromModel = _lib.lookupFunction<
    Pointer<Void> Function(Pointer<Void>, LlamaContextParams),
    Pointer<Void> Function(Pointer<Void>, LlamaContextParams)
  >('llama_init_from_model');
  late final _free = _lib.lookupFunction<
    Void Function(Pointer<Void>),
    void Function(Pointer<Void>)
  >('llama_free');
  late final _getNCtx = _lib.lookupFunction<
    Uint32 Function(Pointer<Void>),
    int Function(Pointer<Void>)
  >('llama_n_ctx');
  late final _maxDevices = _lib.lookupFunction<Size Function(), int Function()>(
    'llama_max_devices',
  );

  /// Returns the split as [[name, share], ...].
  List<List<Object>> _load(String path, List<HelperEndpoint> helpers) {
    _unload();
    final params = _modelDefaultParams();
    // Stability-first for App Store review: no Metal offload on macOS.
    // (localDevice() is the CPU there, so splits below follow suit.)
    if (Platform.isMacOS) params.n_gpu_layers = 0;

    var plan = <List<Object>>[
      ['This device', 1.0],
    ];
    Pointer<Pointer<Void>> devices = nullptr;
    Pointer<Float> split = nullptr;
    final cPath = path.toNativeUtf8();
    try {
      if (helpers.isNotEmpty) {
        final ggml = GgmlBackends();
        final local = ggml.localDevice();
        final localUsesGpu = !ggml.isCpu(local);

        // What each device can hold: most of a GPU's free memory, or half
        // the RAM of a CPU. CPUs report all RAM as free, which is also how
        // a helper serving its CPU shows up (RPC devices all look like GPUs).
        double usable(Pointer<Void> dev) {
          final m = ggml.memory(dev);
          if (ggml.isCpu(dev) || m.free >= m.total) return m.total * 0.5;
          return [m.free, m.total * 0.75].reduce((a, b) => a < b ? a : b) * 1.0;
        }

        final remote = <Pointer<Void>>[];
        final names = <String>[];
        for (final h in helpers) {
          for (final dev in ggml.addRpcServer(h.endpoint)) {
            remote.add(dev);
            names.add(h.name);
          }
        }
        final localCap =
            localUsesGpu ? usable(local) : ggml.memory(local).total * 0.5;
        final caps = [for (final d in remote) usable(d)];
        final total = caps.fold(localCap, (a, b) => a + b);

        // llama.cpp splits layers across the listed devices by these
        // weights; whatever is not offloaded stays on this device's CPU.
        final listed = [if (localUsesGpu) local, ...remote];
        final weights = [if (localUsesGpu) localCap, ...caps];
        devices = calloc<Pointer<Void>>(listed.length + 1);
        for (var i = 0; i < listed.length; i++) {
          devices[i] = listed[i];
        }
        split = calloc<Float>(_maxDevices());
        for (var i = 0; i < weights.length; i++) {
          split[i] = weights[i] / total;
        }
        params
          ..devices = devices.cast()
          ..tensor_split = split
          ..n_gpu_layers =
              localUsesGpu
                  ? 999
                  : (_layerCount(cPath) * (total - localCap) / total)
                      .round()
                      .clamp(1, 999);
        plan = [
          ['This device', localCap / total],
          for (var i = 0; i < remote.length; i++) [names[i], caps[i] / total],
        ];
      }
      _model = _loadFromFile(cPath, params);
    } finally {
      malloc.free(cPath);
      if (devices != nullptr) calloc.free(devices);
      if (split != nullptr) calloc.free(split);
    }
    if (_model == nullptr) {
      throw Exception('Could not load ${path.split('/').last}');
    }
    _vocab = _getVocab(_model);

    final threads = (Platform.numberOfProcessors ~/ 2).clamp(2, 8);
    final ctxParams =
        _contextDefaultParams()
          ..n_ctx = _nCtxTrain(_model).clamp(512, 4096)
          ..n_batch = 512
          ..n_ubatch = 512
          ..n_threads = threads
          ..n_threads_batch = threads;
    _ctx = _initFromModel(_model, ctxParams);
    if (_ctx == nullptr) {
      _unload();
      throw Exception('Not enough memory to run this model');
    }
    _nCtx = _getNCtx(_ctx);
    debugPrint('llama: loaded ${path.split('/').last}, context $_nCtx');
    return plan;
  }

  late final _metaValStr = _lib.lookupFunction<
    Int32 Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, Size),
    int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>, int)
  >('llama_model_meta_val_str');

  /// The model's layer count, read without loading its weights. A
  /// vocab-only load skips the hyperparameters but keeps the file's
  /// metadata, which has "<architecture>.block_count".
  int _layerCount(Pointer<Utf8> path) {
    final params = _modelDefaultParams()..vocab_only = 1;
    final model = _loadFromFile(path, params);
    if (model == nullptr) return 32;
    String? meta(String key) {
      final cKey = key.toNativeUtf8();
      final buf = malloc<Uint8>(128).cast<Utf8>();
      try {
        final n = _metaValStr(model, cKey, buf, 128);
        return n < 0 ? null : buf.toDartString();
      } finally {
        malloc.free(cKey);
        malloc.free(buf);
      }
    }

    try {
      final arch = meta('general.architecture');
      return int.tryParse(meta('$arch.block_count') ?? '') ?? 32;
    } finally {
      _modelFree(model);
    }
  }

  void _unload() {
    if (_ctx != nullptr) _free(_ctx);
    if (_model != nullptr) _modelFree(_model);
    _ctx = nullptr;
    _model = nullptr;
    _vocab = nullptr;
    _cached.clear();
  }

  // ---- prompt ----

  late final _chatTemplate = _lib.lookupFunction<
    Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>),
    Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>)
  >('llama_model_chat_template');
  late final _applyTemplate = _lib.lookupFunction<
    Int32 Function(
      Pointer<Utf8>,
      Pointer<_ChatMessage>,
      Size,
      Bool,
      Pointer<Utf8>,
      Int32,
    ),
    int Function(
      Pointer<Utf8>,
      Pointer<_ChatMessage>,
      int,
      bool,
      Pointer<Utf8>,
      int,
    )
  >('llama_chat_apply_template');
  late final _tokenize = _lib.lookupFunction<
    Int32 Function(
      Pointer<Void>,
      Pointer<Utf8>,
      Int32,
      Pointer<Int32>,
      Int32,
      Bool,
      Bool,
    ),
    int Function(
      Pointer<Void>,
      Pointer<Utf8>,
      int,
      Pointer<Int32>,
      int,
      bool,
      bool,
    )
  >('llama_tokenize');

  /// Formats the chat with the model's own chat template (ChatML if the
  /// model has none llama.cpp knows).
  String _render(List<ChatTurn> chat) {
    String? apply(Pointer<Utf8> template) {
      final messages = calloc<_ChatMessage>(chat.length);
      final strings = <Pointer<Utf8>>[];
      try {
        for (var i = 0; i < chat.length; i++) {
          final role = chat[i].role.toNativeUtf8();
          final content = chat[i].content.toNativeUtf8();
          strings.addAll([role, content]);
          messages[i]
            ..role = role
            ..content = content;
        }
        var size = 4096;
        while (true) {
          final buf = malloc<Uint8>(size).cast<Utf8>();
          try {
            final n = _applyTemplate(
              template,
              messages,
              chat.length,
              true,
              buf,
              size,
            );
            if (n < 0) return null;
            if (n <= size) return buf.toDartString(length: n);
            size = n;
          } finally {
            malloc.free(buf);
          }
        }
      } finally {
        strings.forEach(malloc.free);
        calloc.free(messages);
      }
    }

    final own = _chatTemplate(_model, nullptr);
    final rendered = own == nullptr ? null : apply(own);
    if (rendered != null) return rendered;
    final chatml = 'chatml'.toNativeUtf8();
    try {
      return apply(chatml)!;
    } finally {
      malloc.free(chatml);
    }
  }

  List<int> _tokens(String text) {
    final cText = text.toNativeUtf8();
    final len = cText.length;
    var cap = len + 16;
    try {
      while (true) {
        final buf = malloc<Int32>(cap);
        try {
          final n = _tokenize(_vocab, cText, len, buf, cap, true, true);
          if (n >= 0) return List<int>.of(buf.asTypedList(n));
          cap = -n;
        } finally {
          malloc.free(buf);
        }
      }
    } finally {
      malloc.free(cText);
    }
  }

  // ---- generation ----

  late final _getMemory = _lib.lookupFunction<
    Pointer<Void> Function(Pointer<Void>),
    Pointer<Void> Function(Pointer<Void>)
  >('llama_get_memory');
  late final _seqRm = _lib.lookupFunction<
    Bool Function(Pointer<Void>, Int32, Int32, Int32),
    bool Function(Pointer<Void>, int, int, int)
  >('llama_memory_seq_rm');
  late final _memoryClear = _lib.lookupFunction<
    Void Function(Pointer<Void>, Bool),
    void Function(Pointer<Void>, bool)
  >('llama_memory_clear');
  late final _batchGetOne = _lib.lookupFunction<
    LlamaBatch Function(Pointer<Int32>, Int32),
    LlamaBatch Function(Pointer<Int32>, int)
  >('llama_batch_get_one');
  late final _decode = _lib.lookupFunction<
    Int32 Function(Pointer<Void>, LlamaBatch),
    int Function(Pointer<Void>, LlamaBatch)
  >('llama_decode');
  late final _isEog = _lib.lookupFunction<
    Bool Function(Pointer<Void>, Int32),
    bool Function(Pointer<Void>, int)
  >('llama_vocab_is_eog');
  late final _tokenToPiece = _lib.lookupFunction<
    Int32 Function(Pointer<Void>, Int32, Pointer<Uint8>, Int32, Int32, Bool),
    int Function(Pointer<Void>, int, Pointer<Uint8>, int, int, bool)
  >('llama_token_to_piece');

  late final _chainParams = _lib.lookupFunction<
    _SamplerChainParams Function(),
    _SamplerChainParams Function()
  >('llama_sampler_chain_default_params');
  late final _chainInit = _lib.lookupFunction<
    Pointer<Void> Function(_SamplerChainParams),
    Pointer<Void> Function(_SamplerChainParams)
  >('llama_sampler_chain_init');
  late final _chainAdd = _lib.lookupFunction<
    Void Function(Pointer<Void>, Pointer<Void>),
    void Function(Pointer<Void>, Pointer<Void>)
  >('llama_sampler_chain_add');
  late final _penalties = _lib.lookupFunction<
    Pointer<Void> Function(Int32, Float, Float, Float),
    Pointer<Void> Function(int, double, double, double)
  >('llama_sampler_init_penalties');
  late final _topK = _lib.lookupFunction<
    Pointer<Void> Function(Int32),
    Pointer<Void> Function(int)
  >('llama_sampler_init_top_k');
  late final _topP = _lib.lookupFunction<
    Pointer<Void> Function(Float, Size),
    Pointer<Void> Function(double, int)
  >('llama_sampler_init_top_p');
  late final _temp = _lib.lookupFunction<
    Pointer<Void> Function(Float),
    Pointer<Void> Function(double)
  >('llama_sampler_init_temp');
  late final _dist = _lib.lookupFunction<
    Pointer<Void> Function(Uint32),
    Pointer<Void> Function(int)
  >('llama_sampler_init_dist');
  late final _sample = _lib.lookupFunction<
    Int32 Function(Pointer<Void>, Pointer<Void>, Int32),
    int Function(Pointer<Void>, Pointer<Void>, int)
  >('llama_sampler_sample');
  late final _samplerFree = _lib.lookupFunction<
    Void Function(Pointer<Void>),
    void Function(Pointer<Void>)
  >('llama_sampler_free');

  Pointer<Void> _newSampler() {
    final chain = _chainInit(_chainParams());
    _chainAdd(chain, _penalties(64, 1.1, 0, 0));
    _chainAdd(chain, _topK(40));
    _chainAdd(chain, _topP(0.9, 1));
    _chainAdd(chain, _temp(0.7));
    _chainAdd(chain, _dist(0xFFFFFFFF));
    return chain;
  }

  /// Decodes [tokens] after what is already cached, in batches.
  void _feed(List<int> tokens) {
    const step = 512;
    for (var i = 0; i < tokens.length; i += step) {
      final chunk = tokens.sublist(i, (i + step).clamp(0, tokens.length));
      final buf = malloc<Int32>(chunk.length);
      try {
        buf.asTypedList(chunk.length).setAll(0, chunk);
        final rc = _decode(_ctx, _batchGetOne(buf, chunk.length));
        if (rc != 0) throw Exception('llama_decode failed ($rc)');
      } finally {
        malloc.free(buf);
      }
      _cached.addAll(chunk);
    }
  }

  Future<void> _generate(int id, List<ChatTurn> chat, int maxTokens) async {
    if (_ctx == nullptr) throw Exception('No model loaded');
    _generating = id;
    _cancelled = false;

    // Drop the oldest messages until the chat fits, keeping room to reply.
    var turns = List.of(chat);
    var tokens = _tokens(_render(turns));
    final budget = _nCtx - maxTokens.clamp(0, _nCtx ~/ 2);
    while (tokens.length > budget) {
      final first = turns.indexWhere((t) => t.role != 'system');
      if (first < 0 || first == turns.length - 1) {
        throw Exception('That message is too long for this model');
      }
      turns.removeAt(first);
      tokens = _tokens(_render(turns));
    }

    // Reuse the KV cache for the part of the chat it already holds.
    var keep = 0;
    while (keep < _cached.length &&
        keep < tokens.length &&
        _cached[keep] == tokens[keep]) {
      keep++;
    }
    if (keep == tokens.length) keep--; // Need fresh logits for the reply.
    if (!_seqRm(_getMemory(_ctx), -1, keep, -1)) {
      _memoryClear(_getMemory(_ctx), true);
      keep = 0;
    }
    _cached.length = keep;
    _feed(tokens.sublist(keep));

    final sampler = _newSampler();
    final piece = malloc<Uint8>(256);
    final pending = <int>[];
    try {
      for (var n = 0; n < maxTokens && !_cancelled; n++) {
        if (_cached.length >= _nCtx) break;
        final token = _sample(sampler, _ctx, -1);
        if (_isEog(_vocab, token)) break;

        final len = _tokenToPiece(_vocab, token, piece, 256, 0, false);
        if (len > 0) {
          pending.addAll(piece.asTypedList(len));
          final text = _completeUtf8(pending);
          if (text.isNotEmpty) _out.send(['token', id, text]);
        }
        _feed([token]);
        // Lets a 'cancel' message in between tokens.
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      malloc.free(piece);
      _samplerFree(sampler);
      _generating = null;
    }
  }

  /// Takes the complete UTF-8 characters off the front of [bytes]; a
  /// character split across tokens waits for the rest of its bytes.
  static String _completeUtf8(List<int> bytes) {
    var end = bytes.length;
    // Step back over a trailing incomplete sequence, if there is one.
    for (var i = bytes.length - 1; i >= 0 && i >= bytes.length - 3; i--) {
      final b = bytes[i];
      if (b & 0xC0 == 0x80) continue; // continuation byte
      final need =
          b >= 0xF0
              ? 4
              : b >= 0xE0
              ? 3
              : b >= 0xC0
              ? 2
              : 1;
      if (bytes.length - i < need) end = i;
      break;
    }
    final text = utf8.decode(bytes.sublist(0, end), allowMalformed: true);
    bytes.removeRange(0, end);
    return text;
  }
}
