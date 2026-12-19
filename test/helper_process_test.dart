// Helper side of the two-device test, as a plain process on a Mac: the
// main side is the macOS app running integration_test/main_device_test.dart
// with --dart-define=ADDRESS=127.0.0.1. Skipped unless HELPER_PROCESS is set:
//   ln -sfn macos/Frameworks/llama.framework llama.framework
//   HELPER_PROCESS=1 flutter test test/helper_process_test.dart
// Prints PAIRING_CODE=<code>, then stops sharing 4 min after the main device
// starts using it.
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
      print('PAIRING_CODE=${share.code}');

      final end = DateTime.now().add(const Duration(minutes: 30));
      while (share.connectedTo == null) {
        if (DateTime.now().isAfter(end)) fail('No main device connected');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      // ignore: avoid_print
      print('HELPER_IN_USE');
      await Future<void>.delayed(const Duration(minutes: 4));
      await share.stop();
      // ignore: avoid_print
      print('HELPER_STOPPED');
    },
    skip: Platform.environment['HELPER_PROCESS'] == null,
    timeout: const Timeout(Duration(minutes: 35)),
  );
}
