import '../strength_models.dart';
import 'session_state.dart';

/// Maps a completed Player session into the app's existing workout history.
/// Skipped and unattempted exercises are intentionally omitted. The existing
/// session ID is reused so a retry replaces the same history record.
Workout? buildWorkoutFromSession(WorkoutSession session) {
  final entries = <ExerciseEntry>[];
  for (final exercise in session.exercises) {
    if (session.skippedExerciseIds.contains(exercise.exerciseId)) continue;
    final completed = session.completedByExerciseId[exercise.exerciseId] ??
        const <CompletedSet>[];
    if (completed.isEmpty) continue;
    entries.add(ExerciseEntry(
      name: exercise.displayName,
      sets: completed.map((set) => StrengthSet(
        weightKg: set.weightKg,
        reps: set.reps,
        rpe: set.rpe,
        warmup: set.warmup,
      )).toList(growable: false),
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

/// Cloud backup is best-effort and must never invalidate a local save.
Future<void> syncPlayerWorkoutBestEffort(
  Workout workout,
  Future<void> Function(Workout workout) sync,
) async {
  try {
    await sync(workout);
  } catch (_) {
    // The local WorkoutStore record remains authoritative.
  }
}
