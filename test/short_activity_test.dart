import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/activity_bridge.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/daily_activity_store.dart';

Activity _run(String id, DateTime start, double km) => Activity(
      id: id,
      sport: 'Run',
      started: start,
      ended: start.add(const Duration(minutes: 20)),
      distanceKm: km,
      elapsedSeconds: 1200,
      movingSeconds: 1100,
      elevationGainM: 0,
      maxSpeedKmh: 10,
      newCells: 0,
      points: const [],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('recordings under 50 m are not meaningful', () {
    final d = DateTime(2026, 12, 10, 8);
    expect(_run('a', d, 0).isMeaningful, isFalse);
    expect(_run('b', d, 0.049).isMeaningful, isFalse);
    expect(_run('c', d, kMinActivityKm).isMeaningful, isTrue);
    expect(_run('d', d, 5.1).isMeaningful, isTrue);
  });

  test('a day with only a short recording has no activity', () {
    final day = DateTime(2026, 12, 10);
    final daily = DailyActivity.fromActivities(day, [_run('a', DateTime(2026, 12, 10, 8), 0)]);
    expect(daily.sessions, 0);
    expect(daily.distanceKm, 0);
    expect(daily.hasActivity, isFalse);
  });

  test('short recordings are ignored next to a real run', () {
    final day = DateTime(2026, 12, 10);
    final daily = DailyActivity.fromActivities(day, [
      _run('a', DateTime(2026, 12, 10, 8), 0.01),
      _run('b', DateTime(2026, 12, 10, 18), 4.0),
    ]);
    expect(daily.sessions, 1);
    expect(daily.distanceKm, closeTo(4.0, 0.001));
  });

  test('rebuilding aggregates clears a stale day made only of a short recording', () async {
    final store = DailyActivityStore();
    await store.upsert(DailyActivity(
      date: DateTime(2026, 12, 10),
      steps: 0,
      distanceKm: 0,
      activeSeconds: 0,
      activeCalories: 0,
      sessions: 1, // written by an older build that counted the 0 km run
    ));
    await DailyActivityBridge.recordSaved([_run('a', DateTime(2026, 12, 10, 8), 0)], store: store);
    final day = await store.forDate(DateTime(2026, 12, 10));
    expect(day!.sessions, 0);
    expect(day.hasActivity, isFalse);
  });
}
