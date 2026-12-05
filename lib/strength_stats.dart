import 'strength_models.dart';

/// Epley estimate of a one-rep max. Only trusted up to 12 reps, so heavier
/// rep counts return 0 (no estimate) and never create a record.
double estimatedOneRepMax(double weightKg, int reps) {
  if (weightKg <= 0 || reps <= 0 || reps > 12) return 0;
  if (reps == 1) return weightKg;
  return weightKg * (1 + reps / 30);
}

class ExercisePr {
  const ExercisePr({this.maxWeightKg = 0, this.maxReps = 0, this.bestE1rmKg = 0});

  final double maxWeightKg;
  final int maxReps;
  final double bestE1rmKg;

  bool get isEmpty => maxWeightKg == 0 && maxReps == 0 && bestE1rmKg == 0;

  ExercisePr withSet(StrengthSet s) {
    if (s.warmup || s.reps <= 0 || s.weightKg < 0) return this;
    final e1 = estimatedOneRepMax(s.weightKg, s.reps);
    return ExercisePr(
      maxWeightKg: s.weightKg > maxWeightKg ? s.weightKg : maxWeightKg,
      maxReps: s.reps > maxReps ? s.reps : maxReps,
      bestE1rmKg: e1 > bestE1rmKg ? e1 : bestE1rmKg,
    );
  }
}

/// Records per exercise (keyed by normalized name). Warm-up sets never count.
Map<String, ExercisePr> computePrs(Iterable<Workout> workouts) {
  final out = <String, ExercisePr>{};
  for (final w in workouts) {
    for (final e in w.exercises) {
      var pr = out[e.key] ?? const ExercisePr();
      for (final s in e.sets) {
        pr = pr.withSet(s);
      }
      if (!pr.isEmpty) out[e.key] = pr;
    }
  }
  return out;
}

/// Display name for each exercise key: the spelling used most recently.
Map<String, String> displayNames(Iterable<Workout> workouts) {
  final sorted = workouts.toList()..sort((a, b) => a.started.compareTo(b.started));
  final out = <String, String>{};
  for (final w in sorted) {
    for (final e in w.exercises) {
      out[e.key] = e.name;
    }
  }
  return out;
}

enum PrKind { weight, reps, oneRepMax }

class NewPr {
  const NewPr(this.exercise, this.kind, this.value);

  final String exercise;
  final PrKind kind;

  /// Kilograms for weight and one-rep-max, a rep count for reps.
  final double value;
}

/// What [workout] beat compared with [before]. An exercise logged for the
/// first time has nothing to beat, so it reports no record.
List<NewPr> findNewPrs(Workout workout, Iterable<Workout> before) {
  final prev = computePrs(before);
  final out = <NewPr>[];
  for (final e in workout.exercises) {
    final old = prev[e.key];
    if (old == null) continue;
    var now = const ExercisePr();
    for (final s in e.sets) {
      now = now.withSet(s);
    }
    if (now.maxWeightKg > old.maxWeightKg) {
      out.add(NewPr(e.name, PrKind.weight, now.maxWeightKg));
    }
    if (old.maxWeightKg == 0 && now.maxWeightKg == 0 && now.maxReps > old.maxReps) {
      out.add(NewPr(e.name, PrKind.reps, now.maxReps.toDouble()));
    }
    if (now.bestE1rmKg > old.bestE1rmKg) {
      out.add(NewPr(e.name, PrKind.oneRepMax, now.bestE1rmKg));
    }
  }
  return out;
}
