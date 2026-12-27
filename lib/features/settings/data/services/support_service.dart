import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional ways to support the app: one-off tips (consumables) and the
/// Supporter subscription. The whole app is free; Supporters only get a
/// badge and alternative app icons as a thank-you.
class SupportService extends ChangeNotifier {
  SupportService({
    required SharedPreferences sharedPreferences,
    InAppPurchase? inAppPurchase,
  }) : _prefs = sharedPreferences,
       _injectedStore = inAppPurchase;

  /// Windows has no store yet, so tips and Supporter are hidden there.
  static bool get isAvailable =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid || Platform.isMacOS);

  static const tipProductIds = [
    'offline_ai_tip_small',
    'offline_ai_tip_medium',
    'offline_ai_tip_large',
  ];
  static const _supporterPeriods = {
    'offline_ai_supporter_monthly': Duration(days: 31),
    'offline_ai_supporter_yearly': Duration(days: 366),
  };
  static const _supporterUntilKey = 'SUPPORTER_UNTIL';

  final SharedPreferences _prefs;
  final InAppPurchase? _injectedStore;
  // Created on first use: it throws on platforms without a store.
  late final InAppPurchase _inAppPurchase =
      _injectedStore ?? InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;

  List<ProductDetails> tips = const [];
  List<ProductDetails> plans = const [];
  bool isPending = false;
  String? message;

  /// Store renewals arrive as new transactions while the app runs, so the
  /// badge is kept for one period after the latest one (plus a few days).
  bool get isSupporter {
    final until = _prefs.getInt(_supporterUntilKey) ?? 0;
    return DateTime.now().millisecondsSinceEpoch < until;
  }

  static bool isMonthly(ProductDetails plan) =>
      plan.id == 'offline_ai_supporter_monthly';

  void initialize() {
    if (_subscription != null || !isAvailable) return;
    _subscription = _inAppPurchase.purchaseStream.listen(
      _onPurchases,
      onError: (Object error) => _finish('The purchase failed: $error'),
    );
    unawaited(_loadProducts());
  }

  Future<void> _loadProducts() async {
    try {
      if (!await _inAppPurchase.isAvailable()) return;
      final response = await _inAppPurchase.queryProductDetails({
        ...tipProductIds,
        ..._supporterPeriods.keys,
      });
      final products = [...response.productDetails]
        ..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
      tips = [
        for (final p in products)
          if (tipProductIds.contains(p.id)) p,
      ];
      plans = [
        for (final p in products)
          if (_supporterPeriods.containsKey(p.id)) p,
      ];
      notifyListeners();
    } catch (e) {
      debugPrint('Support products unavailable: $e');
    }
  }

  Future<void> tip(ProductDetails product) => _buy(
    () => _inAppPurchase.buyConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    ),
  );

  Future<void> subscribe(ProductDetails plan) => _buy(
    () => _inAppPurchase.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: plan),
    ),
  );

  Future<void> restore() => _buy(() async {
    await _inAppPurchase.restorePurchases();
    // Nothing arrives if there is nothing to restore.
    Timer(const Duration(seconds: 10), () {
      if (isPending) _finish(isSupporter ? null : 'Nothing to restore.');
    });
    return true;
  });

  Future<void> _buy(Future<bool> Function() start) async {
    if (isPending) return;
    isPending = true;
    message = null;
    notifyListeners();
    try {
      if (!await start()) {
        _finish('The store could not be opened. Please try again.');
      }
    } catch (e) {
      _finish('The purchase failed: $e');
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.pending:
          break;
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          final period = _supporterPeriods[p.productID];
          if (period != null) {
            await _extendSupporter(p, period);
            _finish('Thank you for being a Supporter!');
          } else if (tipProductIds.contains(p.productID)) {
            _finish('Thank you for supporting Offline AI!');
          }
        case PurchaseStatus.canceled:
          _finish(null);
        case PurchaseStatus.error:
          _finish(p.error?.message ?? 'The purchase failed.');
      }
      // Also finishes transactions for the old Premium purchase, which
      // no longer unlocks anything.
      if (p.pendingCompletePurchase) {
        await _inAppPurchase.completePurchase(p);
      }
    }
  }

  Future<void> _extendSupporter(PurchaseDetails p, Duration period) async {
    final bought =
        int.tryParse(p.transactionDate ?? '') ??
        DateTime.now().millisecondsSinceEpoch;
    final until = bought + period.inMilliseconds + 3 * 86400000;
    if (until > (_prefs.getInt(_supporterUntilKey) ?? 0)) {
      await _prefs.setInt(_supporterUntilKey, until);
    }
  }

  void _finish(String? text) {
    isPending = false;
    message = text;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
