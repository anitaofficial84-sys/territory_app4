import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/sync_status.dart';
import 'package:territory_app/workout_merge.dart';
import 'package:territory_app/workout_store.dart';

Workout _w(String id, DateTime saved, {double kg = 100}) => Workout(
      id: id,
      started: DateTime.utc(2026, 1, 1),
      ended: saved,
      exercises: [
        ExerciseEntry(name: 'Squat', sets: [StrengthSet(weightKg: kg, reps: 5)]),
      ],
    );

void main() {
  final t0 = DateTime.utc(2026, 1, 1, 9);
  final t1 = t0.add(const Duration(hours: 1));

  group('mergeWorkouts', () {
    test('reinstall: cloud-only workouts come back to the phone', () {
      final r = mergeWorkouts(local: [], cloud: [_w('a', t0)], deletedIds: {});
      expect(r.toSaveLocal.map((w) => w.id), ['a']);
      expect(r.toUpload, isEmpty);
      expect(r.merged.length, 1);
    });

    test('phone-only workouts are uploaded', () {
      final r = mergeWorkouts(local: [_w('a', t0)], cloud: [], deletedIds: {});
      expect(r.toUpload.map((w) => w.id), ['a']);
      expect(r.toSaveLocal, isEmpty);
    });

    test('identical copies need nothing', () {
      final r = mergeWorkouts(local: [_w('a', t0)], cloud: [_w('a', t0)], deletedIds: {});
      expect(r.toUpload, isEmpty);
      expect(r.toSaveLocal, isEmpty);
      expect(r.inSync, {'a'});
    });

    test('the newer copy wins in both directions', () {
      final phoneNewer = mergeWorkouts(
        local: [_w('a', t1, kg: 110)],
        cloud: [_w('a', t0, kg: 100)],
        deletedIds: {},
      );
      expect(phoneNewer.toUpload.single.exercises.single.sets.single.weightKg, 110);

      final cloudNewer = mergeWorkouts(
        local: [_w('a', t0, kg: 100)],
        cloud: [_w('a', t1, kg: 110)],
        deletedIds: {},
      );
      expect(cloudNewer.toSaveLocal.single.exercises.single.sets.single.weightKg, 110);
      expect(cloudNewer.toUpload, isEmpty);
    });

    test('a workout deleted elsewhere is removed here, not uploaded', () {
      final r = mergeWorkouts(local: [_w('a', t0)], cloud: [], deletedIds: {'a'});
      expect(r.removeLocalIds, {'a'});
      expect(r.toUpload, isEmpty);
      expect(r.merged, isEmpty);
    });

    test('a deleted workout is never brought back from the cloud', () {
      final r = mergeWorkouts(local: [], cloud: [_w('a', t0)], deletedIds: {'a'});
      expect(r.toSaveLocal, isEmpty);
      expect(r.merged, isEmpty);
    });

    test('result is sorted oldest first', () {
      final early = Workout(id: 'e', started: DateTime.utc(2025, 12, 1), ended: t0, exercises: const []);
      final r = mergeWorkouts(local: [_w('a', t0)], cloud: [early], deletedIds: {});
      expect(r.merged.map((w) => w.id), ['e', 'a']);
    });
  });

  group('updatedAt', () {
    test('uses the save time, else the start time', () {
      expect(_w('a', t1).updatedAt, t1);
      final open = Workout(id: 'b', started: t0, exercises: const []);
      expect(open.updatedAt, t0);
    });
  });

  group('pending deletes', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      WorkoutStore.ownerProvider = () => 'u1';
    });
    tearDown(WorkoutStore.resetForTest);

    test('are remembered per account until cleared', () async {
      await WorkoutStore.addPendingDelete('a');
      await WorkoutStore.addPendingDelete('b');
      expect(await WorkoutStore.pendingDeletes(), {'a', 'b'});
      WorkoutStore.ownerProvider = () => 'u2';
      expect(await WorkoutStore.pendingDeletes(), isEmpty);
      WorkoutStore.ownerProvider = () => 'u1';
      await WorkoutStore.clearPendingDelete('a');
      expect(await WorkoutStore.pendingDeletes(), {'b'});
    });
  });

  group('SyncTracker prefix', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      SyncTracker.resetForTest();
    });

    test('only counts ids with that prefix', () async {
      await SyncTracker.markFailed('workout:1', 'offline');
      await SyncTracker.markSynced('act-1');
      expect(SyncTracker.hasUnsyncedWithPrefix('workout:'), isTrue);
      expect(SyncTracker.hasUnsyncedWithPrefix('act'), isFalse);
      await SyncTracker.markSynced('workout:1');
      expect(SyncTracker.hasUnsyncedWithPrefix('workout:'), isFalse);
    });
  });
}
