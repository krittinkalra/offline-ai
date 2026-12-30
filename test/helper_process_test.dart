// Helper side of the two-device test, as a plain process on a Mac: the
// main side is the macOS app running integration_test/main_device_test.dart
// with --dart-define=ADDRESS=127.0.0.1. Skipped unless HELPER_PROCESS is set:
//   ln -sfn macos/Frameworks/llama.framework llama.framework
//   HELPER_PROCESS=1 flutter test test/helper_process_test.dart
// Prints PAIRING_CODE=<code> and the port, then stops sharing 4 min after the
// main device starts using it. For a main device on another machine, which
// may take a while, set WAIT_MINUTES (default 30) and USE_MINUTES (default 4).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/share_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'shares this process as a helper',
    () async {
      final share = ShareService();
      await share.start();
      expect(share.error, isNull);
      // ignore: avoid_print
      print('PAIRING_CODE=${share.code} PORT=${share.port}');

      final end = DateTime.now().add(
        Duration(minutes: _env('WAIT_MINUTES', 30)),
      );
      while (share.connectedTo == null) {
        if (DateTime.now().isAfter(end)) fail('No main device connected');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      // ignore: avoid_print
      print('HELPER_IN_USE');
      await Future<void>.delayed(Duration(minutes: _env('USE_MINUTES', 4)));
      await share.stop();
      // ignore: avoid_print
      print('HELPER_STOPPED');
    },
    skip: Platform.environment['HELPER_PROCESS'] == null,
    timeout: Timeout(
      Duration(minutes: _env('WAIT_MINUTES', 30) + _env('USE_MINUTES', 4) + 1),
    ),
  );
}

int _env(String name, int fallback) =>
    int.tryParse(Platform.environment[name] ?? '') ?? fallback;
