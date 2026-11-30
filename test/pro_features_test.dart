import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/advanced_stats.dart';
import 'package:territory_app/billing.dart';
import 'package:territory_app/custom_goals.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/export_service.dart';

const _mPerDegLng = 111319.49;

Activity _track(List<int> stepSeconds, {String id = 't1', DateTime? start}) {
  final t0 = start ?? DateTime(2026, 11, 20, 7);
  final pts = <ActivityPoint>[];
  var t = t0;
  var lng = 77.0;
  pts.add(ActivityPoint(lat: 0.0, lng: lng, time: t, accuracy: 5, altitude: 200));
  for (final s in stepSeconds) {
    t = t.add(Duration(seconds: s));
    lng += 10 / _mPerDegLng;
    pts.add(ActivityPoint(lat: 0.0, lng: lng, time: t, accuracy: 5, altitude: 200));
  }
  final total = stepSeconds.fold<int>(0, (a, b) => a + b);
  return Activity(
    id: id,
    sport: 'Run',
    started: t0,
    ended: t,
    distanceKm: stepSeconds.length * 10 / 1000,
    elapsedSeconds: total,
    movingSeconds: total,
    elevationGainM: 12,
    maxSpeedKmh: 15,
    newCells: 0,
    points: pts,
  );
}

DailyActivity _day(DateTime d, {double km = 0, int sec = 0, int steps = 0, int sessions = 0}) =>
    DailyActivity(
      date: d,
      steps: steps,
      distanceKm: km,
      activeSeconds: sec,
      activeCalories: 0,
      sessions: sessions,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('advanced stats', () {
    test('best 1 km on a steady 3 s per 10 m run is about 300 s', () {
      final a = _track(List<int>.filled(150, 3));
      final e = AdvancedStats.bestEffort(a, 1)!;
      expect((e.seconds - 300).abs() <= 2, isTrue);
    });

    test('best effort picks the fastest stretch', () {
      final a = _track([...List<int>.filled(100, 4), ...List<int>.filled(100, 2), ...List<int>.filled(100, 4)]);
      final e = AdvancedStats.bestEffort(a, 1)!;
      expect((e.seconds - 200).abs() <= 3, isTrue);
    });

    test('too short or zero-time tracks return null', () {
      expect(AdvancedStats.bestEffort(_track(List<int>.filled(50, 3)), 1), isNull);
      expect(AdvancedStats.bestEffort(_track(List<int>.filled(100, 0)), 1), isNull);
    });

    test('weekly pace groups by week', () {
      final a = _track(List<int>.filled(100, 3), id: 'a', start: DateTime(2026, 11, 17, 7));
      final b = _track(List<int>.filled(100, 3), id: 'b', start: DateTime(2026, 11, 19, 7));
      final c = _track(List<int>.filled(100, 3), id: 'c', start: DateTime(2026, 11, 9, 7));
      final weeks = AdvancedStats.weeklyPace([a, b, c], now: DateTime(2026, 11, 24));
      expect(weeks.length, 2);
      expect(weeks.last.activities, 2);
      expect(weeks.last.distanceKm, closeTo(2, 0.001));
      expect(weeks.last.paceMinPerKm, closeTo(5, 0.01));
    });

    test('formatting', () {
      expect(StatsFormat.duration(65), '1:05');
      expect(StatsFormat.duration(3725), '1:02:05');
      expect(StatsFormat.pace(5.5), '5:30 /km');
      expect(StatsFormat.pace(0), '--:--');
    });

    test('weekly summary compares with the previous week', () {
      final now = DateTime(2026, 11, 24);
      final text = AdvancedStats.weeklySummary(history: [
        _day(DateTime(2026, 11, 23), km: 6, sec: 1800, sessions: 1),
        _day(DateTime(2026, 11, 20), km: 4, sec: 1200, steps: 5000, sessions: 1),
        _day(DateTime(2026, 11, 14), km: 5, sec: 1500, sessions: 1),
      ], now: now);
      expect(text, contains('Distance: 10.0 km'));
      expect(text, contains('Active days: 2/7'));
      expect(text, contains('+100% distance'));
    });
  });

  group('custom goals', () {
    final now = DateTime(2026, 11, 24);
    final history = [
      _day(DateTime(2026, 11, 24), km: 5, sec: 1800, steps: 4000, sessions: 1),
      _day(DateTime(2026, 11, 20), km: 3, sec: 600, steps: 3000, sessions: 1),
      _day(DateTime(2026, 11, 10), km: 40, sec: 9000, steps: 90000, sessions: 3),
    ];

    test('progress counts only the last 7 days', () {
      expect(CustomGoal.create(GoalMetric.distanceKm, 20)!.progress(history, now), 8);
      expect(CustomGoal.create(GoalMetric.activeMinutes, 100)!.progress(history, now), 40);
      expect(CustomGoal.create(GoalMetric.activeDays, 5)!.progress(history, now), 2);
      expect(CustomGoal.create(GoalMetric.steps, 10000)!.progress(history, now), 7000);
      expect(CustomGoal.create(GoalMetric.distanceKm, 8)!.completion(history, now), 1);
    });

    test('rejects invalid targets', () {
      expect(CustomGoal.create(GoalMetric.distanceKm, 0), isNull);
      expect(CustomGoal.create(GoalMetric.distanceKm, -3), isNull);
      expect(CustomGoal.create(GoalMetric.distanceKm, double.nan), isNull);
      expect(CustomGoal.create(GoalMetric.activeDays, 8), isNull);
      expect(CustomGoal.create(GoalMetric.distanceKm, 501), isNull);
    });

    test('store round trip', () async {
      expect(await CustomGoalStore.load(), isNull);
      await CustomGoalStore.save(CustomGoal.create(GoalMetric.steps, 70000)!);
      final g = await CustomGoalStore.load();
      expect(g!.metric, GoalMetric.steps);
      expect(g.target, 70000);
      await CustomGoalStore.clear();
      expect(await CustomGoalStore.load(), isNull);
    });
  });

  group('export', () {
    test('activities csv escapes and has one row per activity', () {
      final a = _track(List<int>.filled(10, 3), id: 'a,b"c');
      final csv = ExportBuilder.activitiesCsv([a]);
      final lines = csv.trim().split('\n');
      expect(lines.length, 2);
      expect(lines[1], startsWith('"a,b""c",Run,'));
    });

    test('daily csv is sorted by date', () {
      final csv = ExportBuilder.dailyCsv([
        _day(DateTime(2026, 11, 22), km: 1),
        _day(DateTime(2026, 11, 20), km: 2),
      ]);
      final lines = csv.trim().split('\n');
      expect(lines[1], startsWith('2026-11-20,'));
      expect(lines[2], startsWith('2026-11-22,'));
    });

    test('gpx has all points and escapes names', () {
      final a = _track(List<int>.filled(9, 3), id: 'x<&>');
      final gpx = ExportBuilder.gpx([a]);
      expect('<trkpt '.allMatches(gpx).length, 10);
      expect(gpx, contains('x&lt;&amp;&gt;'));
      expect(gpx, contains('</gpx>'));
    });
  });

  test('purchase rules give a 3 day grace', () {
    final now = DateTime(2026, 11, 24, 10);
    expect(PurchaseRules.validUntil(now), DateTime(2026, 11, 27, 10));
  });
}
