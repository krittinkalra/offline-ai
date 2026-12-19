// The Support card with store products, and choosing a Supporter icon.
//   flutter test integration_test/supporter_test.dart -d macos
// The store's products are faked, so this runs without App Store Connect.
// Saves Documents/shots/support_*.png (also the in-app purchase review
// screenshots).
// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:integration_test/integration_test.dart';
import 'package:llm_cpp_chat_app/core/di/injection_container.dart';
import 'package:llm_cpp_chat_app/features/settings/data/services/app_icon_service.dart';
import 'package:llm_cpp_chat_app/features/settings/data/services/support_service.dart';
import 'package:llm_cpp_chat_app/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

import 'steps.dart';

ProductDetails product(String id, double price) => ProductDetails(
  id: id,
  title: id,
  description: '',
  price: '\$$price',
  rawPrice: price,
  currencyCode: 'USD',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows tips, plans and Supporter icons', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('onboarding_complete', true);
    // The app installs its own error screen; put the test's back afterwards.
    final errorBuilder = ErrorWidget.builder;
    // iPhone 6.5" portrait (1242 x 2688), the size Apple's review screenshots use.
    t.view.physicalSize = const Size(1242, 2688);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    // Show the iPhone wording ("app icons", not the Mac's "Dock icons").
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    app.main();
    await settle(t);

    final support = sl<SupportService>()
      ..tips = [
        product('offline_ai_tip_small', 2.99),
        product('offline_ai_tip_medium', 6.99),
        product('offline_ai_tip_large', 14.99),
      ]
      ..plans = [
        product('offline_ai_supporter_monthly', 1.99),
        product('offline_ai_supporter_yearly', 19.99),
      ];
    support.notifyListeners();
    final icons = sl<AppIconService>();
    await icons.select(null);

    await t.tap(find.byTooltip('Settings'));
    await settle(t);
    final card = find.text('Support Offline AI');
    await t.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await settle(t);
    expect(find.text('\$1.99 / month'), findsOneWidget);
    expect(find.text('\$2.99'), findsOneWidget);
    await shot(t, 'support_card', pixelRatio: 1);

    // Not a Supporter yet: the icons are locked.
    await t.tap(find.text('Midnight'));
    await settle(t);
    expect(find.text('Become a Supporter to use this icon.'), findsOneWidget);
    expect(icons.current, isNull);

    // A Supporter can pick one.
    await prefs.setInt(
      'SUPPORTER_UNTIL',
      DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
    );
    support.notifyListeners();
    await settle(t);
    expect(find.text('Supporter'), findsOneWidget);
    await t.tap(find.text('Midnight'));
    await settle(t);
    expect(icons.current, 'midnight');
    await shot(t, 'support_supporter', pixelRatio: 1);

    await icons.select(null);
    await prefs.remove('SUPPORTER_UNTIL');
    ErrorWidget.builder = errorBuilder;
    debugDefaultTargetPlatformOverride = null;
  });
}
