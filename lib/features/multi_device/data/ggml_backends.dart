import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../chat/data/services/llama_ffi_bindings.dart';

typedef GgmlDevice = Pointer<Void>;

/// ggml's device and RPC functions, from the bundled llama.cpp library.
/// Usable from any isolate.
class GgmlBackends {
  GgmlBackends() {
    final llama = LlamaFFI.library;
    if (Platform.isWindows) {
      // A Windows DLL only exports its own functions, and ggml is split
      // into several DLLs next to llama.dll.
      final dir = File(Platform.resolvedExecutable).parent.path;
      _base = DynamicLibrary.open('$dir\\ggml-base.dll');
      _ggml = DynamicLibrary.open('$dir\\ggml.dll');
      _rpc = DynamicLibrary.open('$dir\\ggml-rpc.dll');
    } else {
      // Elsewhere the llama library finds them through its dependencies.
      _base = _ggml = _rpc = llama;
    }
  }

  late final DynamicLibrary _base;
  late final DynamicLibrary _ggml;
  late final DynamicLibrary _rpc;

  late final _devCount = _ggml.lookupFunction<Size Function(), int Function()>(
    'ggml_backend_dev_count',
  );
  late final _devGet = _ggml
      .lookupFunction<GgmlDevice Function(Size), GgmlDevice Function(int)>(
        'ggml_backend_dev_get',
      );
  late final _devType = _base
      .lookupFunction<Int32 Function(GgmlDevice), int Function(GgmlDevice)>(
        'ggml_backend_dev_type',
      );
  late final _devMemory = _base.lookupFunction<
    Void Function(GgmlDevice, Pointer<Size>, Pointer<Size>),
    void Function(GgmlDevice, Pointer<Size>, Pointer<Size>)
  >('ggml_backend_dev_memory');
  late final _devDescription = _base.lookupFunction<
    Pointer<Utf8> Function(GgmlDevice),
    Pointer<Utf8> Function(GgmlDevice)
  >('ggml_backend_dev_description');
  late final _rpcAddServer = _rpc.lookupFunction<
    Pointer<Void> Function(Pointer<Utf8>),
    Pointer<Void> Function(Pointer<Utf8>)
  >('ggml_backend_rpc_add_server');
  late final _regDevCount = _base.lookupFunction<
    Size Function(Pointer<Void>),
    int Function(Pointer<Void>)
  >('ggml_backend_reg_dev_count');
  late final _regDevGet = _base.lookupFunction<
    GgmlDevice Function(Pointer<Void>, Size),
    GgmlDevice Function(Pointer<Void>, int)
  >('ggml_backend_reg_dev_get');
  late final _rpcStartServer = _rpc.lookupFunction<
    Void Function(
      Pointer<Utf8>,
      Pointer<Utf8>,
      Size,
      Size,
      Pointer<GgmlDevice>,
    ),
    void Function(Pointer<Utf8>, Pointer<Utf8>, int, int, Pointer<GgmlDevice>)
  >('ggml_backend_rpc_start_server');

  static const _cpu = 0;

  /// The device this app computes on: Metal on iOS, the CPU elsewhere (macOS
  /// keeps Metal off for stability, Android builds have no GPU backend).
  GgmlDevice localDevice() {
    final wantGpu = Platform.isIOS;
    GgmlDevice? cpu;
    for (var i = 0; i < _devCount(); i++) {
      final dev = _devGet(i);
      final type = _devType(dev);
      if (type == _cpu) {
        cpu ??= dev;
      } else if (wantGpu) {
        return dev;
      }
    }
    return cpu!;
  }

  bool isCpu(GgmlDevice dev) => _devType(dev) == _cpu;

  String describe(GgmlDevice dev) => _devDescription(dev).toDartString();

  /// Free and total bytes. The CPU reports all of RAM as free.
  ({int free, int total}) memory(GgmlDevice dev) {
    final free = calloc<Size>();
    final total = calloc<Size>();
    try {
      _devMemory(dev, free, total);
      return (free: free.value, total: total.value);
    } finally {
      calloc.free(free);
      calloc.free(total);
    }
  }

  /// Connects to the RPC server at [endpoint] ("host:port") and returns its
  /// devices. Throws if it cannot be reached.
  List<GgmlDevice> addRpcServer(String endpoint) {
    final cEndpoint = endpoint.toNativeUtf8();
    try {
      final reg = _rpcAddServer(cEndpoint);
      if (reg == nullptr) {
        throw Exception('Could not reach the helper device');
      }
      return [for (var i = 0; i < _regDevCount(reg); i++) _regDevGet(reg, i)];
    } finally {
      malloc.free(cEndpoint);
    }
  }

  /// Serves [device] over ggml RPC at [endpoint]. Never returns.
  void serveForever(String endpoint, GgmlDevice device, int threads) {
    final devices = malloc<GgmlDevice>(1)..value = device;
    _rpcStartServer(endpoint.toNativeUtf8(), nullptr, threads, 1, devices);
  }
}
