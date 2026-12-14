import '../strength_models.dart';
import 'session_state.dart';

/// Converts completed player work into the existing Strength history model.
///
/// Skipped and unattempted exercises with no completed sets are omitted.
/// The session ID is reused as Workout.id so retrying a save is idempotent.
class WorkoutSessionMapper {
  const WorkoutSessionMapper._();

  static Workout? toWorkout(WorkoutSession session) {
    final entries = <ExerciseEntry>[];

    for (final exercise in session.exercises) {
      final completed =
          session.completedByExerciseId[exercise.exerciseId] ??
              const <CompletedSet>[];
      if (completed.isEmpty) continue;

      entries.add(ExerciseEntry(
        name: exercise.displayName,
        sets: completed
            .map((set) => StrengthSet(
                  weightKg: set.weightKg,
                  reps: set.reps,
                  rpe: set.rpe,
                  warmup: set.warmup,
                ))
            .toList(),
      ));
    }

    if (entries.isEmpty) return null;

    return Workout(
      id: session.sessionId,
      started: session.startedAt,
      ended: session.finishedAt ?? session.startedAt,
      exercises: entries,
    );
  }
}
