enum WeightUnit { kg, lb }

const double _lbPerKg = 2.2046226218;

double kgToLb(double kg) => kg * _lbPerKg;
double lbToKg(double lb) => lb / _lbPerKg;

String unitLabel(WeightUnit u) => u == WeightUnit.kg ? 'kg' : 'lb';

/// Weight as shown to the person: converted to [unit], one decimal at most.
String formatWeight(double kg, WeightUnit unit) {
  final v = unit == WeightUnit.kg ? kg : kgToLb(kg);
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
}

/// Lets "Bench  Press " and "bench press" count as the same exercise.
String normalizeExerciseName(String s) =>
    s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// One set. Weight is always stored in kg; 0 means bodyweight.
class StrengthSet {
  const StrengthSet({
    required this.weightKg,
    required this.reps,
    this.rpe,
    this.warmup = false,
  });

  final double weightKg;
  final int reps;
  final double? rpe;
  final bool warmup;

  Map<String, dynamic> toJson() => {
        'w': weightKg,
        'r': reps,
        if (rpe != null) 'rpe': rpe,
        if (warmup) 'wu': true,
      };

  factory StrengthSet.fromJson(Map<String, dynamic> j) => StrengthSet(
        weightKg: (j['w'] as num).toDouble(),
        reps: (j['r'] as num).toInt(),
        rpe: (j['rpe'] as num?)?.toDouble(),
        warmup: j['wu'] == true,
      );
}

class ExerciseEntry {
  const ExerciseEntry({required this.name, required this.sets});

  final String name;
  final List<StrengthSet> sets;

  String get key => normalizeExerciseName(name);

  Map<String, dynamic> toJson() => {
        'name': name,
        'sets': sets.map((s) => s.toJson()).toList(),
      };

  factory ExerciseEntry.fromJson(Map<String, dynamic> j) => ExerciseEntry(
        name: j['name'] as String,
        sets: (j['sets'] as List)
            .map((s) => StrengthSet.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

class Workout {
  const Workout({
    required this.id,
    required this.started,
    this.ended,
    this.note,
    required this.exercises,
  });

  final String id;
  final DateTime started;
  final DateTime? ended;
  final String? note;
  final List<ExerciseEntry> exercises;

  /// When the workout was last saved. Sync keeps the newer copy.
  DateTime get updatedAt => ended ?? started;

  int get setCount => exercises.fold(0, (n, e) => n + e.sets.length);

  /// Total weight x reps over working sets (warm-ups left out), in kg.
  double get volumeKg {
    var total = 0.0;
    for (final e in exercises) {
      for (final s in e.sets) {
        if (!s.warmup) total += s.weightKg * s.reps;
      }
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'started': started.toUtc().toIso8601String(),
        if (ended != null) 'ended': ended!.toUtc().toIso8601String(),
        if (note != null && note!.isNotEmpty) 'note': note,
        'exercises': exercises.map((e) => e.toJson()).toList(),
      };

  factory Workout.fromJson(Map<String, dynamic> j) => Workout(
        id: j['id'] as String,
        started: DateTime.parse(j['started'] as String),
        ended: j['ended'] == null ? null : DateTime.parse(j['ended'] as String),
        note: j['note'] as String?,
        exercises: (j['exercises'] as List)
            .map((e) => ExerciseEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
