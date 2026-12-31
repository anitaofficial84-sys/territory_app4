import 'activity_bridge.dart';
import 'activity_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'custom_goals.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'progression.dart';
import 'app_flags.dart';
import 'challenge_system.dart';
import 'path_suggestion_engine.dart';
import 'performance_snapshot.dart';
import 'phase2_runtime.dart';
import 'territory_v3_flagship.dart';

const _blue = Color(0xFF2B8FB8);
const _blueDark = Color(0xFF216E8C);
const _softBlue = Color(0xFFEAF5FA);
const _ink = Color(0xFF14191F);
const _muted = Color(0xFF6B7280);
const _line = Color(0xFFE5E7EB);
const _bg = Color(0xFFF8F9FA);
const _cardFill = Color(0xFFFFFFFF);
const _sky = Color(0xFFCFE6F1);
const _lime = Color(0xFFCADB8B);
const _orange = Color(0xFFF26B3A);
const _charcoal = Color(0xFF1E2226);

const _activitiesKey = 'territory_activities_v2';
const _cellsKey = 'territory_hex_cells';
const _coinsKey = 'territory_coins';
const _xpKey = 'territory_king_xp';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onRecord,
    required this.onOpenMap,
    required this.onOpenActivity,
    required this.onOpenHistory,
  });

  final VoidCallback onRecord;
  final VoidCallback onOpenMap;
  final void Function(Activity) onOpenActivity;
  final void Function(List<Activity>) onOpenHistory;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Activity> _activities = <Activity>[]; // meaningful recordings only (stats, streak, last activity)
  List<Activity> _allActivities = <Activity>[]; // everything that was saved (history)
  int _cells = 0;
  int _coins = 0;
  int _xp = 0;
  PerformanceSnapshot? _performance;
  PathSuggestion? _pathSuggestion;
  Challenge? _primaryChallenge;
  double _challengeProgress = 0;
  bool _phase2Loading = true;
  bool _isLoading = true;
  bool _activityLoadFailed = false;
  double _weeklyGoalKm = 50;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      final p = await SharedPreferences.getInstance();
      final loadedActivities = await ActivityStore.loadAll();
      if (!mounted) return;
      PerformanceSnapshot? performance;
      PathSuggestion? suggestion;
      Challenge? challenge;
      var challengeProgress = 0.0;
      try {
        // Rebuild the per-day aggregates so recordings that no longer count (under 50 m) leave the score.
        await DailyActivityBridge.recordSaved(loadedActivities);
      } catch (_) {}
      try {
        performance = await Phase2Runtime.snapshot();
        suggestion = await Phase2Runtime.suggestion();
        challenge = await Phase2Runtime.primaryChallenge();
        challengeProgress = await Phase2Runtime.primaryChallengeProgress();
      } catch (_) {
        // The core Home data remains usable if the Phase 2 layer is unavailable.
      }
      var goalKm = 50.0;
      try {
        final custom = await CustomGoalStore.load();
        if (custom != null && custom.metric == GoalMetric.distanceKm) {
          goalKm = custom.target;
        }
      } catch (_) {
        // Keep the default weekly goal.
      }
      if (!mounted) return;
      setState(() {
        _allActivities = loadedActivities;
        _activities = loadedActivities.where((a) => a.isMeaningful).toList();
        _activityLoadFailed = false;
        _cells = (p.getStringList(_cellsKey) ?? <String>[]).length;
        _coins = p.getInt(_coinsKey) ?? 0;
        _xp = p.getInt(_xpKey) ?? 0;
        _performance = performance;
        _pathSuggestion = suggestion;
        _primaryChallenge = challenge;
        _challengeProgress = challengeProgress;
        _phase2Loading = false;
        _weeklyGoalKm = goalKm;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _activityLoadFailed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  double get _totalKm => _activities.fold(0, (s, a) => s + a.distanceKm);
  int get _moving => _activities.fold(0, (s, a) => s + a.movingSeconds);
  String _calculateOverallPace(double totalDistanceKm, int totalMovingSeconds) {
    if (totalDistanceKm <= 0 || totalMovingSeconds <= 0) return '--:--';

    final secondsPerKm = totalMovingSeconds / totalDistanceKm;
    final totalSeconds = secondsPerKm.floor();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return minutes.toString().padLeft(2, '0') +
        ':' +
        seconds.toString().padLeft(2, '0');
  }

  List<Activity> get _week {
    final today = DateUtils.dateOnly(DateTime.now());
    final start = today.subtract(const Duration(days: 6));
    return _activities.where((a) {
      final d = DateUtils.dateOnly(a.started);
      return !d.isBefore(start);
    }).toList();
  }

  double get _weekKm => _week.fold(0, (s, a) => s + a.distanceKm);
  String get _goalKmLabel =>
      _weeklyGoalKm.toStringAsFixed(_weeklyGoalKm % 1 == 0 ? 0 : 1);
  double get _monthGoalKm => _weeklyGoalKm * 4;
  double get _monthKm {
    final now = DateTime.now();
    return _activities
        .where((a) => a.started.year == now.year && a.started.month == now.month)
        .fold<double>(0, (s, a) => s + a.distanceKm);
  }
  int get _weekMoving => _week.fold(0, (s, a) => s + a.movingSeconds);
  double get _weekElevation =>
      _week.fold(0, (s, a) => s + a.elevationGainM);

  int get _streak {
    if (_activities.isEmpty) return 0;
    final days = <DateTime>{
      for (final a in _activities) DateUtils.dateOnly(a.started),
    };
    var day = DateUtils.dateOnly(DateTime.now());
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  String get _runnerName {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final name = (user?.displayName ?? '').trim();
      if (name.isNotEmpty) return name;
      final email = (user?.email ?? '').trim();
      if (email.contains('@')) return email.split('@').first;
    } catch (_) {
      // Firebase not ready: fall back to the default label below.
    }
    return 'Territory Runner';
  }

  String get _initials {
    final parts = _runnerName
        .split(RegExp(r'[\s._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'TR';
    if (parts.length == 1) {
      return String.fromCharCodes(parts.first.runes.take(2)).toUpperCase();
    }
    return (String.fromCharCode(parts[0].runes.first) +
            String.fromCharCode(parts[1].runes.first))
        .toUpperCase();
  }

  String _duration(int seconds) {
    if (seconds <= 0) return '0h 0m';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (h > 0) return h.toString() + 'h ' + m.toString() + 'm';
    return m.toString() + 'm';
  }

  String _pace(double value) {
    if (value <= 0) return '--:--';
    final m = value.floor();
    final s = ((value - m) * 60).round();
    return m.toString() + ':' + s.toString().padLeft(2, '0');
  }

  @override
  Widget build(BuildContext context) {
    final latest = _activities.isEmpty ? null : _activities.last;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: _blue,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 48),
          children: [
            _header(),
            const SizedBox(height: 14),
            _weekStrip(),
            const SizedBox(height: 14),
            _profileCard(),
            const SizedBox(height: 14),
            _miniStats(),
            const SizedBox(height: 14),
            _weeklyCard(),
            const SizedBox(height: 14),
            _quickActions(),
            const SizedBox(height: 14),
            _phase2Card(),
            const SizedBox(height: 14),
            V3FlagshipCard(latest: latest, territoryCells: _cells, coins: _coins, onOpenMap: widget.onOpenMap),
            const SizedBox(height: 18),
            _cardHeader('Last Activity'),
            const SizedBox(height: 8),
            latest == null ? _emptyActivity() : _activityCard(latest),
            const SizedBox(height: 18),
            _achievementGoalRow(),
          ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final first = _runnerName.split(RegExp(r'\s+')).first;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Dashboard',
                  style: TextStyle(
                      fontSize: 14,
                      color: _muted,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Hello, ' + first + ' \u{1F44B}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 30,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      color: _ink)),
            ],
          ),
        ),
        _darkCircle(Icons.calendar_month_rounded,
            () => widget.onOpenHistory(_allActivities)),
      ],
    );
  }

  Widget _weekStrip() {
    final now = DateUtils.dateOnly(DateTime.now());
    final sunday = DateTime(now.year, now.month, now.day - (now.weekday % 7));
    const names = <String>['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    const months = <String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final active = <DateTime>{
      for (final a in _activities) DateUtils.dateOnly(a.started),
    };
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Training Days',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: _ink)),
              ),
              Text(months[now.month - 1],
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _muted)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(7, (i) {
              final d = DateTime(sunday.year, sunday.month, sunday.day + i);
              final isToday = d == now;
              final did = active.contains(d);
              final Color fill =
                  did ? _lime : (isToday ? _sky : Colors.transparent);
              return Expanded(
                child: Column(
                  children: [
                    Text(names[i],
                        style: const TextStyle(
                            fontSize: 11,
                            color: _muted,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: fill,
                        border: isToday
                            ? Border.all(color: _charcoal, width: 1.5)
                            : null,
                      ),
                      child: did
                          ? const Icon(Icons.check_rounded,
                              size: 20, color: _charcoal)
                          : Text(d.day.toString(),
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _ink)),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _darkCircle(IconData icon, VoidCallback onTap, {double size = 48}) {
    return Material(
      color: _charcoal,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }

  Widget _miniStats() {
    return Row(
      children: [
        _miniStat(
            Icons.speed_rounded,
            _orange,
            Colors.white,
            'Avg pace',
            _isLoading || _activityLoadFailed
                ? '--:--'
                : _calculateOverallPace(_totalKm, _moving),
            'min per km'),
        const SizedBox(width: 12),
        _miniStat(
            Icons.timer_rounded,
            _lime,
            _charcoal,
            'Total time',
            _isLoading
                ? '...'
                : _activityLoadFailed
                    ? '--'
                    : _duration(_moving),
            'all activities'),
      ],
    );
  }

  Widget _miniStat(IconData icon, Color tint, Color iconColor, String label,
      String value, String sub) {
    return Expanded(
      child: _card(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 12),
            Text(label,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 11, color: _muted)),
            const SizedBox(height: 10),
            Text(value,
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w900, color: _ink)),
          ],
        ),
      ),
    );
  }

  Widget _profileCard() {
    final level = Progression.levelForXp(_xp);
    return _card(
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _softBlue,
              border: Border.all(color: _blue, width: 3),
            ),
            child: Center(
              child: Text(_initials,
                  style: TextStyle(
                      color: _blueDark,
                      fontSize: 21,
                      fontWeight: FontWeight.w900)),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(_runnerName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: _ink)),
                    ),
                    const SizedBox(width: 5),
                    Icon(Icons.workspace_premium_rounded,
                        color: Colors.amber.shade600, size: 20),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  gameConceptEnabled
                      ? 'Level ' + level.toString() + ' \u2022 ' + _cells.toString() + ' territory cells'
                      : 'Fitness tracker',
                  style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                ),
                if (gameConceptEnabled) ...[const SizedBox(height: 9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: Progression.progress(_xp),
                    minHeight: 7,
                    backgroundColor: _softBlue,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(_blue),
                  ),
                )],
              ],
            ),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('Total Distance',
                  style: TextStyle(fontSize: 11, color: _muted)),
              const SizedBox(height: 3),
              Text(
                  _isLoading
                      ? '...'
                      : _activityLoadFailed
                          ? '-- km'
                          : _totalKm.toStringAsFixed(1) + ' km',
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: _ink)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _phase2Card() {
    final p = _performance;
    final suggestion = _pathSuggestion;
    final challenge = _primaryChallenge;
    if (p == null || suggestion == null || challenge == null) {
      if (!_phase2Loading) return const SizedBox.shrink();
      return _card(
        child: const Row(
          children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 10),
            Text('Building your performance path...',
                style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
          ],
        ),
      );
    }

    return _card(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights_rounded, color: _blue, size: 23),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('Performance Path',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _ink)),
              ),
              Text(p.trend.toUpperCase(),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _blueDark)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _phaseMetric(p.activeDays.toString() + '/' +
                  ((p.periodEnd.difference(p.periodStart).inDays) + 1).toString(), 'Active days'),
              _vDivider(),
              _phaseMetric(p.consistencyScore.round().toString() + '%', 'Consistency'),
              _vDivider(),
              _phaseMetric(p.totalDistanceKm.toStringAsFixed(1) + ' km', '7-day distance'),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _softBlue, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(suggestion.title,
                    style: const TextStyle(fontWeight: FontWeight.w900, color: _ink)),
                const SizedBox(height: 4),
                Text(suggestion.action,
                    style: const TextStyle(fontSize: 12, height: 1.35, color: _muted)),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: Text('Challenge: ' + challenge.title,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _ink)),
              ),
              Text(_challengeLabel(challenge),
                  style: const TextStyle(fontSize: 11, color: _muted)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _challengeProgress,
              minHeight: 7,
              backgroundColor: _line,
              valueColor: const AlwaysStoppedAnimation<Color>(_blue),
            ),
          ),
        ],
      ),
    );
  }

  String _challengeLabel(Challenge c) {
    final unit = switch (c.metric) {
      ChallengeMetric.steps => 'steps',
      ChallengeMetric.distanceKm => 'km',
      ChallengeMetric.activeMinutes => 'min',
      ChallengeMetric.activeDays => 'days',
    };
    String num(double v) {
      final r = (v * 10).round() / 10;
      return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
    }
    return num(_challengeProgress * c.target) + ' / ' + num(c.target) + ' ' + unit;
  }

  Widget _phaseMetric(String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _ink)),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
        ],
      ),
    );
  }

  Widget _weeklyCard() {
    final progress = _weeklyGoalKm <= 0
        ? 0.0
        : (_weekKm / _weeklyGoalKm).clamp(0.0, 1.0);
    final today = DateUtils.dateOnly(DateTime.now());
    final labels = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return _card(
      color: _sky,
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department_rounded,
                  color: _blue, size: 23),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('Your Activity This Week',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _ink)),
              ),
              TextButton(
                onPressed: () => widget.onOpenHistory(_allActivities),
                style: TextButton.styleFrom(
                    foregroundColor: _ink, padding: EdgeInsets.zero),
                child: const Text('View details'),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              _metric(_weekKm.toStringAsFixed(1) + ' km', 'Distance'),
              _vDivider(),
              _metric(_duration(_weekMoving), 'Time'),
              _vDivider(),
              _metric(_weekElevation.round().toString() + ' m', 'Elevation'),
              _vDivider(),
              SizedBox(
                width: 60,
                height: 60,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 7,
                      backgroundColor: Colors.white,
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(_charcoal),
                    ),
                    Text((progress * 100).round().toString() + '%',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ],
          ),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('Weekly goal',
                style: TextStyle(fontSize: 11, color: _muted)),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 78,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final date = today.subtract(Duration(days: 6 - i));
                final km = _week
                    .where((a) => DateUtils.dateOnly(a.started) == date)
                    .fold<double>(0, (s, a) => s + a.distanceKm);
                final maxKm = List.generate(7, (j) {
                  final d = today.subtract(Duration(days: 6 - j));
                  return _week
                      .where((a) => DateUtils.dateOnly(a.started) == d)
                      .fold<double>(0, (s, a) => s + a.distanceKm);
                }).fold<double>(1, (max, v) => v > max ? v : max);
                final h = km <= 0 ? 7.0 : (9 + (km / maxKm) * 43).clamp(9.0, 52.0);
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        width: 14,
                        height: h,
                        decoration: BoxDecoration(
                          color: km > 0 ? _charcoal : Colors.white.withOpacity(.75),
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(labels[i],
                          style: const TextStyle(
                              fontSize: 11,
                              color: _muted,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 3),
          Text(_weekKm.toStringAsFixed(1) + ' / ' + _goalKmLabel + ' km this week',
              style: const TextStyle(
                  fontSize: 11,
                  color: _muted,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _metric(String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: _ink)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(
        width: 1,
        height: 34,
        color: _line,
        margin: const EdgeInsets.symmetric(horizontal: 8),
      );

  Widget _quickActions() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 60,
            child: FilledButton.icon(
              onPressed: widget.onRecord,
              icon: const Icon(Icons.play_arrow_rounded, size: 28),
              label: const Text('Start Activity',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              style: FilledButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        _darkCircle(Icons.map_rounded, widget.onOpenMap, size: 60),
        const SizedBox(width: 10),
        _darkCircle(Icons.bar_chart_rounded,
            () => widget.onOpenHistory(_allActivities),
            size: 60),
      ],
    );
  }

  Widget _section(String title, String action, VoidCallback onTap) {
    return Row(
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w900, color: _ink)),
        const Spacer(),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
              foregroundColor: _ink, padding: EdgeInsets.zero),
          child: Text(action),
        ),
        const Icon(Icons.chevron_right, size: 18),
      ],
    );
  }

  Widget _activityCard(Activity a) {
    return _card(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => widget.onOpenActivity(a),
        borderRadius: BorderRadius.circular(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 155,
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                child: CustomPaint(
                  painter: _RoutePainter(a.points),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 14,
                        top: 13,
                        child: _darkPill('Last Activity',
                            Icons.directions_run_rounded),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(.62),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                            Text(a.sport,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 3),
                            Text(
                              a.distanceKm.toStringAsFixed(1) +
                                  ' km  •  ' +
                                  _duration(a.movingSeconds) +
                                  '  •  ' +
                                  _pace(a.avgPaceMinPerKm) +
                                  '/km',
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700),
                            ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 12, 15, 13),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_outlined,
                      size: 14, color: _muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      a.started.day.toString() +
                          '/' +
                          a.started.month.toString() +
                          '/' +
                          a.started.year.toString(),
                      style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Text('View activity',
                      style: TextStyle(
                          color: _blueDark,
                          fontSize: 12,
                          fontWeight: FontWeight.w900)),
                  const Icon(Icons.chevron_right, color: _blueDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _darkPill(String text, IconData icon) {
    return DecoratedBox(
      decoration: BoxDecoration(
          color: Colors.black.withOpacity(.55),
          borderRadius: BorderRadius.circular(30)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 5),
            Text(text,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _achievementGoalRow() {
    final goal = (_monthKm / _monthGoalKm).clamp(0.0, 1.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _card(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cardHeader('Achievements', 'See all',
                    () => widget.onOpenHistory(_allActivities), true),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _badge(Icons.directions_run_rounded,
                        _activities.length.toString(), 'Runs'),
                    _badge(Icons.local_fire_department_rounded, _streak.toString(), 'Streak'),
                    _badge(Icons.route_rounded,
                        _activities.fold<double>(0, (s, a) => s + a.distanceKm).toStringAsFixed(0), 'Km'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _card(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cardHeader('This Month'),
                const SizedBox(height: 13),
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: goal,
                            strokeWidth: 7,
                            backgroundColor: _softBlue,
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(_blue),
                          ),
                          Text((goal * 100).round().toString() + '%',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w900)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Run ' + _monthGoalKm.toStringAsFixed(0) + ' km',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(_monthKm.toStringAsFixed(0) + ' / ' + _monthGoalKm.toStringAsFixed(0) + ' km',
                              style: const TextStyle(
                                  fontSize: 11, color: _muted)),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: goal,
                              minHeight: 5,
                              backgroundColor: _softBlue,
                              valueColor:
                                  const AlwaysStoppedAnimation<Color>(_blue),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _cardHeader(String title, [String? action, VoidCallback? onTap, bool compact = false]) {
    return Row(
      children: [
        Expanded(
          child: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w900, color: _ink)),
        ),
        if (action != null && onTap != null) ...[
          const SizedBox(width: 8),
          InkWell(
            onTap: onTap,
            child: Row(
              children: [
                if (!compact)
                  Text(action,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800)),
                Icon(Icons.chevron_right, size: compact ? 20 : 15, semanticLabel: action),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _badge(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration:
                const BoxDecoration(color: _softBlue, shape: BoxShape.circle),
            child: Icon(icon, color: _blueDark, size: 20),
          ),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w900)),
          Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
        ],
      ),
    );
  }

  Widget _emptyActivity() {
    return _card(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
                color: _softBlue, shape: BoxShape.circle),
            child: const Icon(Icons.directions_run_rounded,
                color: _blue, size: 27),
          ),
          const SizedBox(height: 9),
          const Text('No activities yet',
              style:
                  TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text(
            'Start your first activity and your route will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: widget.onRecord,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start Activity'),
            style: FilledButton.styleFrom(
                backgroundColor: _blue, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _card(
      {required Widget child, EdgeInsetsGeometry? padding, Color? color}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? _cardFill,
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
  }
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.points);
  final List<ActivityPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF365B46));

    final grid = Paint()
      ..color = Colors.white.withOpacity(.08)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 25) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 25) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final path = Path();
    if (points.length >= 2) {
      final latMin =
          points.map((p) => p.lat).reduce((a, b) => a < b ? a : b);
      final latMax =
          points.map((p) => p.lat).reduce((a, b) => a > b ? a : b);
      final lngMin =
          points.map((p) => p.lng).reduce((a, b) => a < b ? a : b);
      final lngMax =
          points.map((p) => p.lng).reduce((a, b) => a > b ? a : b);
      final latSpan =
          (latMax - latMin).abs() < .00001 ? .00001 : latMax - latMin;
      final lngSpan =
          (lngMax - lngMin).abs() < .00001 ? .00001 : lngMax - lngMin;

      for (var i = 0; i < points.length; i++) {
        final p = points[i];
        final x = 18 + ((p.lng - lngMin) / lngSpan) * (size.width - 36);
        final y = 18 + ((latMax - p.lat) / latSpan) * (size.height - 36);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
    } else {
      path.moveTo(size.width * .12, size.height * .72);
      path.cubicTo(size.width * .30, size.height * .15,
          size.width * .55, size.height * .78, size.width * .87,
          size.height * .27);
    }

    final glow = Paint()
      ..color = const Color(0xFFB8F36B).withOpacity(.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, glow);

    final route = Paint()
      ..color = const Color(0xFFB8F36B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, route);

    final metrics = path.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final first = metrics.first.getTangentForOffset(0);
      final last =
          metrics.last.getTangentForOffset(metrics.last.length);
      if (first != null) {
        canvas.drawCircle(first.position, 8, Paint()..color = Colors.white);
        canvas.drawCircle(first.position, 5, Paint()..color = _blue);
      }
      if (last != null) {
        canvas.drawCircle(last.position, 8, Paint()..color = Colors.white);
        canvas.drawCircle(last.position, 5,
            Paint()..color = Colors.redAccent);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.points != points;
}
