import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/challenge_system.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/export_service.dart';
import 'package:territory_app/pro_engine/baseline.dart';
import 'package:territory_app/pro_engine/learning.dart';

void main() {
  test('ExportBuilder.activitiesCsv neutralizes formula-injection prefixes', () {
    final a = Activity(
      id: '=CMD()',
      sport: '+Run',
      started: DateTime.utc(2026, 1, 1, 6, 0),
      ended: DateTime.utc(2026, 1, 1, 6, 30),
      distanceKm: 5.0,
      movingSeconds: 1800,
      elapsedSeconds: 1800,
      elevationGainM: 10,
      maxSpeedKmh: 12,
      newCells: 3,
      points: const [],
    );

    final csv = ExportBuilder.activitiesCsv([a]);
    expect(csv, contains("'=CMD(),'+Run"));
  });

  test('ExportBuilder.gpx skips non-finite trackpoints', () {
    final a = Activity(
      id: 'a1',
      sport: 'Run',
      started: DateTime.utc(2026, 1, 1, 6, 0),
      ended: DateTime.utc(2026, 1, 1, 6, 30),
      distanceKm: 1.0,
      movingSeconds: 300,
      elapsedSeconds: 300,
      elevationGainM: 0,
      maxSpeedKmh: 12,
      newCells: 1,
      points: [
        ActivityPoint(
          lat: double.nan,
          lng: 77.2,
          accuracy: 5.0,
          altitude: 200,
          time: DateTime.utc(2026, 1, 1, 6, 0),
        ),
        ActivityPoint(
          lat: 28.6139,
          lng: 77.2090,
          accuracy: 5.0,
          altitude: 215,
          time: DateTime.utc(2026, 1, 1, 6, 1),
        ),
      ],
    );

    final gpx = ExportBuilder.gpx([a]);
    expect(gpx, isNot(contains('NaN')));
    expect(gpx, contains('lat="28.613900"'));
  });

  test('PersonalBaseline.from filters non-finite values', () {
    final b = PersonalBaseline.from([60.0, double.nan, 62.0, double.infinity, 64.0]);
    expect(b, isNotNull);
    expect(b!.median, closeTo(62.0, 1e-6));
    expect(b.samples, 3);
  });

  test('LearningState.fromJson clamps out-of-range and NaN loadTolerance', () {
    final clamped = LearningState.fromJson({'loadTolerance': 5.0, 'tooHardCount': -3});
    expect(clamped.loadTolerance, 1.15);
    expect(clamped.tooHardCount, 0);

    final nanTol = LearningState.fromJson({'loadTolerance': double.nan});
    expect(nanTol.loadTolerance, 1.0);
  });

  test('Challenge.progress ignores invalid DailyActivity entries', () {
    const challenge = Challenge(
      id: 'c1',
      title: 'Steps',
      description: '10k steps',
      metric: ChallengeMetric.steps,
      target: 10000,
      durationDays: 7,
    );
    final day = DateTime(2026, 1, 5);
    final valid = DailyActivity(
      date: day,
      steps: 4000,
      distanceKm: 3.0,
      activeSeconds: 1800,
      activeCalories: 200,
      sessions: 1,
    );
    final corrupt = DailyActivity(
      date: day.subtract(const Duration(days: 1)),
      steps: -500,
      distanceKm: double.nan,
      activeSeconds: 0,
      activeCalories: 0,
      sessions: 1,
    );

    expect(challenge.progress([valid, corrupt], day), 4000.0);
  });
}
