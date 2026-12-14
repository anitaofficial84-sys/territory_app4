import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/session_state.dart';
import 'package:territory_app/workout_player/session_workout_mapper.dart';

SessionExercise _exercise(String id, String name) => SessionExercise(
      exerciseId: id,
      displayName: name,
      targetReps: 8,
      plannedSets: 3,
      restBetweenSets: const Duration(seconds: 60),
      restBetweenExercises: const Duration(seconds: 90),
    );

void main() {
  final started = DateTime.utc(2026, 12, 14, 9);
  final finished = started.add(const Duration(minutes: 18));

  test('maps completed and partial sets to the existing Strength model', () {
    final session = WorkoutSession(
      sessionId: 'session-stable-1',
      startedAt: started,
      finishedAt: finished,
      status: PlayerState.summary,
      exercises: [
        _exercise('bench', 'Bench Press'),
        _exercise('squat', 'Squat'),
      ],
      completedByExerciseId: {
        'bench': [
          const CompletedSet(
            setNumber: 1,
            weightKg: 60,
            reps: 8,
            rpe: 7.5,
            warmup: true,
          ),
          const CompletedSet(
            setNumber: 2,
            weightKg: 80,
            reps: 6,
          ),
        ],
      },
    );

    final workout = WorkoutSessionMapper.toWorkout(session)!;
    expect(workout.id, 'session-stable-1');
    expect(workout.started, started);
    expect(workout.ended, finished);
    expect(workout.exercises, hasLength(1));
    expect(workout.exercises.single.name, 'Bench Press');
    expect(workout.exercises.single.sets, hasLength(2));
    expect(workout.exercises.single.sets.first.weightKg, 60);
    expect(workout.exercises.single.sets.first.rpe, 7.5);
    expect(workout.exercises.single.sets.first.warmup, isTrue);
    expect(workout.exercises.single.sets.last.reps, 6);
  });

  test('omits skipped and unattempted exercises without completed sets', () {
    final session = WorkoutSession(
      sessionId: 'session-skip-1',
      startedAt: started,
      finishedAt: finished,
      status: PlayerState.summary,
      exercises: [
        _exercise('done', 'Bench Press'),
        _exercise('skipped', 'Squat'),
        _exercise('untouched', 'Row'),
      ],
      skippedExerciseIds: {'skipped'},
      completedByExerciseId: {
        'done': [
          const CompletedSet(setNumber: 1, weightKg: 40, reps: 8),
        ],
      },
    );

    final workout = WorkoutSessionMapper.toWorkout(session)!;
    expect(workout.exercises.map((e) => e.name), ['Bench Press']);
  });

  test('returns null when there are no valid completed sets', () {
    final session = WorkoutSession(
      sessionId: 'session-empty-1',
      startedAt: started,
      finishedAt: finished,
      status: PlayerState.summary,
      exercises: [
        _exercise('skipped', 'Squat'),
        _exercise('untouched', 'Row'),
      ],
      skippedExerciseIds: {'skipped'},
    );

    expect(WorkoutSessionMapper.toWorkout(session), isNull);
  });
}
