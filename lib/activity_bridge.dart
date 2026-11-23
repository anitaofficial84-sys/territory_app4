import 'activity_model.dart';
import 'daily_activity.dart';
import 'daily_activity_store.dart';

/// Keeps the per-day aggregates (used by Performance, Challenges and Path
/// suggestions) in sync with saved recordings.
class DailyActivityBridge {
  DailyActivityBridge._();

  /// Rebuilds the aggregate for every day that has a recording. Steps and
  /// calories already stored for a day (e.g. from Health Connect) are kept.
  static Future<void> recordSaved(
    List<Activity> activities, {
    DailyActivityStore? store,
  }) async {
    final target = store ?? DailyActivityStore();
    final existing = await target.load();
    final byDay = <DateTime, DailyActivity>{
      for (final d in existing) DateTime(d.date.year, d.date.month, d.date.day): d,
    };
    final days = <DateTime>{
      for (final a in activities)
        DateTime(a.started.year, a.started.month, a.started.day),
    };
    for (final day in days) {
      final previous = byDay[day];
      byDay[day] = DailyActivity.fromActivities(
        day,
        activities,
        steps: previous?.steps ?? 0,
        activeCalories: previous?.activeCalories ?? 0,
      );
    }
    await target.saveAll(byDay.values);
  }
}
