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
    test('ignores corrupt stored plan', () async {
      SharedPreferences.setMockInitialValues({WorkoutPlanStore.storageKey: '{bad json'});
      expect(await WorkoutPlanStore.load(), isNull);
    });
  });
}
