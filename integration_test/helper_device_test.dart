// Two-device test, helper side: run on one device (e.g. the Mac) with
//   flutter drive -d macos --driver test_driver/integration_test.dart \
//     --target integration_test/helper_device_test.dart
// It turns on Share this device, prints PAIRING_CODE=<code>, and stops
// sharing 90 s after a main device starts using it, so the main side
// (main_device_test.dart) can check what happens when a helper drops out.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:llm_cpp_chat_app/core/di/injection_container.dart';
import 'package:llm_cpp_chat_app/features/multi_device/data/share_service.dart';
import 'package:llm_cpp_chat_app/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

import 'steps.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shares this device with a pairing code', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('onboarding_complete', true);
    app.main();
    await settle(t);

    await openMultipleDevices(t);
    await t.tap(find.text('Share this device'));
    final share = sl<ShareService>();
    await waitFor(
      t,
      () => share.code != null || share.error != null,
      'sharing to start',
    );
    expect(share.error, isNull);
    expect(find.text(share.code!), findsOneWidget);
    // ignore: avoid_print
    print('PAIRING_CODE=${share.code}');

    await waitFor(
      t,
      () => share.connectedTo != null,
      'a main device to connect',
      timeout: const Duration(minutes: 30),
    );
    expect(find.textContaining('In use by'), findsOneWidget);
    // ignore: avoid_print
    print('HELPER_IN_USE');
    await pumpFor(t, const Duration(seconds: 90));

    await t.tap(find.text('Share this device'));
    await waitFor(t, () => !share.isSharing, 'sharing to stop');
    // ignore: avoid_print
    print('HELPER_STOPPED');
    await pumpFor(t, const Duration(seconds: 5));
  }, timeout: const Timeout(Duration(minutes: 45)));
}
