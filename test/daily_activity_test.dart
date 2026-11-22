import 'package:flutter_test/flutter_test.dart';

import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/activity_model.dart';

void main() {
  test('aggregates activities for the requested day', () {
    final day = DateTime(2026, 11, 22);

    final activities = [
      Activity(
        id: 'a1',
        sport: 'Run',
        started: DateTime(2026, 11, 22, 8),
        ended: DateTime(2026, 11, 22, 8, 30),
        distanceKm: 4.2,
        elapsedSeconds: 1800,
        movingSeconds: 1650,
        elevationGainM: 20,
        maxSpeedKmh: 14,
        newCells: 3,
        points: const [],
      ),
      Activity(
        id: 'a2',
        sport: 'Walk',
        started: DateTime(2026, 11, 22, 18),
        ended: DateTime(2026, 11, 22, 18, 20),
        distanceKm: 1.8,
        elapsedSeconds: 1200,
        movingSeconds: 1100,
        elevationGainM: 5,
        maxSpeedKmh: 7,
        newCells: 1,
        points: const [],
      ),
      Activity(
        id: 'other',
        sport: 'Run',
        started: DateTime(2026, 11, 21, 8),
        ended: DateTime(2026, 11, 21, 8, 20),
        distanceKm: 3,
        elapsedSeconds: 1200,
        movingSeconds: 1000,
        elevationGainM: 0,
        maxSpeedKmh: 12,
        newCells: 0,
        points: const [],
      ),
    ];

    final daily = DailyActivity.fromActivities(
      day,
      activities,
      steps: 6420,
      activeCalories: 320,
    );

    expect(daily.steps, 6420);
    expect(daily.distanceKm, closeTo(6.0, 0.001));
    expect(daily.activeSeconds, 2750);
    expect(daily.activeMinutes, 45);
    expect(daily.activeCalories, 320);
    expect(daily.sessions, 2);
  });

  test('round-trips daily activity json', () {
    final original = DailyActivity(
      date: DateTime(2026, 11, 22),
      steps: 5000,
      distanceKm: 3.5,
      activeSeconds: 2100,
      activeCalories: 250,
      sessions: 1,
    );

    final restored = DailyActivity.fromJson(original.toJson());

    expect(restored.date, original.date);
    expect(restored.steps, original.steps);
    expect(restored.distanceKm, original.distanceKm);
    expect(restored.activeSeconds, original.activeSeconds);
    expect(restored.activeCalories, original.activeCalories);
    expect(restored.sessions, original.sessions);
  });
}
