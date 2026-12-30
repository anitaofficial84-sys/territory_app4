import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

import 'pro.dart';

/// Rules for turning a confirmed Google Play purchase into local access.
///
/// Google only returns ACTIVE subscriptions when purchases are restored, so
/// every confirmation extends access by a short grace period. A cancelled or
/// expired subscription stops being confirmed and Pro lapses after the grace
/// period. There is no server-side receipt verification yet.
class PurchaseRules {
  PurchaseRules._();

  static const Duration grace = Duration(days: 3);

  static DateTime validUntil(DateTime now) => now.add(grace);
}

/// Google Play Billing implementation of [BillingGateway].
///
/// Requires a subscription with id [ProPlan.productId] in Play Console and
/// an app build installed from Google Play (internal testing is enough).
class PlayBillingGateway implements BillingGateway {
  PlayBillingGateway({InAppPurchase? iap}) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  Completer<BillingResult>? _pending;

  static const String _notSetUp =
      'Subscription not found. It may not be set up in Google Play yet.';

  void _listen() {
    _sub ??= _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object _) => _complete(const BillingResult(
        success: false,
        message: 'Billing error. Please try again.',
      )),
    );
  }

  void _complete(BillingResult result) {
    final c = _pending;
    _pending = null;
    if (c != null && !c.isCompleted) c.complete(result);
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != ProPlan.productId) {
        if (p.pendingCompletePurchase) await _iap.completePurchase(p);
        continue;
      }
      switch (p.status) {
        case PurchaseStatus.pending:
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final until = PurchaseRules.validUntil(DateTime.now());
          await ProEntitlement.grant(until);
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _complete(BillingResult(
            success: true,
            message: 'Pro is active.',
            validUntil: until,
          ));
        case PurchaseStatus.error:
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _complete(BillingResult(
            success: false,
            message: p.error?.message ?? 'Purchase failed.',
          ));
        case PurchaseStatus.canceled:
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _complete(const BillingResult(
            success: false,
            message: 'Purchase cancelled.',
          ));
      }
    }
  }

  Future<ProductDetails?> _product() async {
    final response = await _iap.queryProductDetails(<String>{ProPlan.productId});
    if (response.productDetails.isEmpty) return null;
    return response.productDetails.first;
  }

  @override
  Future<BillingResult> purchase() async {
    try {
      if (!await _iap.isAvailable()) {
        return const BillingResult(
          success: false,
          message: 'Google Play Billing is not available on this device.',
        );
      }
      final product = await _product();
      if (product == null) {
        return const BillingResult(success: false, message: _notSetUp);
      }
      if (_pending != null) {
        return const BillingResult(
          success: false,
          message: 'A purchase request is already in progress.',
        );
      }
      _listen();
      _pending = Completer<BillingResult>();
      final future = _pending!.future;
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) {
        _pending = null;
        return const BillingResult(
          success: false,
          message: 'Could not start the purchase.',
        );
      }
      return await future.timeout(
        const Duration(minutes: 3),
        onTimeout: () {
          _pending = null;
          return const BillingResult(
            success: false,
            message: 'Purchase timed out. If you were charged, tap Restore purchase.',
          );
        },
      );
    } catch (_) {
      _pending = null;
      return const BillingResult(
        success: false,
        message: 'Billing is unavailable right now. Please try again.',
      );
    }
  }

  @override
  Future<BillingResult> restore() async {
    try {
      if (!await _iap.isAvailable()) {
        return const BillingResult(
          success: false,
          message: 'Google Play Billing is not available on this device.',
        );
      }
      if (_pending != null) {
        return const BillingResult(
          success: false,
          message: 'A billing check is already in progress.',
        );
      }
      _listen();
      _pending = Completer<BillingResult>();
      final future = _pending!.future;
      await _iap.restorePurchases();
      return await future.timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          _pending = null;
          return const BillingResult(
            success: false,
            message: 'No active subscription found.',
          );
        },
      );
    } catch (_) {
      _pending = null;
      return const BillingResult(
        success: false,
        message: 'Could not check purchases right now.',
      );
    }
  }

  @override
  Future<String?> localizedPrice() async {
    try {
      if (!await _iap.isAvailable()) return null;
      return (await _product())?.price;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}

/// Silent once-per-launch re-check so an active subscription keeps Pro on.
class ProBilling {
  ProBilling._();

  static bool _done = false;

  /// Returns true when an active subscription was confirmed.
  static Future<bool> refreshQuietly() async {
    if (_done) return false;
    _done = true;
    final gateway = PlayBillingGateway();
    try {
      final result = await gateway.restore();
      return result.success;
    } catch (_) {
      return false;
    } finally {
      gateway.dispose();
    }
  }
}
