import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/daily_activity_store.dart';
import 'package:territory_app/health_sync.dart';

class _Fake implements HealthDataSource {
  _Fake(this.days);
  final List<HealthDaySummary> days;
  @override
  Future<HealthStatus> status() async => HealthStatus.ready;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> openInstall() async {}
  @override
  Future<List<HealthDaySummary>> fetchDays(DateTime s, DateTime e) async => days;
}

void main() {
  final now = DateTime(2026, 11, 24, 12);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('creates a day from health data', () async {
    final store = DailyActivityStore();
    final sync = HealthSync(
      source: _Fake([HealthDaySummary(date: DateTime(2026, 11, 23), steps: 8000, activeCalories: 300)]),
      store: store,
    );
    expect(await sync.sync(now: now), 1);
    final d = await store.forDate(DateTime(2026, 11, 23));
    expect(d!.steps, 8000);
    expect(d.activeCalories, 300);
    expect(d.distanceKm, 0);
  });

  test('keeps recorded distance and sessions, replaces steps, is idempotent', () async {
    final store = DailyActivityStore();
    await store.upsert(DailyActivity(
      date: DateTime(2026, 11, 23),
      steps: 100,
      distanceKm: 5,
      activeSeconds: 1800,
      activeCalories: 0,
      sessions: 1,
    ));
    final sync = HealthSync(
      source: _Fake([HealthDaySummary(date: DateTime(2026, 11, 23), steps: 9000, activeCalories: 250)]),
      store: store,
    );
    expect(await sync.sync(now: now), 1);
    expect(await sync.sync(now: now), 0);
    final d = await store.forDate(DateTime(2026, 11, 23));
    expect(d!.steps, 9000);
    expect(d.distanceKm, 5);
    expect(d.sessions, 1);
    expect(d.activeMinutes, 30);
  });

  test('ignores implausible and empty days', () async {
    final store = DailyActivityStore();
    final sync = HealthSync(
      source: _Fake([
        HealthDaySummary(date: DateTime(2026, 11, 22), steps: 999999, activeCalories: 10),
        HealthDaySummary(date: DateTime(2026, 11, 21), steps: 0, activeCalories: 0),
        HealthDaySummary(date: DateTime(2026, 11, 20), steps: 100, activeCalories: double.nan),
      ]),
      store: store,
    );
    expect(await sync.sync(now: now), 0);
    expect(await store.load(), isEmpty);
  });


  test('replaces stale positive health values with a confirmed zero', () async {
    final store = DailyActivityStore();
    await store.upsert(DailyActivity(
      date: DateTime(2026, 11, 23),
      steps: 9100,
      distanceKm: 3.5,
      activeSeconds: 1200,
      activeCalories: 420,
      sessions: 1,
    ));
    final sync = HealthSync(
      source: _Fake([
        HealthDaySummary(
          date: DateTime(2026, 11, 23),
          steps: 0,
          activeCalories: 0,
        ),
      ]),
      store: store,
    );

    expect(await sync.sync(now: now), 1);
    final day = await store.forDate(DateTime(2026, 11, 23));
    expect(day!.steps, 0);
    expect(day.activeCalories, 0);
    expect(day.distanceKm, 3.5);
    expect(day.activeSeconds, 1200);
    expect(day.sessions, 1);
  });
}
