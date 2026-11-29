import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/activity_bridge.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/daily_activity_store.dart';
import 'package:territory_app/pro.dart';

Activity _a(String id, DateTime start, double km, int moving) => Activity(
      id: id,
      sport: 'run',
      started: start,
      ended: start.add(Duration(seconds: moving)),
      distanceKm: km,
      elapsedSeconds: moving,
      movingSeconds: moving,
      elevationGainM: 0,
      maxSpeedKmh: 10,
      newCells: 0,
      points: const [],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('bridge aggregates recordings per day', () async {
    final store = DailyActivityStore();
    await DailyActivityBridge.recordSaved([
      _a('1', DateTime(2026, 11, 20, 7), 5, 1800),
      _a('2', DateTime(2026, 11, 20, 18), 3, 1200),
      _a('3', DateTime(2026, 11, 21, 7), 2, 900),
    ], store: store);
    final all = await store.load();
    expect(all.length, 2);
    expect(all.first.sessions, 2);
    expect(all.first.distanceKm, 8);
    expect(all.first.activeMinutes, 50);
  });

  test('bridge keeps existing steps for a day and is idempotent', () async {
    final store = DailyActivityStore();
    await store.upsert(DailyActivity(
      date: DateTime(2026, 11, 20),
      steps: 4000,
      distanceKm: 0,
      activeSeconds: 0,
      activeCalories: 120,
      sessions: 0,
    ));
    final list = [_a('1', DateTime(2026, 11, 20, 7), 5, 1800)];
    await DailyActivityBridge.recordSaved(list, store: store);
    await DailyActivityBridge.recordSaved(list, store: store);
    final day = await store.forDate(DateTime(2026, 11, 20));
    expect(day!.steps, 4000);
    expect(day.activeCalories, 120);
    expect(day.sessions, 1);
    expect(day.distanceKm, 5);
  });

  test('pro plan price and entitlement expiry', () async {
    expect(ProPlan.priceInr, 599);
    expect(await ProEntitlement.isActive(), false);
    await ProEntitlement.grant(DateTime(2026, 12, 1));
    expect(await ProEntitlement.isActive(now: DateTime(2026, 11, 23)), true);
    expect(await ProEntitlement.isActive(now: DateTime(2026, 12, 2)), false);
    await ProEntitlement.revoke();
    expect(await ProEntitlement.isActive(now: DateTime(2026, 11, 23)), false);
  });
}
