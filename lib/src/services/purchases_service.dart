import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config.dart';
import 'app_mode.dart';
import 'auth_service.dart';

/// RevenueCat wrapper. Credits are granted SERVER-SIDE by the
/// RevenueCat -> Cloud Function webhook (functions/index.js), so a
/// jailbroken client can't fake a purchase. The client's only jobs are
/// to show prices, run the native purchase sheet, and refresh balance.
class PurchasesService {
  PurchasesService(this._mode, this._auth);
  final AppMode _mode;
  final AuthService _auth;

  bool _initialized = false;

  bool get available =>
      _mode == AppMode.live && RenestConfig.purchasesConfigured;

  Future<void> ensureInitialized() async {
    if (!available || _initialized) return;
    final key = Platform.isIOS
        ? RenestConfig.revenueCatAppleKey
        : RenestConfig.revenueCatGoogleKey;
    await Purchases.configure(PurchasesConfiguration(key));
    // RevenueCat app_user_id == Firebase uid, so the webhook knows
    // whose credits to top up.
    await Purchases.logIn(await _auth.ensureSignedIn());
    _initialized = true;
  }

  /// Store products keyed by product ID (for live prices on the paywall).
  Future<Map<String, StoreProduct>> products() async {
    if (!available) return {};
    try {
      await ensureInitialized();
      final ids = RenestConfig.packs.map((p) => p.id).toList();
      final products = await Purchases.getProducts(
        ids,
        productCategory: ProductCategory.nonSubscription,
      );
      return {for (final p in products) p.identifier: p};
    } catch (e) {
      debugPrint('RevenueCat products fetch failed: $e');
      return {};
    }
  }

  /// Runs the native purchase flow. Returns true on success.
  Future<bool> buy(StoreProduct product) async {
    await ensureInitialized();
    try {
      await Purchases.purchase(
        PurchaseParams.storeProduct(product),
      );
      return true;
    } on Exception catch (e) {
      debugPrint('Purchase failed/cancelled: $e');
      return false;
    }
  }
}

final purchasesServiceProvider = Provider<PurchasesService>(
  (ref) => PurchasesService(
    ref.watch(appModeProvider),
    ref.watch(authServiceProvider),
  ),
);

final storeProductsProvider = FutureProvider<Map<String, StoreProduct>>(
  (ref) => ref.watch(purchasesServiceProvider).products(),
);
