import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';

import '../../chat/data/services/llama_engine.dart' show DeviceShare;
import 'pairing.dart';
import 'share_service.dart';

/// A device offering to help, found on the network or typed in.
class HelperDevice {
  const HelperDevice({
    required this.name,
    required this.host,
    required this.port,
    this.ramMb,
  });

  final String name;
  final String host;
  final int port;
  final int? ramMb;

  String get address => '$host:$port';
}

/// The helpers this device is using, plus the ones it can see.
///
/// Each paired helper gets a [HelperLink]: a proxy on 127.0.0.1 that
/// llama.cpp's RPC client connects to, which pairs with the helper and pipes
/// the traffic through.
class HelperSession extends ChangeNotifier {
  final found = <HelperDevice>[];
  final links = <HelperLink>[];

  /// Bumped whenever the set of helpers changes, so the model is reloaded.
  int version = 0;

  /// The devices the loaded model runs on, set by the chat service.
  final split = ValueNotifier<List<DeviceShare>>(const []);

  /// Called when a helper in use disconnects.
  void Function(HelperLink link)? onHelperLost;

  BonsoirDiscovery? _discovery;

  bool isUsing(HelperDevice d) =>
      links.any((l) => l.helper.address == d.address);

  Future<void> startDiscovery() async {
    if (_discovery != null) return;
    final discovery = BonsoirDiscovery(type: Pairing.serviceType);
    _discovery = discovery;
    try {
      await discovery.initialize();
      discovery.eventStream!.listen((event) {
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent():
            event.service.resolve(discovery.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent():
            final s = event.service;
            // This device's own broadcast, when it is sharing too.
            if (s.attributes['id'] == ShareService.instanceId) return;
            final host =
                s.hostAddresses
                    .where(
                      (a) =>
                          InternetAddress.tryParse(a)?.type ==
                          InternetAddressType.IPv4,
                    )
                    .firstOrNull;
            if (host == null) return;
            found.removeWhere((d) => d.name == s.name);
            found.add(
              HelperDevice(
                name: s.name,
                host: host,
                port: s.port,
                ramMb: int.tryParse(s.attributes['ram'] ?? ''),
              ),
            );
            notifyListeners();
          case BonsoirDiscoveryServiceLostEvent():
            found.removeWhere((d) => d.name == event.service.name);
            notifyListeners();
          default:
            break;
        }
      });
      await discovery.start();
    } catch (e) {
      debugPrint('Helper discovery unavailable: $e');
    }
  }

  Future<void> stopDiscovery() async {
    final discovery = _discovery;
    _discovery = null;
    found.clear();
    try {
      await discovery?.stop();
    } catch (_) {}
  }

  /// Checks [code] with the helper, then starts using it.
  /// Throws a [PairingException] or [SocketException] if that fails.
  Future<void> add(HelperDevice helper, String code) async {
    if (isUsing(helper)) return;
    final link = HelperLink(helper, code, _lost);
    await link.open();
    links.add(link);
    version++;
    notifyListeners();
  }

  Future<void> remove(HelperLink link) async {
    links.remove(link);
    version++;
    notifyListeners();
    // Closed only once the model that used it has been unloaded.
    unawaited(Future<void>.delayed(const Duration(minutes: 1), link.close));
  }

  void _lost(HelperLink link) {
    if (!links.remove(link)) return;
    version++;
    notifyListeners();
    onHelperLost?.call(link);
  }

  @override
  void dispose() {
    stopDiscovery();
    for (final l in links) {
      l.close();
    }
    super.dispose();
  }
}

/// A local entry point to one helper. llama.cpp connects to [endpoint].
class HelperLink {
  HelperLink(this.helper, this._code, this._onLost);

  final HelperDevice helper;
  final String _code;
  final void Function(HelperLink) _onLost;
  ServerSocket? _local;
  final _sockets = <Socket>{};
  bool _lost = false;
  bool _closed = false;

  String get endpoint => '127.0.0.1:${_local!.port}';

  Future<void> open() async {
    // Check the code before llama.cpp relies on this helper.
    final test = await _connect();
    try {
      await Pairing.connectToHelper(test, _code);
    } finally {
      test.destroy();
    }
    _local = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _local!.listen(_onLocal);
  }

  Future<Socket> _connect() async {
    final remote = await Socket.connect(
      helper.host,
      helper.port,
      timeout: const Duration(seconds: 5),
    );
    try {
      remote.setOption(SocketOption.tcpNoDelay, true);
      // Write errors land on done; reads already report a dropped helper.
      remote.done.ignore();
      return remote;
    } catch (_) {
      remote.destroy();
      rethrow;
    }
  }

  Future<void> _onLocal(Socket local) async {
    local.setOption(SocketOption.tcpNoDelay, true);
    local.done.ignore();
    _sockets.add(local);
    Socket? remote;
    var localClosed = false;
    try {
      remote = await _connect();
      _sockets.add(remote);
      final reader = await Pairing.connectToHelper(remote, _code);
      final r = remote;
      // llama.cpp → helper, flushing before reading more so a large upload
      // (the model's weights) is not buffered in memory.
      late final StreamSubscription<List<int>> up;
      up = local.listen(
        (data) {
          if (_lost || _closed) return;
          r.add(data);
          up.pause(r.flush().catchError((_) => _dropped()));
        },
        onError: (_) {},
        onDone: () {
          localClosed = true;
          r.destroy();
        },
      );
      // helper → llama.cpp
      await local.addStream(reader.rest());
      if (!localClosed) _dropped();
    } catch (e) {
      if (localClosed) return;
      debugPrint('Helper ${helper.name} unreachable: $e');
      _dropped();
    }
  }

  /// The helper went away. llama.cpp aborts the whole app if an RPC call
  /// fails, so the local side is left open but silent: the call waits
  /// forever on the engine's isolate, which is then abandoned.
  void _dropped() {
    if (_lost || _closed) return;
    debugPrint('Helper ${helper.name} disconnected');
    _lost = true;
    _onLost(this);
  }

  Future<void> close() async {
    _closed = true;
    await _local?.close();
    for (final s in _sockets) {
      s.destroy();
    }
    _sockets.clear();
  }
}
