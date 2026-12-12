import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/workout_store.dart';

Workout _w(String id, DateTime t, {double kg = 100}) => Workout(
      id: id,
      started: t,
      exercises: [
        ExerciseEntry(name: 'Squat', sets: [StrengthSet(weightKg: kg, reps: 5)]),
      ],
    );

void main() {
  late Directory dir;
  final t0 = DateTime.utc(2026, 1, 1);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('workout_store_');
    WorkoutStore.useDirectoryForTest(dir);
    WorkoutStore.ownerProvider = () => 'u1';
  });

  tearDown(() {
    WorkoutStore.resetForTest();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('save then loadAll, oldest first', () async {
    await WorkoutStore.save(_w('b', t0.add(const Duration(days: 1))));
    await WorkoutStore.save(_w('a', t0));
    final list = await WorkoutStore.loadAll();
    expect(list.map((w) => w.id), ['a', 'b']);
  });

  test('saving the same id replaces the workout', () async {
    await WorkoutStore.save(_w('a', t0, kg: 100));
    await WorkoutStore.save(_w('a', t0, kg: 110));
    final list = await WorkoutStore.loadAll();
    expect(list.length, 1);
    expect(list.single.exercises.single.sets.single.weightKg, 110);
  });

  test('delete removes one workout', () async {
    await WorkoutStore.save(_w('a', t0));
    await WorkoutStore.save(_w('b', t0.add(const Duration(days: 1))));
    await WorkoutStore.delete('a');
    expect((await WorkoutStore.loadAll()).map((w) => w.id), ['b']);
  });

  test('a damaged file loses only that workout', () async {
    await WorkoutStore.save(_w('a', t0));
    final owner = Directory('${dir.path}/u1');
    File('${owner.path}/broken.json').writeAsStringSync('{nope');
    expect((await WorkoutStore.loadAll()).map((w) => w.id), ['a']);
  });

  test('each account only sees its own workouts', () async {
    await WorkoutStore.save(_w('mine', t0));
    WorkoutStore.ownerProvider = () => 'u2';
    expect(await WorkoutStore.loadAll(), isEmpty);
    await WorkoutStore.save(_w('theirs', t0));
    WorkoutStore.ownerProvider = () => 'u1';
    expect((await WorkoutStore.loadAll()).map((w) => w.id), ['mine']);
  });

  test('ids with odd characters are stored safely', () async {
    await WorkoutStore.save(_w('w/2026:01 01*x', t0));
    expect((await WorkoutStore.loadAll()).single.id, 'w/2026:01 01*x');
  });

  test('clear removes every account', () async {
    await WorkoutStore.save(_w('a', t0));
    WorkoutStore.ownerProvider = () => 'u2';
    await WorkoutStore.save(_w('b', t0));
    await WorkoutStore.clear();
    expect(dir.existsSync(), isFalse);
    expect(await WorkoutStore.loadAll(), isEmpty);
  });
}
