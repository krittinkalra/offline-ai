import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The pairing handshake every connection to a helper starts with. Both
/// sides prove they know the helper's pairing code without sending it:
///
///   helper → main:   "OAI1" + 16-byte nonce H
///   main   → helper: 16-byte nonce M + HMAC(code, "main" + H + M)
///   helper → main:   HMAC(code, "helper" + M + H)
///
/// After that the connection carries ggml RPC traffic unchanged.
class Pairing {
  static const port = 50052;
  static const serviceType = '_offlineai._tcp';
  static const _magic = [0x4F, 0x41, 0x49, 0x31]; // "OAI1"
  static const _timeout = Duration(seconds: 10);

  static final _random = Random.secure();

  /// A new 6-digit pairing code.
  static String newCode() =>
      List.generate(6, (_) => _random.nextInt(10)).join();

  static List<int> _nonce() => List.generate(16, (_) => _random.nextInt(256));

  static List<int> _mac(String code, String role, List<int> a, List<int> b) =>
      Hmac(
        sha256,
        utf8.encode(code),
      ).convert([...utf8.encode(role), ...a, ...b]).bytes;

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Helper side. Returns the connection, positioned after the handshake,
  /// or null if the other side does not know [code].
  static Future<ByteReader?> acceptMain(Socket socket, String code) async {
    final reader = ByteReader(socket);
    final h = _nonce();
    socket.add([..._magic, ...h]);
    final reply = await reader.read(48).timeout(_timeout);
    final m = reply.sublist(0, 16);
    if (!_same(reply.sublist(16), _mac(code, 'main', h, m))) return null;
    socket.add(_mac(code, 'helper', m, h));
    return reader;
  }

  /// Main-device side. Throws if the helper does not know [code].
  static Future<ByteReader> connectToHelper(Socket socket, String code) async {
    final reader = ByteReader(socket);
    final hello = await reader.read(20).timeout(_timeout);
    if (!_same(hello.sublist(0, 4), _magic)) {
      throw const PairingException('That is not an Offline AI helper.');
    }
    final h = hello.sublist(4);
    final m = _nonce();
    socket.add([...m, ..._mac(code, 'main', h, m)]);
    // A helper that does not accept the code hangs up.
    final List<int> proof;
    try {
      proof = await reader.read(32).timeout(_timeout);
    } on SocketException {
      throw const PairingException('Wrong pairing code.');
    } on TimeoutException {
      throw const PairingException('Wrong pairing code.');
    }
    if (!_same(proof, _mac(code, 'helper', m, h))) {
      throw const PairingException('The helper failed the pairing check.');
    }
    return reader;
  }
}

class PairingException implements Exception {
  const PairingException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Reads exact byte counts from a socket, then hands over the rest of the
/// stream for piping.
class ByteReader {
  ByteReader(Stream<Uint8List> source) : _it = StreamIterator(source);

  final StreamIterator<Uint8List> _it;
  final _buffer = BytesBuilder(copy: false);

  Future<Uint8List> read(int n) async {
    while (_buffer.length < n) {
      if (!await _it.moveNext()) {
        throw const SocketException('Connection closed during pairing');
      }
      _buffer.add(_it.current);
    }
    final all = _buffer.takeBytes();
    if (all.length > n) _buffer.add(all.sublist(n));
    return all.sublist(0, n);
  }

  /// Everything after the handshake, including anything already buffered.
  Stream<Uint8List> rest() async* {
    if (_buffer.length > 0) yield _buffer.takeBytes();
    while (await _it.moveNext()) {
      yield _it.current;
    }
  }

  Future<void> cancel() => _it.cancel();
}
