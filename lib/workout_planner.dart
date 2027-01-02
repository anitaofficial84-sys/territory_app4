import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'exercise.dart';
import 'exercise_catalogue.dart';
import 'training_profile.dart';

class PlannedExercise {
  const PlannedExercise({required this.exerciseId, required this.name, this.sets = 2, this.reps = 8, this.restSeconds = 60});
  final String exerciseId;
  final String name;
  final int sets;
  final int reps;
  final int restSeconds;
  Map<String, Object?> toJson() => {'exerciseId': exerciseId, 'name': name, 'sets': sets, 'reps': reps, 'restSeconds': restSeconds};
  factory PlannedExercise.fromJson(Map<String, dynamic> j) {
    final id = j['exerciseId'], name = j['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) throw const FormatException('Invalid planned exercise');
    return PlannedExercise(exerciseId: id, name: name, sets: ((j['sets'] as num?)?.toInt() ?? 2).clamp(1, 5).toInt(), reps: ((j['reps'] as num?)?.toInt() ?? 8).clamp(1, 30).toInt(), restSeconds: ((j['restSeconds'] as num?)?.toInt() ?? 60).clamp(0, 300).toInt());
  }
}

class PlannedSession {
  const PlannedSession({required this.weekday, required this.title, required this.exercises});
  final int weekday;
  final String title;
  final List<PlannedExercise> exercises;
  Map<String, Object?> toJson() => {'weekday': weekday, 'title': title, 'exercises': exercises.map((e) => e.toJson()).toList()};
  factory PlannedSession.fromJson(Map<String, dynamic> j) {
    final day = (j['weekday'] as num?)?.toInt() ?? 1;
    if (day < 1 || day > 7 || j['title'] is! String || j['exercises'] is! List) throw const FormatException('Invalid planned session');
    final rawExercises = j['exercises'] as List;
    if (rawExercises.any((e) => e is! Map)) throw const FormatException('Invalid planned exercises');
    return PlannedSession(weekday: day, title: j['title'] as String, exercises: rawExercises.map((e) => PlannedExercise.fromJson(Map<String, dynamic>.from(e as Map))).toList());
  }
}

class WorkoutPlan {
  const WorkoutPlan({required this.createdAt, required this.sessions});
  final DateTime createdAt;
  final List<PlannedSession> sessions;
  Map<String, Object?> toJson() => {'version': 1, 'createdAt': createdAt.toUtc().toIso8601String(), 'sessions': sessions.map((s) => s.toJson()).toList()};
  factory WorkoutPlan.fromJson(Map<String, dynamic> j) {
    if (j['version'] != 1 || j['sessions'] is! List || j['createdAt'] is! String) throw const FormatException('Unsupported workout plan');
    final rawSessions = j['sessions'] as List;
    if (rawSessions.any((e) => e is! Map)) throw const FormatException('Invalid planned sessions');
    return WorkoutPlan(createdAt: DateTime.parse(j['createdAt'] as String), sessions: rawSessions.map((e) => PlannedSession.fromJson(Map<String, dynamic>.from(e as Map))).toList());
  }
}

class WorkoutPlanGenerator {
  static const maxExercisesPerSession = 6;
  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static WorkoutPlan generate(TrainingProfile profile, {DateTime? now, List<Exercise>? catalogue}) {
    final source = catalogue ?? kBuiltinExercises;
    final allowed = _allowedEquipment(profile.equipment);
    final pool = source.where((e) => allowed.contains(e.equipment)).toList();
    final days = profile.trainingDays.toSet().where((d) => d >= 1 && d <= 7).toList()..sort();
    final count = ((profile.sessionMinutes - 10) ~/ 8 + 1).clamp(1, maxExercisesPerSession);
    final sessions = <PlannedSession>[];
    for (var i = 0; i < days.length; i++) {
      final focus = _focus(profile.goal, i);
      final filtered = pool.where((e) => focus.isEmpty || focus.contains(e.primaryMuscle) || e.secondaryMuscles.any(focus.contains)).toList();
      final candidates = filtered;
      final chosen = <Exercise>[];
      final ids = <String>{};
      for (final e in candidates) { if (ids.add(e.id)) chosen.add(e); if (chosen.length == count) break; }
      if (chosen.isEmpty) continue;
      final sets = profile.experience == TrainingExperience.beginner ? 2 : 3;
      final reps = profile.goal == TrainingGoal.endurance ? 10 : 8;
      sessions.add(PlannedSession(weekday: days[i], title: '${_days[days[i] - 1]} • ${_label(profile.goal, i)}', exercises: chosen.map((e) => PlannedExercise(exerciseId: e.id, name: e.name, sets: sets, reps: reps)).toList()));
    }
    return WorkoutPlan(createdAt: now ?? DateTime.now(), sessions: sessions);
  }
  static List<Exercise> availableExercises(TrainingProfile profile, {List<Exercise>? catalogue, int sessionIndex = 0}) {
    final source = catalogue ?? kBuiltinExercises;
    final allowed = _allowedEquipment(profile.equipment);
    final focus = _focus(profile.goal, sessionIndex);
    return source.where((e) => allowed.contains(e.equipment) &&
      (focus.isEmpty || focus.contains(e.primaryMuscle) || e.secondaryMuscles.any(focus.contains))).toList();
  }
  static Set<Equipment> _allowedEquipment(List<String> labels) {
    final result = <Equipment>{};
    for (final label in labels) {
      switch (label.toLowerCase()) {
        case 'bodyweight': result.add(Equipment.bodyweight); break;
        case 'dumbbells': result.add(Equipment.dumbbell); break;
        case 'barbell': result.add(Equipment.barbell); break;
        case 'machines': result.add(Equipment.machine); break;
        case 'resistance bands': result.add(Equipment.band); break;
        case 'kettlebell': result.add(Equipment.kettlebell); break;
        case 'bench': result.addAll({Equipment.other, Equipment.bodyweight}); break;
      }
    }
    return result;
  }
  static Set<MuscleGroup> _focus(TrainingGoal goal, int i) => switch (goal) {
    TrainingGoal.strength => switch (i % 3) { 0 => {MuscleGroup.chest, MuscleGroup.shoulders, MuscleGroup.triceps}, 1 => {MuscleGroup.back, MuscleGroup.biceps, MuscleGroup.forearms}, _ => {MuscleGroup.quads, MuscleGroup.hamstrings, MuscleGroup.glutes, MuscleGroup.calves} },
    TrainingGoal.mobility => {MuscleGroup.fullBody, MuscleGroup.core, MuscleGroup.glutes},
    _ => {MuscleGroup.fullBody, MuscleGroup.core, MuscleGroup.quads, MuscleGroup.back, MuscleGroup.chest},
  };
  static String _label(TrainingGoal goal, int i) => switch (goal) {
    TrainingGoal.strength => const ['Push', 'Pull', 'Lower body'][i % 3],
    TrainingGoal.endurance => 'Endurance',
    TrainingGoal.mobility => 'Mobility',
    TrainingGoal.consistency => 'Movement',
    TrainingGoal.generalFitness => 'Full body',
  };
}

class WorkoutPlanStore {
  WorkoutPlanStore._();
  static const storageKey = 'territory_workout_plan_v1';
  static const historyKey = 'territory_workout_plan_history_v1';
  static Future<WorkoutPlan?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null) return null;
    try { final value = jsonDecode(raw); if (value is Map<String, dynamic>) return WorkoutPlan.fromJson(value); } catch (_) { /* Ignore corrupt or unsupported plans. */ }
    return null;
  }
  static Future<List<WorkoutPlan>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(historyKey);
    if (raw == null) return <WorkoutPlan>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <WorkoutPlan>[];
      final valid = <WorkoutPlan>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try { valid.add(WorkoutPlan.fromJson(Map<String, dynamic>.from(item))); } catch (_) { /* Skip only the invalid snapshot. */ }
      }
      return valid;
    } catch (_) { return <WorkoutPlan>[]; }
  }
  static Future<void> save(WorkoutPlan plan) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getString(storageKey);
    if (current != null) {
      try {
        final decoded = jsonDecode(current);
        if (decoded is Map<String, dynamic>) {
          final history = await loadHistory();
          history.insert(0, WorkoutPlan.fromJson(decoded));
          await prefs.setString(historyKey, jsonEncode(history.take(10).map((p) => p.toJson()).toList()));
        }
      } catch (_) { /* Corrupt snapshots are never preserved. */ }
    }
    await prefs.setString(storageKey, jsonEncode(plan.toJson()));
  }
  static Future<void> restore(WorkoutPlan plan) => save(plan);
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}
