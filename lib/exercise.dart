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

MuscleGroup _parseMuscleGroup(String? name) {
  return MuscleGroup.values.firstWhere(
    (muscle) => muscle.name == name,
    orElse: () => MuscleGroup.fullBody,
  );
}

Equipment _parseEquipment(String? name) {
  return Equipment.values.firstWhere(
    (equipment) => equipment.name == name,
    orElse: () => Equipment.other,
  );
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

  /// Creates a user exercise with defensive, unmodifiable collection fields.
  factory Exercise.custom({
    required String id,
    required String name,
    required MuscleGroup primaryMuscle,
    List<MuscleGroup> secondaryMuscles = const <MuscleGroup>[],
    required Equipment equipment,
    List<String> aliases = const <String>[],
  }) {
    return Exercise(
      id: id,
      name: name,
      primaryMuscle: primaryMuscle,
      secondaryMuscles: List<MuscleGroup>.unmodifiable(secondaryMuscles),
      equipment: equipment,
      aliases: List<String>.unmodifiable(aliases),
      isCustom: true,
    );
  }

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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'primaryMuscle': primaryMuscle.name,
        'secondaryMuscles':
            secondaryMuscles.map((muscle) => muscle.name).toList(),
        'equipment': equipment.name,
        'aliases': List<String>.from(aliases),
        'isCustom': isCustom,
      };

  /// Unknown enum names fall back safely for forward/backward compatibility.
  /// The custom store independently forces loaded records to isCustom=true.
  factory Exercise.fromJson(Map<String, dynamic> json) {
    final secondary = json['secondaryMuscles'] as List<dynamic>? ?? const [];
    final rawAliases = json['aliases'] as List<dynamic>? ?? const [];
    return Exercise(
      id: json['id'] as String,
      name: json['name'] as String,
      primaryMuscle: _parseMuscleGroup(json['primaryMuscle'] as String?),
      secondaryMuscles: List<MuscleGroup>.unmodifiable(
        secondary.map((muscle) => _parseMuscleGroup(muscle as String?)),
      ),
      equipment: _parseEquipment(json['equipment'] as String?),
      aliases: List<String>.unmodifiable(
        rawAliases.map((alias) => alias as String),
      ),
      isCustom: json['isCustom'] as bool? ?? true,
    );
  }
}
