import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/training_profile.dart';
import 'package:territory_app/workout_planner.dart';

void main() {
  group('WorkoutPlanGenerator', () {
    test('creates sessions only for selected weekdays', () {
      final plan = WorkoutPlanGenerator.generate(const TrainingProfile(trainingDays: [1, 4, 6], sessionMinutes: 45, equipment: ['Bodyweight']), now: DateTime(2027, 1, 2));
      expect(plan.sessions.map((s) => s.weekday).toList(), [1, 4, 6]);
      expect(plan.sessions.every((s) => s.exercises.isNotEmpty), isTrue);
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
    test('ignores corrupt stored plan', () async {
      SharedPreferences.setMockInitialValues({WorkoutPlanStore.storageKey: '{bad json'});
      expect(await WorkoutPlanStore.load(), isNull);
    });
  });
}
