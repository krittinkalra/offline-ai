import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'ggml_backends.dart';
import 'pairing.dart';

/// "Share this device": lends this device's memory and compute to a main
/// device on the same Wi-Fi.
///
/// llama.cpp's RPC server has no authentication, so it only listens on
/// 127.0.0.1. Other devices reach it through a proxy on [Pairing.port] that
/// first runs the pairing handshake. Stopping closes the proxy; the RPC
/// server itself cannot be stopped and stays idle until the app quits.
class ShareService extends ChangeNotifier {
  static int? _rpcPort;

  ServerSocket? _server;
  BonsoirBroadcast? _broadcast;
  final _connections = <Socket>{};
  final _failures = <DateTime>[];

  bool get isSharing => _server != null;
  int? get port => _server?.port;
  String? code;
  String? error;

  /// Set while the first start loads the compute engine.
  bool starting = false;

  /// Address of the main device using this one, if any.
  String? connectedTo;

  static String deviceName =
      Platform.localHostname.replaceAll(RegExp(r'\.local$'), '');

  /// Identifies this app run in its broadcast, so discovery on the same
  /// device can skip it. Bonjour may rename the service, so names won't do.
  static final instanceId =
      List.generate(8, (_) => Random.secure().nextInt(16).toRadixString(16)).join();

  /// On Android the hostname is "localhost", so ask the platform for the
  /// device's name. Call once at startup.
  static Future<void> loadDeviceName() async {
    if (!Platform.isAndroid) return;
    try {
      final name = await const MethodChannel('offline_ai/device')
          .invokeMethod<String>('name');
      if (name != null && name.isNotEmpty) deviceName = name;
    } catch (e) {
      debugPrint('Could not read the device name: $e');
    }
  }

  Future<void> start() async {
    if (isSharing || starting) return;
    error = null;
    starting = true;
    notifyListeners();
    try {
      _rpcPort ??= await _startRpcServer();
      ServerSocket server;
      try {
        server = await ServerSocket.bind(InternetAddress.anyIPv4, Pairing.port);
      } on SocketException {
        server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      }
      _server = server;
      code = Pairing.newCode();
      server.listen(_onMainDevice);

      await _advertise(server.port);
      // Phones stop serving when the screen locks.
      await WakelockPlus.enable().catchError((Object e) {
        debugPrint('Could not keep the screen on: $e');
      });
    } catch (e) {
      error = 'Could not start sharing: $e';
      await stop();
    }
    starting = false;
    notifyListeners();
  }

  Future<void> stop() async {
    await _server?.close();
    _server = null;
    for (final c in _connections.toList()) {
      c.destroy();
    }
    _connections.clear();
    connectedTo = null;
    code = null;
    try {
      await _broadcast?.stop();
    } catch (_) {}
    _broadcast = null;
    await WakelockPlus.disable().catchError((_) {});
    notifyListeners();
  }

  /// Lets main devices find this one. Pairing by address still works
  /// without it.
  Future<void> _advertise(int port) async {
    try {
      final memory = GgmlBackends().memory(GgmlBackends().localDevice());
      final broadcast = BonsoirBroadcast(
        service: BonsoirService(
          name: deviceName,
          type: Pairing.serviceType,
          port: port,
          attributes: {
            'v': '1',
            'ram': '${memory.total >> 20}',
            'id': instanceId,
          },
        ),
      );
      debugPrint('Bonjour: initializing');
      await broadcast.initialize();
      // Failures arrive as events, not exceptions.
      broadcast.eventStream?.listen((event) => debugPrint('Bonjour: $event'));
      debugPrint('Bonjour: starting');
      await broadcast.start();
      debugPrint('Bonjour: start returned');
      _broadcast = broadcast;
    } catch (e) {
      debugPrint('Could not advertise this device: $e');
    }
  }

  Future<void> _onMainDevice(Socket main) async {
    final now = DateTime.now();
    _failures.removeWhere((t) => now.difference(t).inMinutes >= 1);
    if (_failures.length >= 5) {
      // Too many wrong codes: refuse for a while.
      main.destroy();
      return;
    }
    main.setOption(SocketOption.tcpNoDelay, true);
    // A write to a socket the other side has reset fails here, not where it
    // was written; reads already report the dropped connection.
    main.done.ignore();
    _connections.add(main);
    Socket? rpc;
    try {
      final reader = await Pairing.acceptMain(main, code ?? '');
      if (reader == null) {
        _failures.add(now);
        await Future<void>.delayed(const Duration(seconds: 1));
        main.destroy();
        return;
      }
      rpc = await Socket.connect(InternetAddress.loopbackIPv4, _rpcPort!);
      rpc.setOption(SocketOption.tcpNoDelay, true);
      rpc.done.ignore();
      connectedTo = main.remoteAddress.address;
      notifyListeners();
      await Future.any([rpc.addStream(reader.rest()), main.addStream(rpc)]);
    } catch (e) {
      debugPrint('Shared connection ended: $e');
    } finally {
      rpc?.destroy();
      main.destroy();
      _connections.remove(main);
      if (_connections.isEmpty && connectedTo != null) {
        connectedTo = null;
        notifyListeners();
      }
    }
  }

  static Future<int> _startRpcServer() async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    final threads = (Platform.numberOfProcessors ~/ 2).clamp(2, 8);
    await Isolate.spawn(_serve, (port, threads), debugName: 'rpc-server');
    // Wait until it accepts connections. The first start can take a while:
    // loading the library compiles Metal shaders (about 15 s on an M4).
    for (var i = 0; i < 600; i++) {
      try {
        final s = await Socket.connect(InternetAddress.loopbackIPv4, port);
        s.destroy();
        return port;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    throw Exception('the compute server did not start');
  }

  static void _serve((int, int) args) {
    final (port, threads) = args;
    final ggml = GgmlBackends();
    ggml.serveForever('127.0.0.1:$port', ggml.localDevice(), threads);
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
