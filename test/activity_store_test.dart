import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/activity_store.dart';

Activity _a(String id, DateTime started) => Activity(
      id: id,
      sport: 'Run',
      started: started,
      ended: started.add(const Duration(minutes: 30)),
      distanceKm: 5,
      elapsedSeconds: 1800,
      movingSeconds: 1700,
      elevationGainM: 10,
      maxSpeedKmh: 15,
      newCells: 0,
      points: [
        ActivityPoint(lat: 1, lng: 2, time: started, accuracy: 5, altitude: 0),
      ],
    );

void main() {
  late Directory dir;
  final t0 = DateTime.utc(2026, 1, 1, 8);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('activity_store_');
    ActivityStore.useDirectoryForTest(dir);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    ActivityStore.resetForTest();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('add then loadAll returns activities oldest first', () async {
    await ActivityStore.add(_a('b', t0.add(const Duration(days: 1))));
    await ActivityStore.add(_a('a', t0));
    final list = await ActivityStore.loadAll();
    expect(list.map((x) => x.id), ['a', 'b']);
    expect(list.first.points.length, 1);
  });

  test('adding the same id twice keeps one copy', () async {
    await ActivityStore.add(_a('a', t0));
    await ActivityStore.add(_a('a', t0));
    expect((await ActivityStore.loadAll()).length, 1);
    expect(await ActivityStore.contains('a'), isTrue);
    expect(await ActivityStore.contains('zzz'), isFalse);
  });

  test('ids with odd characters are stored safely', () async {
    await ActivityStore.add(_a('run/2026:01 01*x', t0));
    final list = await ActivityStore.loadAll();
    expect(list.single.id, 'run/2026:01 01*x');
  });

  test('old shared_preferences history is moved and backed up', () async {
    SharedPreferences.setMockInitialValues({
      'territory_activities_v2': encodeActivities([
        _a('old1', t0),
        _a('old2', t0.add(const Duration(days: 1))),
      ]),
    });
    ActivityStore.useDirectoryForTest(dir);
    final list = await ActivityStore.loadAll();
    expect(list.map((x) => x.id), ['old1', 'old2']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('territory_activities_v2'), isNull);
    expect(File('\${dir.path}/_legacy_backup.txt').existsSync(), isTrue);
    await ActivityStore.add(_a('new', t0.add(const Duration(days: 2))));
    expect((await ActivityStore.loadAll()).length, 3);
  });

  test('a damaged file is skipped and the rest still load', () async {
    await ActivityStore.add(_a('a', t0));
    File('\${dir.path}/broken.json').writeAsStringSync('{not json');
    final list = await ActivityStore.loadAll();
    expect(list.map((x) => x.id), ['a']);
  });

  test('saveAll keeps existing activities', () async {
    await ActivityStore.add(_a('a', t0));
    await ActivityStore.saveAll([_a('b', t0.add(const Duration(days: 1)))]);
    expect((await ActivityStore.loadAll()).map((x) => x.id), ['a', 'b']);
  });

  test('replaceAll removes activities that are not in the new list', () async {
    SharedPreferences.setMockInitialValues({
      'territory_activities_v2': encodeActivities([_a('mine', t0)]),
    });
    ActivityStore.useDirectoryForTest(dir);
    await ActivityStore.loadAll();
    await ActivityStore.replaceAll([_a('cloud', t0.add(const Duration(days: 1)))]);
    expect((await ActivityStore.loadAll()).map((x) => x.id), ['cloud']);
    expect(File('\${dir.path}/_legacy_backup.txt').existsSync(), isFalse);
  });

  test('each account reads and replaces only its own activity folder', () async {
    await ActivityStore.add(_a('same-id', t0), ownerId: 'account-a');
    await ActivityStore.add(_a('same-id', t0.add(const Duration(days: 1))), ownerId: 'account-b');

    expect((await ActivityStore.loadAll(ownerId: 'account-a')).single.started, t0);
    expect((await ActivityStore.loadAll(ownerId: 'account-b')).single.started,
        t0.add(const Duration(days: 1)));

    await ActivityStore.replaceAll([_a('b-cloud', t0)], ownerId: 'account-b');
    expect((await ActivityStore.loadAll(ownerId: 'account-a')).single.id, 'same-id');
    expect((await ActivityStore.loadAll(ownerId: 'account-b')).single.id, 'b-cloud');
  });

  test('clearing one account preserves another account activity history', () async {
    await ActivityStore.add(_a('a', t0), ownerId: 'account-a');
    await ActivityStore.add(_a('b', t0), ownerId: 'account-b');

    await ActivityStore.clear(ownerId: 'account-a');

    expect(await ActivityStore.loadAll(ownerId: 'account-a'), isEmpty);
    expect((await ActivityStore.loadAll(ownerId: 'account-b')).single.id, 'b');
  });

  test('clear removes everything in the legacy test directory', () async {
    SharedPreferences.setMockInitialValues({
      'territory_activities_v2': encodeActivities([_a('a', t0)]),
    });
    ActivityStore.useDirectoryForTest(dir);
    await ActivityStore.loadAll();
    await ActivityStore.add(_a('b', t0.add(const Duration(days: 1))));
    await ActivityStore.clear();
    expect(dir.existsSync(), isFalse);
    expect(await ActivityStore.loadAll(), isEmpty);
  });
}
