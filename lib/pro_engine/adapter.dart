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
}
