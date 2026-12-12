import 'package:shared_preferences/shared_preferences.dart';

import 'app_flags.dart';

/// Pro plan definition. Price is a single source of truth for the UI.
class ProPlan {
  ProPlan._();

  static const int priceInr = 599;
  static const String priceLabel = '\u20B9599';
  // ASSUMPTION: billed monthly. Change here if the plan is yearly/one-time.
  static const String periodLabel = 'month';
  static const String productId = 'territory_pro_monthly';

  /// Only features that are actually implemented are listed.
  static const List<String> features = <String>[
    'Advanced stats: best 1/5/10 km, weekly pace trend, longest run',
    'Custom goal with your own 7-day target',
    'Data export: CSV and GPX tracks',
    'Shareable weekly summary',
    '30-day and 90-day performance windows',
    'Daily plan: push, maintain or recover, based on your own data',
  ];

  static const List<String> alwaysFree = <String>[
    'Activity recording, GPS and history',
    'Daily totals and 7-day performance',
    'Challenges and path suggestions',
    'Health Connect sync',
  ];
}

/// Local entitlement cache. This only remembers what the billing layer
/// confirmed; it is NOT proof of purchase on its own.
class ProEntitlement {
  ProEntitlement._();

  static const String _activeKey = 'territory_pro_active_v1';
  static const String _expiresKey = 'territory_pro_expires_v1';

  static Future<bool> isActive({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_activeKey) ?? false)) return false;
    final raw = prefs.getString(_expiresKey);
    final until = raw == null ? null : DateTime.tryParse(raw);
    if (until == null) return false;
    return (now ?? DateTime.now()).isBefore(until);
  }

  static Future<void> grant(DateTime until) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_activeKey, true);
    await prefs.setString(_expiresKey, until.toIso8601String());
  }

  static Future<void> revoke() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeKey);
    await prefs.remove(_expiresKey);
  }
}

/// What the app asks to decide whether Pro features are unlocked: free for
/// everyone while [proFreeForAll] is on, otherwise a confirmed purchase.
class ProAccess {
  ProAccess._();

  static Future<bool> hasPro({DateTime? now}) async =>
      proFreeForAll || await ProEntitlement.isActive(now: now);
}

class BillingResult {
  final bool success;
  final String message;
  final DateTime? validUntil;

  const BillingResult({
    required this.success,
    required this.message,
    this.validUntil,
  });
}

abstract interface class BillingGateway {
  Future<BillingResult> purchase();
  Future<BillingResult> restore();
  Future<String?> localizedPrice();
}

/// Used until a Google Play subscription product is configured.
class UnconfiguredBilling implements BillingGateway {
  const UnconfiguredBilling();

  static const String _message =
      'Purchases are not available yet. The Google Play subscription is not configured for this build.';

  @override
  Future<BillingResult> purchase() async =>
      const BillingResult(success: false, message: _message);

  @override
  Future<BillingResult> restore() async =>
      const BillingResult(success: false, message: _message);

  @override
  Future<String?> localizedPrice() async => null;
}
