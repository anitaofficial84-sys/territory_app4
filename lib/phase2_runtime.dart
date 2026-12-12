import 'activity_store.dart';
import 'activity_model.dart';
import 'challenge_system.dart';
import 'daily_activity.dart';
import 'daily_activity_store.dart';
import 'path_suggestion_engine.dart';
import 'performance_engine.dart';
import 'performance_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Phase2Runtime {
  static const _activitiesKey = 'territory_activities_v2';
  static final _store = DailyActivityStore();
  static const _performance = PerformanceEngine();
  static const _path = PathSuggestionEngine();
  static const _challenges = ChallengeSystem();

  static Future<void> recordActivity(Activity activity) async {
    final prefs = await SharedPreferences.getInstance();
    final activities =
        await ActivityStore.loadAll();

    if (!activities.any((item) => item.id == activity.id)) {
      activities.add(activity);
    }

    final day = DateTime(
      activity.started.year,
      activity.started.month,
      activity.started.day,
    );
    // Keep steps/calories already stored for the day (e.g. Health Connect).
    final existing = await _store.forDate(day);
    await _store.upsert(
      DailyActivity.fromActivities(
        day,
        activities,
        steps: existing?.steps ?? 0,
        activeCalories: existing?.activeCalories ?? 0,
      ),
    );
  }

  static Future<PerformanceSnapshot> snapshot({
    DateTime? endDate,
  }) async {
    final history = await _store.load();
    return _performance.calculate(
      history: history,
      periodEnd: endDate ?? DateTime.now(),
    );
  }

  static Future<PathSuggestion> suggestion({
    DateTime? endDate,
  }) async {
    return _path.suggest(
      await snapshot(endDate: endDate),
    );
  }

  static Future<Challenge> primaryChallenge({
    DateTime? endDate,
  }) async {
    final end = endDate ?? DateTime.now();
    final performance = await snapshot(endDate: end);
    return _challenges
        .generate(performance: performance)
        .first;
  }

  static Future<double> primaryChallengeProgress({
    DateTime? endDate,
  }) async {
    final end = endDate ?? DateTime.now();
    final history = await _store.load();
    final performance =
        _performance.calculate(history: history, periodEnd: end);
    final challenge =
        _challenges.generate(performance: performance).first;
    return challenge.completion(history, end);
  }
}
