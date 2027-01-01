import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/workout_player/session_state.dart';
import 'package:territory_app/workout_player/workout_persistence.dart';
import 'package:territory_app/workout_store.dart';

void main() {
  final started = DateTime.utc(2027, 1, 1, 10);
  final finished = DateTime.utc(2027, 1, 1, 10, 35);

  WorkoutSession makeSession({
    Map<String, List<CompletedSet>> completed = const {},
    Set<String> skipped = const {},
  }) => WorkoutSession(
    sessionId: 'session_fixed_1',
    startedAt: started,
    finishedAt: finished,
    status: PlayerState.summary,
    exercises: const [
      SessionExercise(
        exerciseId: 'squat', displayName: 'Squat', targetReps: 8,
        plannedSets: 3, restBetweenSets: Duration(seconds: 60),
        restBetweenExercises: Duration(seconds: 90),
      ),
      SessionExercise(
        exerciseId: 'press', displayName: 'Bench Press', targetReps: 8,
        plannedSets: 2, restBetweenSets: Duration(seconds: 60),
        restBetweenExercises: Duration(seconds: 90),
      ),
      SessionExercise(
        exerciseId: 'row', displayName: 'Row', targetReps: 10,
        plannedSets: 2, restBetweenSets: Duration(seconds: 60),
        restBetweenExercises: Duration(seconds: 90),
      ),
    ],
    completedByExerciseId: completed,
    skippedExerciseIds: skipped,
  );

  test('maps partial completed sets and preserves the session ID', () {
    final workout = buildWorkoutFromSession(makeSession(completed: {
      'squat': const [
        CompletedSet(setNumber: 1, weightKg: 42.5, reps: 8, rpe: 7.5, warmup: true),
        CompletedSet(setNumber: 2, weightKg: 50, reps: 6),
      ],
    }));
    expect(workout, isNotNull);
    expect(workout!.id, 'session_fixed_1');
    expect(workout.started, started);
    expect(workout.ended, finished);
    expect(workout.exercises, hasLength(1));
    expect(workout.exercises.single.name, 'Squat');
    expect(workout.exercises.single.sets, hasLength(2));
    expect(workout.exercises.single.sets.first.weightKg, 42.5);
    expect(workout.exercises.single.sets.first.reps, 8);
    expect(workout.exercises.single.sets.first.rpe, 7.5);
    expect(workout.exercises.single.sets.first.warmup, isTrue);
    expect(workout.exercises.single.sets.last.weightKg, 50);
  });

  test('omits skipped and unattempted exercises', () {
    final workout = buildWorkoutFromSession(makeSession(
      completed: {
        'squat': const [CompletedSet(setNumber: 1, weightKg: 20, reps: 8)],
        'press': const [CompletedSet(setNumber: 1, weightKg: 30, reps: 6)],
      },
      skipped: const {'press'},
    ));
    expect(workout, isNotNull);
    expect(workout!.exercises.map((e) => e.name), ['Squat']);
  });

  test('returns null when there are no valid completed sets', () {
    expect(buildWorkoutFromSession(makeSession()), isNull);
  });

  test('cloud sync failure leaves the local workout in history', () async {
    final directory = await Directory.systemTemp.createTemp('territory_cloud_failure_');
    WorkoutStore.useDirectoryForTest(directory);
    WorkoutStore.ownerProvider = () => 'u1';
    try {
      final workout = buildWorkoutFromSession(makeSession(completed: {
        'squat': const [CompletedSet(setNumber: 1, weightKg: 20, reps: 8)],
      }))!;
      await WorkoutStore.save(workout, ownerId: WorkoutStore.currentOwnerId());
      var called = false;
      await syncPlayerWorkoutBestEffort(workout, (_) async {
        called = true;
        throw StateError('offline');
      });
      expect(called, isTrue);
      final local = await WorkoutStore.loadAll(ownerId: 'u1');
      expect(local, hasLength(1));
      expect(local.single.id, 'session_fixed_1');
      expect(local.single.exercises.single.sets.single.reps, 8);
    } finally {
      WorkoutStore.resetForTest();
      if (await directory.exists()) await directory.delete(recursive: true);
    }
  });
}
