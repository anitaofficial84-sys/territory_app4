import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'billing.dart';
import 'activity_model.dart';
import 'activity_history.dart';
import 'territory_pro_intelligence_screen.dart';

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
    'Performance Intelligence: 7/30/90-day Territory score',
    'Training Load Intelligence from existing GPS activity data',
    'PR Intelligence: best 1/5/10 km and recent records',
    'AI Weekly Review from your existing activity history',
    'Advanced stats: weekly pace trend and longest activity',
    'Custom goal with your own 7-day target',
    'Data export: CSV and GPX tracks',
    'Shareable weekly summary',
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

class ProScreen extends StatefulWidget {
  const ProScreen({super.key, this.gateway});

  /// Defaults to Google Play Billing.
  final BillingGateway? gateway;

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  bool _busy = false;
  bool _active = false;
  String? _price;
  late final BillingGateway _gateway = widget.gateway ?? PlayBillingGateway();

  @override
  void initState() {
    super.initState();
    ProEntitlement.isActive().then((v) {
      if (mounted) setState(() => _active = v);
    });
    _gateway.localizedPrice().then((v) {
      if (mounted && v != null) setState(() => _price = v);
    });
  }

  @override
  void dispose() {
    final g = _gateway;
    if (widget.gateway == null && g is PlayBillingGateway) g.dispose();
    super.dispose();
  }

  String get _priceText => '${_price ?? ProPlan.priceLabel} / ${ProPlan.periodLabel}';

  Future<void> _openPerformanceIntelligence() async {
    final history = await ActivityHistoryRepository().loadAll();
    final prefs = await SharedPreferences.getInstance();
    final activities = decodeActivities(prefs.getString('territory_activities_v2'));
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TerritoryProIntelligenceScreen(history: history, activities: activities),
    ));
  }

  Future<void> _run(Future<BillingResult> Function() action) async {
    setState(() => _busy = true);
    final result = await action();
    if (result.success && result.validUntil != null) {
      await ProEntitlement.grant(result.validUntil!);
    }
    final active = await ProEntitlement.isActive();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _active = active;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(result.message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Territory Pro')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.workspace_premium_rounded, size: 56, color: Colors.amber),
          const SizedBox(height: 12),
          Text(
            _priceText,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
          const Text('Pro includes', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final f in ProPlan.features)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text(f),
            ),
          const SizedBox(height: 12),
          const Text('Always free', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final f in ProPlan.alwaysFree)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check, color: Colors.grey),
              title: Text(f),
            ),
          const SizedBox(height: 20),
          if (_active) ...[
            FilledButton.icon(
              onPressed: _busy ? null : _openPerformanceIntelligence,
              icon: const Icon(Icons.insights_rounded),
              label: const Text('Open Performance Intelligence'),
            ),
            const SizedBox(height: 12),
          ],
          if (_active)
            const Center(child: Chip(label: Text('Pro is active')))
          else ...[
            FilledButton(
              onPressed: _busy ? null : () => _run(_gateway.purchase),
              child: Text('Subscribe \u2022 $_priceText'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _run(_gateway.restore),
              child: const Text('Restore purchase'),
            ),
          ],
        ],
      ),
    );
  }
}
