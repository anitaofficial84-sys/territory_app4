import 'strength_models.dart';
import 'strength_stats.dart';

/// One real, saved workout observation for an exercise.
class ExercisePerformancePoint {
  const ExercisePerformancePoint({
    required this.workoutId,
    required this.date,
    required this.workingSets,
    required this.bestWeightKg,
    required this.bestReps,
    required this.volumeKg,
    required this.averageRpe,
  });

  final String workoutId;
  final DateTime date;
  final int workingSets;
  final double bestWeightKg;
  final int bestReps;
  final double volumeKg;
  final double? averageRpe;
}

enum ProgressionAdviceKind { insufficientData, keepSteady, reviewRecovery, gradualProgression }

class ExerciseProgressionInsight {
  const ExerciseProgressionInsight({
    required this.exerciseName,
    required this.history,
    required this.personalRecord,
    required this.adviceKind,
    required this.advice,
  });

  final String exerciseName;
  final List<ExercisePerformancePoint> history;
  final ExercisePr personalRecord;
  final ProgressionAdviceKind adviceKind;
  final String advice;

  static ExerciseProgressionInsight analyze(
    String exerciseName,
    Iterable<Workout> workouts,
  ) {
    final key = normalizeExerciseName(exerciseName);
    final ordered = workouts.toList()..sort((a, b) => a.started.compareTo(b.started));
    final points = <ExercisePerformancePoint>[];
    for (final workout in ordered) {
      final matches = workout.exercises.where((e) => e.key == key);
      if (matches.isEmpty) continue;
      final sets = matches.expand((e) => e.sets).where((s) => !s.warmup && s.reps > 0 && s.weightKg >= 0).toList();
      if (sets.isEmpty) continue;
      final weighted = sets.where((s) => s.weightKg > 0).toList();
      final bestWeight = weighted.isEmpty ? 0.0 : weighted.map((s) => s.weightKg).reduce((a, b) => a > b ? a : b);
      final bestReps = sets.where((s) => s.weightKg == bestWeight).map((s) => s.reps).reduce((a, b) => a > b ? a : b);
      final rpes = sets.map((s) => s.rpe).whereType<double>().toList();
      points.add(ExercisePerformancePoint(
        workoutId: workout.id,
        date: workout.started,
        workingSets: sets.length,
        bestWeightKg: bestWeight,
        bestReps: bestReps,
        volumeKg: sets.fold<double>(0, (sum, s) => sum + s.weightKg * s.reps),
        averageRpe: rpes.length != sets.length || rpes.any((rpe) => rpe < 1 || rpe > 10)
            ? null
            : rpes.reduce((a, b) => a + b) / rpes.length,
      ));
    }
    final relevant = ordered.where((w) => w.exercises.any((e) => e.key == key));
    final prs = computePrs(relevant);
    final pr = prs[key] ?? const ExercisePr();

    ProgressionAdviceKind kind;
    String advice;
    if (points.length < 3) {
      kind = ProgressionAdviceKind.insufficientData;
      advice = 'Log a few more completed sessions for this exercise. Territory will then compare your real training history.';
    } else {
      final latest = points.last;
      final previous = points[points.length - 2];
      if (latest.averageRpe == null || previous.averageRpe == null) {
        kind = ProgressionAdviceKind.keepSteady;
        advice = 'Keep your current level comfortable. Add an effort rating to completed sets to make future suggestions more useful.';
      } else if (latest.averageRpe! >= 9) {
        kind = ProgressionAdviceKind.reviewRecovery;
        advice = 'That recent session felt very demanding. Keep the next session comfortable and allow recovery; do not chase a progression.';
      } else if (latest.averageRpe! <= 7 && previous.averageRpe! <= 7 &&
          latest.bestWeightKg == previous.bestWeightKg &&
          latest.bestReps >= previous.bestReps) {
        kind = ProgressionAdviceKind.gradualProgression;
        advice = 'Your last two sessions look consistent and controlled. You may review a small, gradual progression in your plan if technique remains comfortable; no change is automatic.';
      } else {
        kind = ProgressionAdviceKind.keepSteady;
        advice = 'Keep the current plan steady and focus on consistent, controlled repetitions. Reassess after a few more completed sessions.';
      }
    }
    return ExerciseProgressionInsight(
      exerciseName: exerciseName,
      history: List.unmodifiable(points),
      personalRecord: pr,
      adviceKind: kind,
      advice: advice,
    );
  }
}
