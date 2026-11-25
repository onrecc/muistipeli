import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'build_config.dart';

enum PurchaseEventType { purchased, restored, canceled, error }

class PurchaseEvent {
  final PurchaseEventType type;
  final String? message;

  const PurchaseEvent(this.type, [this.message]);
}

/// Single app-wide owner of the in-app purchase connection and unlock state.
///
/// Pages listen to [unlocked] for the current state and to [events] for the
/// outcome of purchases and restores they started.
class PaymentService {
  PaymentService._();
  static final PaymentService instance = PaymentService._();

  static const String unlockAllProductId = 'unlock_all';
  static const String _unlockAllKey = 'unlock_all_purchased';
  // Written by earlier versions of the app; still honoured so existing
  // unlocks survive the update.
  static const String _legacyFullVersionKey = 'isFullVersion';

  final InAppPurchase _inAppPurchase = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final StreamController<PurchaseEvent> _events =
      StreamController<PurchaseEvent>.broadcast();
  Future<void>? _initFuture;
  ProductDetails? _unlockAllProduct;

  final ValueNotifier<bool> unlocked = ValueNotifier<bool>(kInternalBuild);
  Stream<PurchaseEvent> get events => _events.stream;

  /// Loads the cached unlock state and connects to the store. Safe to call
  /// more than once; only the first call does any work.
  Future<void> initialize() => _initFuture ??= _initialize();

  Future<void> _initialize() async {
    if (kInternalBuild) return;

    final prefs = await SharedPreferences.getInstance();
    unlocked.value = (prefs.getBool(_unlockAllKey) ?? false) ||
        (prefs.getBool(_legacyFullVersionKey) ?? false);

    unawaited(_connectStore());
  }

  Future<void> _connectStore() async {
    try {
      if (!await _inAppPurchase.isAvailable()) return;

      _subscription = _inAppPurchase.purchaseStream.listen(
        _onPurchaseUpdate,
        onDone: () => _subscription?.cancel(),
        onError: (Object error) {
          debugPrint('Error in purchase stream: $error');
          _events.add(PurchaseEvent(PurchaseEventType.error, '$error'));
        },
      );

      // Restoring on iOS can ask the user to sign in to the App Store, so
      // there it only happens from the Restore Purchases button. Google Play
      // restores silently, which lets a reinstalled app pick up its unlock.
      if (!unlocked.value && defaultTargetPlatform == TargetPlatform.android) {
        await _inAppPurchase.restorePurchases();
      }
    } catch (e) {
      debugPrint('Error connecting to store: $e');
    }
  }

  Future<void> _onPurchaseUpdate(List<PurchaseDetails> purchaseDetailsList) async {
    for (final PurchaseDetails purchaseDetails in purchaseDetailsList) {
      switch (purchaseDetails.status) {
        case PurchaseStatus.pending:
          continue;
        case PurchaseStatus.error:
          _events.add(PurchaseEvent(
            PurchaseEventType.error,
            purchaseDetails.error?.message ?? 'Purchase failed',
          ));
        case PurchaseStatus.canceled:
          _events.add(const PurchaseEvent(PurchaseEventType.canceled));
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          // Verify the purchase (in a real app, you'd want server-side verification)
          if (purchaseDetails.productID == unlockAllProductId) {
            await _setUnlocked();
            _events.add(PurchaseEvent(
              purchaseDetails.status == PurchaseStatus.purchased
                  ? PurchaseEventType.purchased
                  : PurchaseEventType.restored,
            ));
          }
      }

      if (purchaseDetails.pendingCompletePurchase) {
        await _inAppPurchase.completePurchase(purchaseDetails);
      }
    }
  }

  Future<void> _setUnlocked() async {
    unlocked.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_unlockAllKey, true);
  }

  /// The store listing for the unlock, or null if the store can't be reached.
  Future<ProductDetails?> loadUnlockAllProduct() async {
    if (kInternalBuild) return null;
    if (_unlockAllProduct != null) return _unlockAllProduct;

    try {
      final ProductDetailsResponse response = await _inAppPurchase
          .queryProductDetails({unlockAllProductId});
      if (response.error != null) {
        debugPrint('Error loading products: ${response.error}');
        return null;
      }
      for (final product in response.productDetails) {
        if (product.id == unlockAllProductId) _unlockAllProduct = product;
      }
    } catch (e) {
      debugPrint('Error loading products: $e');
    }
    return _unlockAllProduct;
  }

  /// Starts the store purchase flow. The result arrives on [events].
  Future<void> buyUnlockAll(ProductDetails product) async {
    try {
      final started = await _inAppPurchase.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) {
        _events.add(const PurchaseEvent(
          PurchaseEventType.error,
          'Could not start the purchase',
        ));
      }
    } catch (e) {
      debugPrint('Error purchasing product: $e');
      _events.add(PurchaseEvent(PurchaseEventType.error, '$e'));
    }
  }

  /// Asks the store to resend earlier purchases. Anything found arrives on
  /// [events] as [PurchaseEventType.restored].
  Future<void> restorePurchases() async {
    try {
      await _inAppPurchase.restorePurchases();
    } catch (e) {
      debugPrint('Error restoring purchases: $e');
      _events.add(PurchaseEvent(
        PurchaseEventType.error,
        'Failed to restore purchases: $e',
      ));
    }
  }
}
