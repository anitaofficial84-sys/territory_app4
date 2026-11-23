import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/security/data_integrity.dart';

void main() {
  test('rejects negative and absurd daily activity values', () {
    final invalid = DailyActivity(
      date: DateTime.now(),
      steps: -1,
      distanceKm: 1,
      activeSeconds: 60,
      activeCalories: 10,
      sessions: 1,
    );

    expect(DataIntegrity.isValidDailyActivity(invalid), isFalse);
  });

  test('rejects future daily activity', () {
    final invalid = DailyActivity(
      date: DateTime.now().add(const Duration(days: 2)),
      steps: 100,
      distanceKm: 1,
      activeSeconds: 60,
      activeCalories: 10,
      sessions: 1,
    );

    expect(DataIntegrity.isValidDailyActivity(invalid), isFalse);
  });

  test('accepts a normal daily activity payload', () {
    final valid = DailyActivity(
      date: DateTime.now(),
      steps: 8000,
      distanceKm: 5.2,
      activeSeconds: 3600,
      activeCalories: 450,
      sessions: 1,
    );

    expect(DataIntegrity.isValidDailyActivity(valid), isTrue);
  });

  test('rejects impossible activity coordinates', () {
    final activity = Activity(
      id: 'test',
      sport: 'Run',
      started: DateTime.now().subtract(const Duration(minutes: 10)),
      ended: DateTime.now(),
      distanceKm: 1,
      elapsedSeconds: 600,
      movingSeconds: 500,
      elevationGainM: 20,
      maxSpeedKmh: 12,
      newCells: 0,
      points: [
        ActivityPoint(
          lat: 120,
          lng: 77,
          time: DateTime.now().subtract(const Duration(minutes: 5)),
          accuracy: 5,
          altitude: 0,
        ),
      ],
    );

    expect(DataIntegrity.isValidActivity(activity), isFalse);
  });
}
