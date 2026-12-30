import 'daily_activity.dart';
import 'daily_activity_store.dart';
import 'security/data_integrity.dart';

enum HealthStatus { unavailable, needsInstall, needsPermission, ready }

/// Steps and active calories for one calendar day, as reported by the phone's
/// health platform.
class HealthDaySummary {
  final DateTime date;
  final int steps;
  final double activeCalories;

  const HealthDaySummary({
    required this.date,
    required this.steps,
    required this.activeCalories,
  });
}

abstract class HealthDataSource {
  Future<HealthStatus> status();
  Future<bool> requestPermission();
  Future<void> openInstall();
  Future<List<HealthDaySummary>> fetchDays(DateTime start, DateTime end);
}

/// Merges health-platform data into the per-day aggregates.
///
/// Rules (kept simple so syncing is idempotent and never double counts):
/// - steps and active calories come from the health platform and REPLACE the
///   stored values for that day;
/// - distance, active time and session count always come from Territory
///   recordings and are never touched here;
/// - implausible values are ignored instead of being stored.
class HealthSync {
  HealthSync({required this.source, DailyActivityStore? store})
      : store = store ?? DailyActivityStore();

  final HealthDataSource source;
  final DailyActivityStore store;

  static DailyActivity mergeDay(DailyActivity? existing, HealthDaySummary s) {
    final day = DateTime(s.date.year, s.date.month, s.date.day);
    final base = existing ??
        DailyActivity(
          date: day,
          steps: 0,
          distanceKm: 0,
          activeSeconds: 0,
          activeCalories: 0,
          sessions: 0,
        );
    return base.copyWith(
      date: day,
      steps: s.steps,
      activeCalories: s.activeCalories,
    );
  }

  static bool isPlausible(HealthDaySummary s) =>
      s.steps >= 0 &&
      s.steps <= DataIntegrity.maxDailySteps &&
      s.activeCalories.isFinite &&
      s.activeCalories >= 0 &&
      s.activeCalories <= DataIntegrity.maxDailyCalories;

  /// Returns how many days changed.
  Future<int> sync({int days = 7, DateTime? now}) async {
    final n = now ?? DateTime.now();
    final end = DateTime(n.year, n.month, n.day);
    final start = DateTime(end.year, end.month, end.day - (days - 1));
    final fetched = await source.fetchDays(start, end);
    final byDay = <DateTime, DailyActivity>{
      for (final d in await store.load())
        DateTime(d.date.toLocal().year, d.date.toLocal().month, d.date.toLocal().day): d,
    };

    var changed = 0;
    for (final s in fetched) {
      if (!isPlausible(s)) continue;
      final localDate = s.date.toLocal();
      final day = DateTime(localDate.year, localDate.month, localDate.day);
      final previous = byDay[day];
      if (previous == null && s.steps == 0 && s.activeCalories == 0) continue;
      if (previous != null &&
          s.steps == 0 &&
          s.activeCalories == 0 &&
          (previous.steps > 0 || previous.activeCalories > 0)) {
        continue;
      }
      final merged = mergeDay(previous, s);
      if (previous != null &&
          previous.steps == merged.steps &&
          previous.activeCalories == merged.activeCalories) {
        continue;
      }
      byDay[day] = merged;
      changed++;
    }
    if (changed > 0) await store.saveAll(byDay.values);
    return changed;
  }
}
