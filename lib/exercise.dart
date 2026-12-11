/// Core exercise-library model types.
///
/// Built-in catalogue entries and user-created exercises share this model.
/// IDs are stable identifiers; display names and aliases are not used to
/// rewrite historical workout records in Exercise Library v1.

enum MuscleGroup {
  chest,
  back,
  shoulders,
  biceps,
  triceps,
  quads,
  hamstrings,
  glutes,
  calves,
  core,
  forearms,
  fullBody,
}

enum Equipment {
  barbell,
  dumbbell,
  machine,
  cable,
  bodyweight,
  kettlebell,
  band,
  other,
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.primaryMuscle,
    this.secondaryMuscles = const <MuscleGroup>[],
    required this.equipment,
    this.aliases = const <String>[],
    this.isCustom = false,
  });

  /// Stable, machine-readable identifier (for example, `bb_bench_press`).
  final String id;

  /// User-facing exercise name.
  final String name;

  final MuscleGroup primaryMuscle;
  final List<MuscleGroup> secondaryMuscles;
  final Equipment equipment;

  /// Alternate names used only for catalogue lookup/filtering.
  /// Stored raw; normalize when building the lookup index.
  /// They must never be used to merge historical strength statistics.
  final List<String> aliases;

  /// True only for exercises created by the current user.
  final bool isCustom;
}
