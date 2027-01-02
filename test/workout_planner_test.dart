import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/training_profile.dart';
import 'package:territory_app/workout_planner.dart';

void main() {
  group('WorkoutPlanGenerator', () {
    test('creates sessions only for selected weekdays', () {
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1, 4, 6], sessionMinutes: 45, equipment: ['Bodyweight']), now: DateTime(2027, 1, 2));
      expect(plan.sessions.map((s) => s.weekday).toList(), [1, 4, 6]);
      expect(plan.sessions.every((s) => s.exercises.isNotEmpty), isTrue);
    });
    test('includes supplied custom exercises in generated sessions', () {
      final custom = Exercise.custom(
        id: 'custom_9001_user_press',
        name: 'My Custom Press',
        primaryMuscle: MuscleGroup.chest,
        equipment: Equipment.bodyweight,
      );
      final plan = WorkoutPlanGenerator.generate(
        const TrainingProfile(trainingDays: [1], equipment: ['Bodyweight']),
        catalogue: [custom],
      );
      expect(plan.sessions.single.exercises.single.exerciseId, custom.id);
      expect(plan.sessions.single.exercises.single.name, custom.name);
    });

    test('does not use exercises outside selected equipment', () {
      final bodyweight = Exercise.custom(id: 'bw_only', name: 'Bodyweight only', primaryMuscle: MuscleGroup.chest, equipment: Equipment.bodyweight);
      final dumbbell = Exercise.custom(id: 'db_only', name: 'Dumbbell only', primaryMuscle: MuscleGroup.chest, equipment: Equipment.dumbbell);
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1], equipment: ['Bodyweight']), catalogue: [bodyweight, dumbbell]);
      expect(plan.sessions.single.exercises.map((e) => e.exerciseId), ['bw_only']);
    });
    test('returns no sessions when equipment or goal has no matching exercise', () {
      final dumbbell = Exercise.custom(id: 'db_only', name: 'Dumbbell only', primaryMuscle: MuscleGroup.chest, equipment: Equipment.dumbbell);
      final noEquipment = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1], equipment: []), catalogue: [dumbbell]);
      final noGoalMatch = WorkoutPlanGenerator.generate(const TrainingProfile(goal: TrainingGoal.strength, trainingDays: [1], equipment: ['Dumbbells']), catalogue: [Exercise.custom(id: 'pull', name: 'Pull movement', primaryMuscle: MuscleGroup.back, equipment: Equipment.dumbbell)]);
      expect(noEquipment.sessions, isEmpty);
      expect(noGoalMatch.sessions, isEmpty);
    });
    test('session exercise count follows available session duration', () {
      final shortPlan = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1], sessionMinutes: 10));
      final longPlan = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1], sessionMinutes: 60));
      expect(shortPlan.sessions.single.exercises, hasLength(1));
      expect(longPlan.sessions.single.exercises.length, greaterThan(shortPlan.sessions.single.exercises.length));
      expect(longPlan.sessions.single.exercises.length, lessThanOrEqualTo(6));
    });
    test('strength plan rotates focus labels', () {
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile(goal: TrainingGoal.strength, trainingDays: [1, 3, 5], equipment: ['Bodyweight', 'Dumbbells']));
      final titles = plan.sessions.map((s) => s.title).join('|');
      expect(titles, contains('Push')); expect(titles, contains('Pull')); expect(titles, contains('Lower body'));
    });
    test('round trips plan JSON', () {
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile());
      final restored = WorkoutPlan.fromJson(plan.toJson());
      expect(restored.sessions.length, plan.sessions.length);
      expect(restored.sessions.first.exercises.first.exerciseId, plan.sessions.first.exercises.first.exerciseId);
    });
  });
  group('WorkoutPlanStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    test('save and load plan', () async {
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile());
      await WorkoutPlanStore.save(plan);
      expect((await WorkoutPlanStore.load())?.sessions.length, plan.sessions.length);
    });
    test('history snapshots the previous plan and restore saves the current plan', () async {
      final first = WorkoutPlanGenerator.generate(const TrainingProfile(goal: TrainingGoal.generalFitness));
      final second = WorkoutPlanGenerator.generate(const TrainingProfile(goal: TrainingGoal.strength));
      await WorkoutPlanStore.save(first);
      await WorkoutPlanStore.save(second);

      final historyAfterUpdate = await WorkoutPlanStore.loadHistory();
      expect(historyAfterUpdate, hasLength(1));
      expect(historyAfterUpdate.single.sessions.first.title, first.sessions.first.title);
      expect((await WorkoutPlanStore.load())?.sessions.first.title, second.sessions.first.title);

      await WorkoutPlanStore.restore(first);
      expect((await WorkoutPlanStore.load())?.sessions.first.title, first.sessions.first.title);
      final historyAfterRestore = await WorkoutPlanStore.loadHistory();
      expect(historyAfterRestore, hasLength(2));
      expect(historyAfterRestore.first.sessions.first.title, second.sessions.first.title);
    });
    test('keeps valid history entries when one snapshot is corrupt', () async {
      final valid = WorkoutPlanGenerator.generate(const TrainingProfile()).toJson();
      SharedPreferences.setMockInitialValues({WorkoutPlanStore.historyKey: jsonEncode([valid, {'version': 999}, 'bad'])});
      expect(await WorkoutPlanStore.loadHistory(), hasLength(1));
    });
    test('ignores corrupt stored plan', () async {
      SharedPreferences.setMockInitialValues({WorkoutPlanStore.storageKey: '{bad json'});
      expect(await WorkoutPlanStore.load(), isNull);
    });
  });
}
