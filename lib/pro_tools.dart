import 'activity_store.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_model.dart';
import 'advanced_stats.dart';
import 'custom_goals.dart';
import 'daily_activity.dart';
import 'export_service.dart';
import 'pro_engine/coach_screen.dart';

const String _activitiesKey = 'territory_activities_v2';

class _GoalEdit {
  final CustomGoal? goal;
  final bool remove;
  const _GoalEdit.save(CustomGoal this.goal) : remove = false;
  const _GoalEdit.remove()
      : goal = null,
        remove = true;
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Tools shown on the Insights tab. Everything here is free for everyone.
class ToolsSection extends StatefulWidget {
  const ToolsSection({super.key, required this.history});

  final List<DailyActivity> history;

  @override
  State<ToolsSection> createState() => _ToolsSectionState();
}

class _ToolsSectionState extends State<ToolsSection> {
  List<Activity> _activities = <Activity>[];
  CustomGoal? _goal;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final activities = await ActivityStore.loadAll();
    final goal = await CustomGoalStore.load();
    if (!mounted) return;
    setState(() {
      _activities = activities;
      _goal = goal;
    });
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _openStats() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AdvancedStatsScreen(activities: _activities),
    ));
  }

  Future<void> _editGoal() async {
    var metric = _goal?.metric ?? GoalMetric.distanceKm;
    final controller =
        TextEditingController(text: _goal == null ? '' : _fmt(_goal!.target));
    String? error;
    final result = await showDialog<_GoalEdit>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Custom goal (last 7 days)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<GoalMetric>(
                isExpanded: true,
                value: metric,
                items: [
                  for (final m in GoalMetric.values)
                    DropdownMenuItem<GoalMetric>(
                      value: m,
                      child: Text(CustomGoal.label(m)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => metric = v);
                },
              ),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Target (${CustomGoal.unitOf(metric)})',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            if (_goal != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, const _GoalEdit.remove()),
                child: const Text('Remove'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final v =
                    double.tryParse(controller.text.trim().replaceAll(',', '.'));
                final goal = v == null ? null : CustomGoal.create(metric, v);
                if (goal == null) {
                  setLocal(() => error = 'Enter a valid target');
                } else {
                  Navigator.pop(ctx, _GoalEdit.save(goal));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null) return;
    if (result.remove) {
      await CustomGoalStore.clear();
    } else if (result.goal != null) {
      await CustomGoalStore.save(result.goal!);
    }
    await _load();
  }

  void _openExport() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('Activities (CSV)'),
              subtitle: Text('${_activities.length} activities'),
              onTap: () => _export(
                ctx,
                _activities.isNotEmpty,
                'territory_activities.csv',
                'text/csv',
                () => ExportBuilder.activitiesCsv(_activities),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.calendar_view_week_outlined),
              title: const Text('Daily totals (CSV)'),
              subtitle: Text('${widget.history.length} days'),
              onTap: () => _export(
                ctx,
                widget.history.isNotEmpty,
                'territory_daily_totals.csv',
                'text/csv',
                () => ExportBuilder.dailyCsv(widget.history),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.route_outlined),
              title: const Text('GPS tracks (GPX)'),
              subtitle: const Text('Works with Strava, Garmin and others'),
              onTap: () => _export(
                ctx,
                _activities.any((a) => a.points.isNotEmpty),
                'territory_tracks.gpx',
                'application/gpx+xml',
                () => ExportBuilder.gpx(_activities),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export(
    BuildContext sheetContext,
    bool hasData,
    String fileName,
    String mime,
    String Function() build,
  ) async {
    Navigator.pop(sheetContext);
    if (!hasData) {
      _snack('Nothing to export yet.');
      return;
    }
    try {
      await ExportService.shareFile(
        fileName: fileName,
        content: build(),
        mimeType: mime,
      );
    } catch (_) {
      _snack('Could not open the share sheet.');
    }
  }

  void _openCoach() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CoachScreen(history: widget.history),
    ));
  }

  Future<void> _shareSummary() async {
    try {
      await ExportService.shareText(AdvancedStats.weeklySummary(
        history: widget.history,
        now: DateTime.now(),
      ));
    } catch (_) {
      _snack('Could not open the share sheet.');
    }
  }

  Widget _tile(IconData icon, String title, Widget subtitle, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle,
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _bestEfforts() {
    final efforts = AdvancedStats.bestEfforts(_activities);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          for (final km in AdvancedStats.effortDistancesKm)
            Expanded(
              child: Column(
                children: [
                  Text(
                    efforts[km] == null
                        ? '\u2014'
                        : StatsFormat.duration(efforts[km]!.seconds),
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text('Best ${_fmt(km)} km',
                      style:
                          const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final goal = _goal;
    final now = DateTime.now();
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text('Tools',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          _bestEfforts(),
          _tile(
            Icons.query_stats,
            'Advanced stats',
            const Text('Best 1/5/10 km, weekly pace, longest run'),
            _openStats,
          ),
          _tile(
            Icons.flag_outlined,
            'Custom goal',
            goal == null
                ? const Text('Set your own 7-day target')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${CustomGoal.label(goal.metric)}: ${_fmt(goal.progress(widget.history, now))} / ${_fmt(goal.target)} ${goal.unit}'),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: goal.completion(widget.history, now),
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ],
                  ),
            _editGoal,
          ),
          _tile(
            Icons.ios_share,
            'Export data',
            const Text('CSV and GPX'),
            _openExport,
          ),
          _tile(
            Icons.summarize_outlined,
            'Share weekly summary',
            const Text('Text summary of the last 7 days'),
            _shareSummary,
          ),
          _tile(
            Icons.event_available_outlined,
            'Today\'s plan',
            const Text('Push, maintain or recover - based on your own data'),
            _openCoach,
          ),
        ],
      ),
    );
  }
}

class AdvancedStatsScreen extends StatelessWidget {
  const AdvancedStatsScreen({super.key, required this.activities});

  final List<Activity> activities;

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final efforts = AdvancedStats.bestEfforts(activities);
    final longest = AdvancedStats.longest(activities);
    final weeks = AdvancedStats.weeklyPace(activities);
    var elevation = 0.0;
    var distance = 0.0;
    for (final a in activities) {
      elevation += a.elevationGainM;
      distance += a.distanceKm;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Advanced stats')),
      body: activities.isEmpty
          ? const Center(child: Text('Record an activity to see your stats.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Best efforts',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                for (final km in AdvancedStats.effortDistancesKm)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${_fmt(km)} km'),
                    subtitle: efforts[km] == null
                        ? null
                        : Text(
                            '${StatsFormat.pace(efforts[km]!.paceMinPerKm)} \u2022 ${_date(efforts[km]!.date)}'),
                    trailing: Text(
                      efforts[km] == null
                          ? '\u2014'
                          : StatsFormat.duration(efforts[km]!.seconds),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                const Divider(),
                if (longest != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Longest activity'),
                    subtitle: Text(_date(longest.started)),
                    trailing: Text('${longest.distanceKm.toStringAsFixed(2)} km',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('All time'),
                  subtitle: Text('${activities.length} activities'),
                  trailing: Text(
                      '${distance.toStringAsFixed(1)} km \u2022 ${elevation.toStringAsFixed(0)} m up',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const Divider(),
                const Text('Weekly pace (last 8 weeks)',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                if (weeks.isEmpty) const Text('No activity in the last 8 weeks.'),
                for (final w in weeks)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('Week of ${_date(w.weekStart)}'),
                    subtitle: Text(
                        '${w.distanceKm.toStringAsFixed(1)} km \u2022 ${w.activities} activities'),
                    trailing: Text(StatsFormat.pace(w.paceMinPerKm),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
    );
  }
}
