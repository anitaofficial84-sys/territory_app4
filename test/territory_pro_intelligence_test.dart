import 'package:flutter_test/flutter_test.dart';
import '../lib/activity_model.dart';
import '../lib/daily_activity.dart';
import 'package:latlong2/latlong.dart';
import '../lib/territory_pro_intelligence.dart';

void main() {
  final base = DateTime(2026, 11, 27);
  Activity activity({
    required String id,
    required DateTime day,
    required double km,
    required int seconds,
    List<ActivityPoint> points = const [],
  }) =>
      Activity(
        id: id,
        sport: 'Run',
        started: day,
        ended: day.add(Duration(seconds: seconds)),
        distanceKm: km,
        elapsedSeconds: seconds,
        movingSeconds: seconds,
        elevationGainM: 0,
        maxSpeedKmh: 12,
        netCells: 0,
        points: points,
      );

  DailyActivity daily(DateTime day, {double km = 0, int minutes = 0}) =>
      DailyActivity(
        date: day,
        steps: km > 0 ? 5000 : 0,
        distanceKm: km,
        activeSeconds: minutes * 60,
        activeCalories: 0,
        sessions: km > 0 ? 1 : 0,
      );

  test('performance score is bounded', () {
    const e = TerritoryProIntelligence();
    final h = [
      for (var i = 0; i < 30; i++)
        daily(base.subtract(Duration(days: i)), km: 2, minutes: 20)
    ];
    final r = e.performanceScore(history: h, now: base);
    expect(r.score, inInclusiveRange(0, 100));
    expect(r.consistency, greaterThan(0));
  });

  test('training load detects a large increase', () {
    const e = TerritoryProIntelligence();
    final a = [
      activity(id: 'new', day: base, km: 12, seconds: 3600),
      for (var i = 7; i < 35; i += 7)
        activity(
          id: 'old$i',
          day: base.subtract(Duration(days: i)),
          km: 2,
          seconds: 1200,
        ),
    ];
    final r = e.trainingLoad(activities: a, now: base);
    expect(r.ratio, greaterThanOrEqualTo(1.5));
    expect(r.warning, isTrue);
  });

  test('PR intelligence detects a recent best', () {
    const e = TerritoryProIntelligence();
    final a = [
      activity(
        id: 'old',
        day: base.subtract(const Duration(days: 30)),
        km: 5,
        seconds: 1800,
      ),
      activity(
        id: 'new',
        day: base.subtract(const Duration(days: 2)),
        km: 5,
        seconds: 1500,
        points: [
          ActivityPoint(
            lat: 0,
            lng: 0,
            time: base.subtract(const Duration(days: 2)),
            accuracy: 5,
            altitude: 0,
          ),
          ActivityPoint(
            lat: 0,
            lng: 0.0451,
            time: base
                .subtract(const Duration(days: 2))
                .add(const Duration(seconds: 1500)),
            accuracy: 5,
            altitude: 0,
          ),
        ],
      ),
    ];
    final r = e.personalRecords(activities: a, now: base);
    expect(
      r.any((p) => p.distanceKm == 5 && p.isRecent),
      isTrue,
    );
  });

  test('weekly review is actionable', () {
    const e = TerritoryProIntelligence();
    final r = e.weeklyReview(
      history: [daily(base, km: 3, minutes: 30)],
      activities: [
        activity(id: 'a', day: base, km: 3, seconds: 1800),
      ],
      now: base,
    );
    expect(r.headline, isNotEmpty);
    expect(r.nextFocus, isNotEmpty);
    expect(r.toText(), contains('Weekly Review'));
  });
}
