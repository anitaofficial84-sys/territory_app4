import 'activity_store.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_model.dart';
import 'advanced_stats.dart';
import 'custom_goals.dart';
import 'daily_activity.dart';
import 'export_service.dart';
import 'pro_engine/coach_screen.dart';
import 'theme/app_colors.dart';
import 'theme/app_typography.dart';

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

/// Pro-only tools shown on the Insights tab. Locked tools open the paywall.
class ProToolsSection extends StatefulWidget {
  const ProToolsSection({
    super.key,
    required this.isPro,
    required this.history,
    required this.onUpgrade,
  });

  final bool isPro;
  final List<DailyActivity> history;
  final VoidCallback onUpgrade;

  @override
  State<ProToolsSection> createState() => _ProToolsSectionState();
}

class _ProToolsSectionState extends State<ProToolsSection> {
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

  void _gate(VoidCallback action) {
    action();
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
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: const BorderSide(color: AppColors.border),
          ),
          title: const Text(
            'Custom goal (last 7 days)',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButton<GoalMetric>(
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  iconEnabledColor: AppColors.primary,
                  dropdownColor: AppColors.surface,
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
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Target (${CustomGoal.unitOf(metric)})',
                  errorText: error,
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            if (_goal != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                ),
                onPressed: () => Navigator.pop(ctx, const _GoalEdit.remove()),
                child: const Text('Remove'),
              ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary.withOpacity(0.16),
                foregroundColor: AppColors.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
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
      onTap: () => _gate(onTap),
    );
  }

  @override
  Widget build(BuildContext context) {
    final goal = _goal;
    final now = DateTime.now();
    return Card(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withOpacity(0.05),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.border),
      ),
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text('Tools',
                style: AppTypography.heading.copyWith(fontSize: 15)),
          ),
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
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text('Advanced stats'),
      ),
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
