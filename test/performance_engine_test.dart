import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/performance_engine.dart';

void main() {
  final engine = const PerformanceEngine();

  test('aggregates current 7-day performance', () {
    final end = DateTime(2026, 11, 22);

    final history = [
      DailyActivity(
        date: DateTime(2026, 11, 22),
        steps: 10000,
        distanceKm: 7.0,
        activeSeconds: 3600,
        activeCalories: 500,
        sessions: 1,
      ),
      DailyActivity(
        date: DateTime(2026, 11, 21),
        steps: 8000,
        distanceKm: 5.0,
        activeSeconds: 1800,
        activeCalories: 300,
        sessions: 1,
      ),
      DailyActivity(
        date: DateTime(2026, 11, 20),
        steps: 0,
        distanceKm: 0,
        activeSeconds: 0,
        activeCalories: 0,
        sessions: 0,
      ),
    ];

    final result = engine.calculate(history: history, periodEnd: end);

    expect(result.totalSteps, 18000);
    expect(result.totalDistanceKm, 12.0);
    expect(result.totalActiveMinutes, 90);
    expect(result.activeDays, 2);
    expect(result.averageStepsPerActiveDay, 9000);
    expect(result.consistencyScore, closeTo(28.57, 0.01));
  });

  test('compares current period with previous period', () {
    final end = DateTime(2026, 11, 22);

    final history = [
      DailyActivity(
        date: DateTime(2026, 11, 22),
        steps: 12000,
        distanceKm: 8,
        activeSeconds: 3600,
        activeCalories: 400,
        sessions: 1,
      ),
      DailyActivity(
        date: DateTime(2026, 11, 15),
        steps: 6000,
        distanceKm: 4,
        activeSeconds: 1800,
        activeCalories: 200,
        sessions: 1,
      ),
    ];

    final result = engine.calculate(history: history, periodEnd: end);

    expect(result.stepChangePercent, closeTo(100, 0.01));
    expect(result.distanceChangePercent, closeTo(100, 0.01));
    expect(result.activeMinutesChangePercent, closeTo(100, 0.01));
    expect(result.trend, 'improving');
  });
}
