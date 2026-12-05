import 'activity_store.dart';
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

const _green = Color(0xFF12A150);
const _greenDark = Color(0xFF087A3D);
const _softGreen = Color(0xFFEAF8EF);
const _ink = Color(0xFF14191F);
const _muted = Color(0xFF6B7280);
const _line = Color(0xFFE5E7EB);
const _bg = Color(0xFFF6F7F8);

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
  List<Activity> _activities = <Activity>[];
  int _cells = 0;
  int _coins = 0;
  int _xp = 0;
  PerformanceSnapshot? _performance;
  PathSuggestion? _pathSuggestion;
  Challenge? _primaryChallenge;
  double _challengeProgress = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    PerformanceSnapshot? performance;
    PathSuggestion? suggestion;
    Challenge? challenge;
    var challengeProgress = 0.0;
    try {
      performance = await Phase2Runtime.snapshot();
      suggestion = await Phase2Runtime.suggestion();
      challenge = await Phase2Runtime.primaryChallenge();
      challengeProgress = await Phase2Runtime.primaryChallengeProgress();
    } catch (_) {
      // The core Home data remains usable if the Phase 2 layer is unavailable.
    }
    final loadedActivities = await ActivityStore.loadAll();
      setState(() {
      _activities = loadedActivities;
      _cells = (p.getStringList(_cellsKey) ?? <String>[]).length;
      _coins = p.getInt(_coinsKey) ?? 0;
      _xp = p.getInt(_xpKey) ?? 0;
      _performance = performance;
      _pathSuggestion = suggestion;
      _primaryChallenge = challenge;
      _challengeProgress = challengeProgress;
    });
  }

  double get _totalKm => _activities.fold(0, (s, a) => s + a.distanceKm);
  int get _moving => _activities.fold(0, (s, a) => s + a.movingSeconds);

  List<Activity> get _week {
    final today = DateUtils.dateOnly(DateTime.now());
    final start = today.subtract(const Duration(days: 6));
    return _activities.where((a) {
      final d = DateUtils.dateOnly(a.started);
      return !d.isBefore(start);
    }).toList();
  }

  double get _weekKm => _week.fold(0, (s, a) => s + a.distanceKm);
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

  String _duration(int seconds) {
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
      body: RefreshIndicator(
        color: _green,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
          children: [
            _header(),
            const SizedBox(height: 14),
            _profileCard(),
            const SizedBox(height: 14),
            _weeklyCard(),
            const SizedBox(height: 14),
            _phase2Card(),
            const SizedBox(height: 14),
            V3FlagshipCard(latest: latest, territoryCells: _cells, coins: _coins, onOpenMap: widget.onOpenMap),
            const SizedBox(height: 14),
            _quickActions(),
            const SizedBox(height: 18),
            _section('Last Activity', 'View details',
                () => widget.onOpenHistory(_activities)),
            const SizedBox(height: 8),
            latest == null ? _emptyActivity() : _activityCard(latest),
            const SizedBox(height: 18),
            _achievementGoalRow(),
            const SizedBox(height: 18),
            _communityCard(),
            const SizedBox(height: 18),
            _quickStats(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _softGreen,
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.terrain_rounded, color: _green, size: 30),
        ),
        const SizedBox(width: 11),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Territory',
                  style: TextStyle(
                      fontSize: 26,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      color: _ink)),
              SizedBox(height: 6),
              Text('Explore • Track • Achieve',
                  style: TextStyle(
                      fontSize: 12,
                      color: _muted,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        _iconButton(Icons.search),
        const SizedBox(width: 6),
        _iconButton(Icons.notifications_none_rounded),
        const SizedBox(width: 6),
        _iconButton(Icons.settings_outlined),
      ],
    );
  }

  Widget _iconButton(IconData icon) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {},
        child: SizedBox(
          width: 41,
          height: 41,
          child: Icon(icon, color: _ink, size: 21),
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
              color: _softGreen,
              border: Border.all(color: _green, width: 3),
            ),
            child: const Center(
              child: Text('DK',
                  style: TextStyle(
                      color: _greenDark,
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
                    const Flexible(
                      child: Text('Territory Runner',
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
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
                if (gameConceptEnabled) ...[const SizedBox(height: 9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: Progression.progress(_xp),
                    minHeight: 7,
                    backgroundColor: _softGreen,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(_green),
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
                  style: TextStyle(fontSize: 9, color: _muted)),
              const SizedBox(height: 3),
              Text(_totalKm.toStringAsFixed(1) + ' km',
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
              const Icon(Icons.insights_rounded, color: _green, size: 23),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('Performance Path',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _ink)),
              ),
              Text(p.trend.toUpperCase(),
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _greenDark)),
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
            decoration: BoxDecoration(color: _softGreen, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(suggestion.title,
                    style: const TextStyle(fontWeight: FontWeight.w900, color: _ink)),
                const SizedBox(height: 4),
                Text(suggestion.action,
                    style: const TextStyle(fontSize: 11, height: 1.35, color: _muted)),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: Text(challenge.title + '  •  ' +
                    (_challengeProgress * 100).round().toString() + '%',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _ink)),
              ),
              Text(challenge.target.toString(),
                  style: const TextStyle(fontSize: 10, color: _muted)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _challengeProgress,
              minHeight: 7,
              backgroundColor: _line,
              valueColor: const AlwaysStoppedAnimation<Color>(_green),
            ),
          ),
        ],
      ),
    );
  }

  Widget _phaseMetric(String value, String label) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _ink)),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(fontSize: 9, color: _muted)),
        ],
      ),
    );
  }

  Widget _weeklyCard() {
    final progress = (_weekKm / 50).clamp(0.0, 1.0);
    final today = DateUtils.dateOnly(DateTime.now());
    final labels = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return _card(
      padding: const EdgeInsets.fromLTRB(17, 16, 17, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department_rounded,
                  color: _green, size: 23),
              const SizedBox(width: 7),
              const Expanded(
                child: Text('Your Activity This Week',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _ink)),
              ),
              TextButton(
                onPressed: () => widget.onOpenHistory(_activities),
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
                      backgroundColor: _softGreen,
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(_green),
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
                style: TextStyle(fontSize: 9, color: _muted)),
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
                final maxKm = _week.fold<double>(
                    1, (max, a) => a.distanceKm > max ? a.distanceKm : max);
                final h = km == 0 ? 7.0 : 9 + (km / maxKm) * 43;
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        width: 14,
                        height: h,
                        decoration: BoxDecoration(
                          color: km > 0 ? _green : _softGreen,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(labels[i],
                          style: const TextStyle(
                              fontSize: 9,
                              color: _muted,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 3),
          Text(_weekKm.toStringAsFixed(1) + ' / 50 km this week',
              style: const TextStyle(
                  fontSize: 10,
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
          Text(label, style: const TextStyle(fontSize: 9, color: _muted)),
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
    final items = <List<dynamic>>[
      [Icons.play_circle_fill_rounded, 'Start', 'Activity', widget.onRecord],
      [Icons.location_on_rounded, 'Explore', 'Map', widget.onOpenMap],
      [Icons.emoji_events_rounded, 'Challenges', '', () => _soon('Challenges')],
      [Icons.bar_chart_rounded, 'Stats', '', () => widget.onOpenHistory(_activities)],
      [Icons.person_rounded, 'Profile', '', () => _soon('Profile')],
    ];

    return Row(
      children: items.map((item) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: item[3] as VoidCallback,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      Icon(item[0] as IconData, color: _greenDark, size: 27),
                      const SizedBox(height: 6),
                      Text(item[1] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: _ink)),
                      if ((item[2] as String).isNotEmpty)
                        Text(item[2] as String,
                            style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: _ink)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _soon(String name) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(name + ' is coming in the next feature phase.'),
        behavior: SnackBarBehavior.floating,
      ),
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
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 155,
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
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
                        left: 15,
                        bottom: 12,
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
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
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
                          fontSize: 10,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const Text('View activity',
                      style: TextStyle(
                          color: _greenDark,
                          fontSize: 11,
                          fontWeight: FontWeight.w900)),
                  const Icon(Icons.chevron_right, color: _greenDark),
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
                    fontSize: 9,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _achievementGoalRow() {
    final goal = (_weekKm / 100).clamp(0.0, 1.0);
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
                    () => widget.onOpenHistory(_activities)),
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
                _cardHeader('Your Goal', 'Edit', () => _soon('Goals')),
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
                            backgroundColor: _softGreen,
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(_green),
                          ),
                          Text((goal * 100).round().toString() + '%',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w900)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Run 100 km',
                              style: TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(_weekKm.toStringAsFixed(0) + ' / 100 km',
                              style: const TextStyle(
                                  fontSize: 9, color: _muted)),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: goal,
                              minHeight: 5,
                              backgroundColor: _softGreen,
                              valueColor:
                                  const AlwaysStoppedAnimation<Color>(_green),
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

  Widget _cardHeader(String title, String action, VoidCallback onTap) {
    return Row(
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w900, color: _ink)),
        const Spacer(),
        InkWell(
          onTap: onTap,
          child: Row(
            children: [
              Text(action,
                  style: const TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w800)),
              const Icon(Icons.chevron_right, size: 15),
            ],
          ),
        ),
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
                const BoxDecoration(color: _softGreen, shape: BoxShape.circle),
            child: Icon(icon, color: _greenDark, size: 20),
          ),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w900)),
          Text(label, style: const TextStyle(fontSize: 8, color: _muted)),
        ],
      ),
    );
  }

  Widget _communityCard() {
    return _card(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(
                color: _softGreen, shape: BoxShape.circle),
            child: const Icon(Icons.groups_rounded, color: _greenDark),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Community',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                SizedBox(height: 3),
                Text('Challenges and social features are coming next.',
                    style: TextStyle(fontSize: 9, color: _muted)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: _greenDark),
        ],
      ),
    );
  }

  Widget _quickStats() {
    final avg = _activities.isEmpty
        ? 0.0
        : _activities.fold<double>(0, (s, a) => s + a.avgPaceMinPerKm) /
            _activities.length;

    return _card(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Quick Stats',
                  style:
                      TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
              const Spacer(),
              const Icon(Icons.bar_chart_rounded,
                  color: _greenDark, size: 20),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              _stat(_pace(avg), 'Avg Pace'),
              if (gameConceptEnabled) _stat(_coins.toString(), 'Coins'),
              if (gameConceptEnabled) _stat(_cells.toString(), 'Territory'),
              _stat(_duration(_moving), 'Moving Time'),
              _stat(_streak.toString(), 'Day Streak'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 8, color: _muted)),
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
                color: _softGreen, shape: BoxShape.circle),
            child: const Icon(Icons.directions_run_rounded,
                color: _green, size: 27),
          ),
          const SizedBox(height: 9),
          const Text('No activities yet',
              style:
                  TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text(
            'Start your first activity and your route will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: _muted),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: widget.onRecord,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start Activity'),
            style: FilledButton.styleFrom(
                backgroundColor: _green, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: _line),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(.035),
              blurRadius: 16,
              offset: const Offset(0, 7))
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
        canvas.drawCircle(first.position, 5, Paint()..color = _green);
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
