import '../custom_goals.dart';
import '../daily_activity.dart';
import '../security/data_integrity.dart';
import '../wearable_data.dart';
import 'models.dart';

/// Maps Territory's existing data (DailyActivity, WearableDailySample)
/// onto the Pro coach models. Input is treated as untrusted, like
/// PerformanceEngine does.
class ProEngineAdapter {
  ProEngineAdapter._();

  /// One workout per recorded day. Effort (RPE) is ESTIMATED from average
  /// speed because the app does not collect perceived effort yet.
  static List<WorkoutRecord> workoutsFrom(List<DailyActivity> history) {
    final out = <WorkoutRecord>[];
    for (final d in history.where(DataIntegrity.isValidDailyActivity)) {
      if (d.activeSeconds <= 0) continue;
      out.add(WorkoutRecord(
        date: dayOnly(d.date),
        type: 'activity',
        durationMin: d.activeSeconds / 60.0,
        distanceKm: d.distanceKm,
        rpe: estimateEffort(d.distanceKm, d.activeSeconds),
      ));
    }
    return out;
  }

  static int estimateEffort(double distanceKm, int activeSeconds) {
    if (distanceKm <= 0 || activeSeconds <= 0) return 4;
    final kmh = distanceKm / (activeSeconds / 3600.0);
    if (kmh < 4) return 3;
    if (kmh < 6) return 4;
    if (kmh < 8) return 5;
    if (kmh < 10) return 6;
    if (kmh < 12) return 7;
    return 8;
  }

  /// Only resting heart rate exists today (no sleep / soreness source yet).
  static List<DailyRecovery> recoveryFrom(List<WearableDailySample> samples) {
    final out = <DailyRecovery>[];
    for (final s in samples) {
      final hr = s.restingHeartRate;
      if (hr != null && hr > 25 && hr < 220) {
        out.add(DailyRecovery(date: dayOnly(s.date), restingHr: hr));
      }
    }
    return out;
  }

  /// The user's own goal as the coach sees it, or null when none is set.
  static GoalSnapshot? goalFrom(
      CustomGoal? goal, List<DailyActivity> history, DateTime now) {
    if (goal == null) return null;
    final valid = history.where(DataIntegrity.isValidDailyActivity).toList();
    return GoalSnapshot(
      label: CustomGoal.label(goal.metric),
      unit: goal.unit,
      progress: goal.progress(valid, now),
      target: goal.target,
    );
  }

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Merges self-reported soreness (1-5, keyed by dayKey) into recovery records.
  static List<DailyRecovery> withSoreness(
      List<DailyRecovery> base, Map<String, int> soreness) {
    final out = <DailyRecovery>[];
    final used = <String>{};
    for (final r in base) {
      final k = dayKey(r.date);
      final s = soreness[k];
      if (s != null && s >= 1 && s <= 5) used.add(k);
      out.add(DailyRecovery(
        date: r.date,
        sleepHours: r.sleepHours,
        restingHr: r.restingHr,
        soreness: (s != null && s >= 1 && s <= 5) ? s : r.soreness,
      ));
    }
    for (final e in soreness.entries) {
      if (used.contains(e.key)) continue;
      final d = DateTime.tryParse(e.key);
      if (d == null || e.value < 1 || e.value > 5) continue;
      out.add(DailyRecovery(date: dayOnly(d), soreness: e.value));
    }
    return out;
  }
}
