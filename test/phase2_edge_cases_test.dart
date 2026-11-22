import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/challenge_system.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/performance_engine.dart';

void main() {
  const engine = PerformanceEngine();

  test('rejects a zero or negative performance period', () {
    expect(
      () => engine.calculate(
        history: const [],
        periodEnd: DateTime(2026, 11, 22),
        periodDays: 0,
      ),
      throwsArgumentError,
    );
    expect(
      () => engine.calculate(
        history: const [],
        periodEnd: DateTime(2026, 11, 22),
        periodDays: -2,
      ),
      throwsArgumentError,
    );
  });

  test('normalises timestamps and avoids counting duplicate daily snapshots', () {
    final result = engine.calculate(
      history: [
        DailyActivity(
          date: DateTime(2026, 11, 22, 8),
          steps: 4000,
          distanceKm: 2,
          activeSeconds: 1800,
          activeCalories: 100,
          sessions: 1,
        ),
        DailyActivity(
          date: DateTime(2026, 11, 22, 20),
          steps: 6000,
          distanceKm: 3,
          activeSeconds: 2400,
          activeCalories: 150,
          sessions: 1,
        ),
      ],
      periodEnd: DateTime(2026, 11, 22, 23, 59),
      periodDays: 1,
    );

    expect(result.activeDays, 1);
    expect(result.totalSteps, 6000);
    expect(result.totalDistanceKm, 3);
  });

  test('challenge progress safely handles invalid duration and target', () {
    const invalidDuration = Challenge(
      id: 'invalid_duration',
      title: 'Invalid',
      description: 'Invalid duration test',
      metric: ChallengeMetric.steps,
      target: 100,
      durationDays: 0,
    );
    const invalidTarget = Challenge(
      id: 'invalid_target',
      title: 'Invalid',
      description: 'Invalid target test',
      metric: ChallengeMetric.steps,
      target: 0,
      durationDays: 7,
    );

    expect(invalidDuration.progress([], DateTime(2026, 11, 22)), 0);
    expect(invalidDuration.completion([], DateTime(2026, 11, 22)), 0);
    expect(invalidTarget.completion([], DateTime(2026, 11, 22)), 0);
  });

  test('challenge progress does not double count duplicate daily snapshots', () {
    const challenge = Challenge(
      id: 'steps_dupes',
      title: 'Steps',
      description: 'Duplicate snapshot test',
      metric: ChallengeMetric.steps,
      target: 10000,
      durationDays: 7,
    );
    final history = [
      DailyActivity(
        date: DateTime(2026, 11, 22, 8),
        steps: 4000,
        distanceKm: 2,
        activeSeconds: 1800,
        activeCalories: 100,
        sessions: 1,
      ),
      DailyActivity(
        date: DateTime(2026, 11, 22, 20),
        steps: 6000,
        distanceKm: 3,
        activeSeconds: 2400,
        activeCalories: 150,
        sessions: 1,
      ),
    ];

    expect(challenge.progress(history, DateTime(2026, 11, 22)), 6000);
  });
}
