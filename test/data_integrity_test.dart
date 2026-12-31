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


  test('rejects activity end timestamps too far in the future', () {
    final now = DateTime(2026, 12, 1, 12);
    final activity = Activity(
      id: 'future-end',
      sport: 'Run',
      started: DateTime(2026, 12, 1, 11),
      ended: now.add(const Duration(minutes: 6)),
      distanceKm: 1,
      elapsedSeconds: 600,
      movingSeconds: 500,
      elevationGainM: 10,
      maxSpeedKmh: 12,
      newCells: 0,
      points: const [],
    );
    expect(DataIntegrity.isValidActivity(activity, now: now), isFalse);
  });

  test('rejects GPS points outside their activity time window', () {
    final now = DateTime(2026, 12, 1, 12);
    Activity makeActivity(DateTime pointTime) => Activity(
      id: 'time-window',
      sport: 'Run',
      started: DateTime(2026, 12, 1, 11),
      ended: DateTime(2026, 12, 1, 11, 30),
      distanceKm: 1,
      elapsedSeconds: 1800,
      movingSeconds: 1600,
      elevationGainM: 10,
      maxSpeedKmh: 12,
      newCells: 0,
      points: [
        ActivityPoint(
          lat: 28.6,
          lng: 77.2,
          time: pointTime,
          accuracy: 5,
          altitude: 0,
        ),
      ],
    );

    expect(
      DataIntegrity.isValidActivity(
        makeActivity(DateTime(2026, 12, 1, 10, 54)),
        now: now,
      ),
      isFalse,
    );
    expect(
      DataIntegrity.isValidActivity(
        makeActivity(DateTime(2026, 12, 1, 11, 36)),
        now: now,
      ),
      isFalse,
    );
  });
}
