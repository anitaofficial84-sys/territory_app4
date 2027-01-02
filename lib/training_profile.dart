import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum TrainingGoal { generalFitness, strength, endurance, mobility, consistency }
enum TrainingExperience { beginner, intermediate, experienced }

class TrainingProfile {
  final TrainingGoal goal;
  final TrainingExperience experience;
  final List<int> trainingDays;
  final int sessionMinutes;
  final List<String> equipment;

  const TrainingProfile({
    this.goal = TrainingGoal.generalFitness,
    this.experience = TrainingExperience.beginner,
    this.trainingDays = const <int>[1, 3, 5],
    this.sessionMinutes = 30,
    this.equipment = const <String>['Bodyweight'],
  });

  TrainingProfile copyWith({
    TrainingGoal? goal,
    TrainingExperience? experience,
    List<int>? trainingDays,
    int? sessionMinutes,
    List<String>? equipment,
  }) => TrainingProfile(
    goal: goal ?? this.goal,
    experience: experience ?? this.experience,
    trainingDays: trainingDays ?? this.trainingDays,
    sessionMinutes: sessionMinutes ?? this.sessionMinutes,
    equipment: equipment ?? this.equipment,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'goal': goal.name,
    'experience': experience.name,
    'trainingDays': trainingDays,
    'sessionMinutes': sessionMinutes,
    'equipment': equipment,
  };

  static TrainingProfile fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.firstWhere((v) => v.name == raw, orElse: () => fallback);

    final rawDays = json['trainingDays'];
    final List<int> days;
    if (rawDays is List) {
      days = rawDays
          .whereType<num>()
          .map((v) => v.toInt())
          .where((v) => v >= 1 && v <= 7)
          .toSet()
          .toList();
      days.sort();
    } else {
      days = <int>[1, 3, 5];
    }
    final rawMinutes = json['sessionMinutes'];
    final minutes = rawMinutes is num ? rawMinutes.toInt().clamp(10, 180) : 30;
    final rawEquipment = json['equipment'];
    final allowed = TrainingProfileStore.equipmentOptions.toSet();
    final equipment = rawEquipment is List
        ? rawEquipment.whereType<String>().where(allowed.contains).toSet().toList()
        : <String>['Bodyweight'];
    return TrainingProfile(
      goal: enumValue(TrainingGoal.values, json['goal'], TrainingGoal.generalFitness),
      experience: enumValue(TrainingExperience.values, json['experience'], TrainingExperience.beginner),
      trainingDays: days,
      sessionMinutes: minutes,
      equipment: equipment.isEmpty ? const <String>['Bodyweight'] : equipment,
    );
  }
}

class TrainingProfileStore {
  TrainingProfileStore._();
  static const String storageKey = 'territory_training_profile_v1';
  static const List<String> equipmentOptions = <String>[
    'Bodyweight', 'Dumbbells', 'Barbell', 'Resistance bands',
    'Machines', 'Kettlebell', 'Bench',
  ];

  static Future<TrainingProfile> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null) return const TrainingProfile();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return TrainingProfile.fromJson(decoded);
    } catch (_) {
      // Keep safe defaults if a stored profile is unreadable.
    }
    return const TrainingProfile();
  }

  static Future<void> save(TrainingProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(profile.toJson()));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}
