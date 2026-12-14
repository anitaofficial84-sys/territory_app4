import 'activity_store.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_bridge.dart';
import 'activity_model.dart';
import 'challenge_system.dart';
import 'daily_activity.dart';
import 'daily_activity_store.dart';
import 'health_connect_source.dart';
import 'health_sync.dart';
import 'path_suggestion_engine.dart';
import 'performance_engine.dart';
import 'performance_snapshot.dart';
import 'pro_engine/resting_hr.dart';
import 'pro_tools.dart';
import 'ui_kit.dart';
import 'vitals.dart';

const String _activitiesKey = 'territory_activities_v2';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, this.onRecord, this.health});

  final VoidCallback? onRecord;
  final HealthDataSource? health;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final DailyActivityStore _store = DailyActivityStore();
  bool _loading = true;
  int _days = 7;
  List<DailyActivity> _history = <DailyActivity>[];
  late final HealthDataSource _health = widget.health ?? HealthConnectSource();
  HealthStatus _healthStatus = HealthStatus.unavailable;
  bool _syncing = false;
  String? _healthNote;
  VitalsSnapshot _vitals = VitalsSnapshot.empty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool syncHealth = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final activities = await ActivityStore.loadAll();
    if (activities.isNotEmpty) {
      await DailyActivityBridge.recordSaved(activities, store: _store);
    }
    if (syncHealth) await _refreshHealth();
    final history = await _store.load();
    if (!mounted) return;
    setState(() {
      _history = history;
      _loading = false;
    });
  }

  Future<void> _refreshHealth({bool request = false}) async {
    try {
      var status = await _health.status();
      if (request && status == HealthStatus.needsPermission) {
        final granted = await _health.requestPermission();
        status = granted ? HealthStatus.ready : HealthStatus.needsPermission;
        if (!granted) _healthNote = 'Permission was not granted.';
      }
      if (status == HealthStatus.ready) {
        final n = await HealthSync(source: _health, store: _store).sync();
        await RestingHrSync.run(_health, askPermission: request);
        // Oxygen and blood pressure are only requested from their own card, never as a side effect of syncing.
        _vitals = await VitalsSync.load(_health);
        _healthNote = n == 0 ? 'Connected. Up to date.' : 'Connected. Synced $n day${n == 1 ? '' : 's'}.';
      }
      _healthStatus = status;
    } catch (_) {
      _healthNote = 'Health Connect sync failed. Try again later.';
    }
  }

  Future<void> _connectHealth() async {
    setState(() => _syncing = true);
    await _refreshHealth(request: true);
    if (!mounted) return;
    setState(() => _syncing = false);
    await _load(syncHealth: false);
  }

  Future<void> _connectVitals() async {
    setState(() => _syncing = true);
    final v = await VitalsSync.load(_health, askPermission: true);
    if (!mounted) return;
    setState(() {
      _vitals = v;
      _syncing = false;
    });
  }

  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _when(DateTime t) {
    final n = DateTime.now();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    if (t.year == n.year && t.month == n.month && t.day == n.day) return 'Today $hh:$mm';
    return '${t.day} ${_months[t.month - 1]} $hh:$mm';
  }

  Widget _vitalRow({
    required String title,
    required String value,
    required VitalFlag flag,
    required String note,
    required DateTime time,
  }) {
    final Color color;
    final Color background;
    final String chip;
    switch (flag) {
      case VitalFlag.normal:
        color = Colors.green.shade800;
        background = Colors.green.shade50;
        chip = 'Normal';
      case VitalFlag.watch:
        color = Colors.orange.shade900;
        background = Colors.orange.shade50;
        chip = 'Keep an eye';
      case VitalFlag.seeDoctor:
        color = Colors.red.shade800;
        background = Colors.red.shade50;
        chip = 'Check with a doctor';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const Spacer(),
              Text(_when(time), style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(12)),
                child: Text(chip,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(note, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _vitalsCard() {
    final v = _vitals;
    final spo2 = v.latestSpO2;
    final bp = v.latestBloodPressure;
    final Widget? connect = v.fullyPermitted
        ? null
        : (v.permitted
            ? TextButton(
                onPressed: _syncing ? null : _connectVitals,
                child: const Text('Add missing'),
              )
            : FilledButton(
                onPressed: _syncing ? null : _connectVitals,
                child: const Text('Connect'),
              ));
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Soft.sky),
                child: const Icon(Icons.favorite_border, size: 24, color: Soft.ink),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Oxygen and blood pressure',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (connect != null) connect,
            ],
          ),
          if (!v.permitted)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Add readings from your watch or blood pressure monitor through Health Connect.',
                style: TextStyle(fontSize: 12),
              ),
            )
          else if (spo2 == null && bp == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('No readings in the last 14 days.', style: TextStyle(fontSize: 12)),
            )
          else ...[
            if (spo2 != null)
              _vitalRow(
                title: 'Blood oxygen (SpO2)',
                value: '${spo2.percent.round()}%',
                flag: VitalsRules.spo2Flag(spo2.percent),
                note: VitalsRules.spo2Note(spo2.percent),
                time: spo2.time,
              ),
            if (bp != null)
              _vitalRow(
                title: 'Blood pressure',
                value: '${bp.systolic}/${bp.diastolic}',
                flag: VitalsRules.bloodPressureFlag(bp.systolic, bp.diastolic),
                note: VitalsRules.bloodPressureNote(bp.systolic, bp.diastolic),
                time: bp.time,
              ),
          ],
          const SizedBox(height: 8),
          const Text(
            'General adult ranges, not medical advice. Wrist sensors can be off, so recheck unusual readings. Stays on this device.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _healthCard() {
    final String text;
    Widget? action;
    switch (_healthStatus) {
      case HealthStatus.unavailable:
        text = _healthNote ?? 'Health Connect is not available on this device.';
      case HealthStatus.needsInstall:
        text = 'Install or update Health Connect to add steps and active calories.';
        action = FilledButton(
          onPressed: _syncing ? null : () => _health.openInstall(),
          child: const Text('Open Play Store'),
        );
      case HealthStatus.needsPermission:
        text = _healthNote ?? 'Add steps and active calories from your phone or watch.';
        action = FilledButton(
          onPressed: _syncing ? null : _connectHealth,
          child: const Text('Connect'),
        );
      case HealthStatus.ready:
        text = _healthNote ?? 'Connected.';
        action = TextButton(
          onPressed: _syncing ? null : _connectHealth,
          child: const Text('Sync now'),
        );
    }
    return _card(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Soft.sky),
            child: const Icon(Icons.monitor_heart_outlined, size: 24, color: Soft.ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Health Connect',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 2),
                const Text('Stays on this device.',
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  DailyActivity? get _today {
    final n = DateTime.now();
    for (final d in _history) {
      if (d.date.year == n.year && d.date.month == n.month && d.date.day == n.day) {
        return d;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    const engine = PerformanceEngine();
    final now = DateTime.now();
    final week = engine.calculate(history: _history, periodEnd: now);
    final period = _days == 7
        ? week
        : engine.calculate(history: _history, periodEnd: now, periodDays: _days);
    final suggestion = const PathSuggestionEngine().suggest(week);
    final challenges = const ChallengeSystem().generate(performance: week);
    final hasData = _history.any((d) => d.hasActivity);
    final today = _today;

    return Scaffold(
      backgroundColor: Soft.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Insights',
                    style: TextStyle(
                        fontSize: 30,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                        color: Soft.ink)),
              ),
              if (!hasData) _emptyCard(),
              _todayCard(today),
              _healthCard(),
              if (_healthStatus == HealthStatus.ready) _vitalsCard(),
              _card(child: _performance(period)),
              _card(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_pathIcon(suggestion.type), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Suggested path',
                              style: TextStyle(fontSize: 11, color: Colors.grey)),
                          const SizedBox(height: 2),
                          Text(suggestion.title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 4),
                          Text(suggestion.reason),
                          const SizedBox(height: 6),
                          Text(suggestion.action,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4, bottom: 8),
                child: Text('Challenges',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              for (final c in challenges) _challengeCard(c, now),
              ToolsSection(history: _history),
            ],
          ),
        ),
      ),
    );
  }

  Widget _todayCard(DailyActivity? today) {
    final steps = today?.steps ?? 0;
    const goal = 10000;
    Widget tile(IconData icon, Color tint, String value, String label) {
      return Expanded(
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(shape: BoxShape.circle, color: tint),
              child: Icon(icon, size: 20, color: Soft.ink),
            ),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Soft.ink)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Today',
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: Soft.ink)),
          const SizedBox(height: 10),
          Center(
            child: SoftRing(
              value: steps / goal,
              size: 176,
              stroke: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_walk_rounded,
                      size: 22, color: Soft.ink),
                  const SizedBox(height: 2),
                  Text('$steps',
                      style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: Soft.ink)),
                  const Text('of 10,000 steps',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              tile(Icons.route_rounded, Soft.sky,
                  (today?.distanceKm ?? 0).toStringAsFixed(2), 'km'),
              tile(Icons.timer_rounded, Soft.lime,
                  '${today?.activeMinutes ?? 0}', 'Active min'),
              tile(Icons.bolt_rounded, Soft.orange,
                  '${today?.sessions ?? 0}', 'Sessions'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyCard() {
    return _card(
      child: Column(
        children: [
          const Icon(Icons.directions_run_rounded, size: 40, color: Colors.grey),
          const SizedBox(height: 8),
          const Text('No activity yet',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          const Text(
            'Record your first activity to see daily totals, trends and challenge progress.',
            textAlign: TextAlign.center,
          ),
          if (widget.onRecord != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: widget.onRecord,
              child: const Text('Start recording'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _performance(PerformanceSnapshot p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Performance',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            _trendChip(p.trend),
          ],
        ),
        const SizedBox(height: 10),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: <ButtonSegment<int>>[
            const ButtonSegment<int>(value: 7, label: Text('7d')),
            const ButtonSegment<int>(value: 30, label: Text('30d')),
            const ButtonSegment<int>(value: 90, label: Text('90d')),
          ],
          selected: <int>{_days},
          onSelectionChanged: (s) => setState(() => _days = s.first),
          style: ButtonStyle(
            side: MaterialStateProperty.resolveWith<BorderSide?>((states) =>
                BorderSide(
                    color: states.contains(MaterialState.selected)
                        ? Soft.skyDeep.withOpacity(.35)
                        : const Color(0xFFE2EAF0))),
            backgroundColor: MaterialStateProperty.resolveWith<Color?>((states) =>
                states.contains(MaterialState.selected) ? Soft.sky : Colors.white),
            foregroundColor: MaterialStateProperty.all(Soft.ink),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          _stat(p.totalDistanceKm.toStringAsFixed(1), 'km'),
          _stat('${p.totalActiveMinutes}', 'Active min'),
          _stat('${p.activeDays}/$_days', 'Active days'),
        ]),
        const SizedBox(height: 10),
        Text(
          'vs previous $_days days: distance ${_pct(p.distanceChangePercent)}, '
          'active time ${_pct(p.activeMinutesChangePercent)}',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 2),
        Text('Consistency ${p.consistencyScore.toStringAsFixed(0)}%',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _challengeCard(Challenge c, DateTime now) {
    final progress = c.progress(_history, now);
    final done = c.isComplete(_history, now);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(c.title,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (done)
                const Chip(
                  label: Text('Completed'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(c.description, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: c.completion(_history, now),
            minHeight: 8,
            color: Soft.skyDeep,
            backgroundColor: Soft.sky,
            borderRadius: BorderRadius.circular(6),
          ),
          const SizedBox(height: 6),
          Text(
            '${_num(progress)} / ${_num(c.target)} ${_unit(c.metric)}',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(.04),
                blurRadius: 20,
                offset: const Offset(0, 8))
          ],
        ),
        child: child,
      );

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      );

  Widget _trendChip(String trend) {
    IconData icon;
    Color color;
    String label;
    switch (trend) {
      case 'improving':
        icon = Icons.trending_up;
        color = Colors.green;
        label = 'Improving';
      case 'declining':
        icon = Icons.trending_down;
        color = Colors.red;
        label = 'Declining';
      default:
        icon = Icons.trending_flat;
        color = Colors.grey;
        label = 'Stable';
    }
    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }

  IconData _pathIcon(PathType t) => switch (t) {
        PathType.consistency => Icons.event_repeat,
        PathType.recovery => Icons.self_improvement,
        PathType.endurance => Icons.directions_run,
        PathType.distance => Icons.route,
        PathType.steps => Icons.directions_walk,
      };

  String _unit(ChallengeMetric m) => switch (m) {
        ChallengeMetric.steps => 'steps',
        ChallengeMetric.distanceKm => 'km',
        ChallengeMetric.activeMinutes => 'min',
        ChallengeMetric.activeDays => 'days',
      };

  String _num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  String _pct(double v) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(0)}%';
}
