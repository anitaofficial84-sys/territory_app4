import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/training_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TrainingProfile', () {
    test('round trips preferences through JSON', () {
      const profile = TrainingProfile(
        goal: TrainingGoal.strength,
        experience: TrainingExperience.intermediate,
        trainingDays: [2, 4, 6],
        sessionMinutes: 45,
        equipment: ['Dumbbells', 'Barbell'],
      );
      final restored = TrainingProfile.fromJson(profile.toJson());
      expect(restored.goal, TrainingGoal.strength);
      expect(restored.experience, TrainingExperience.intermediate);
      expect(restored.trainingDays, [2, 4, 6]);
      expect(restored.sessionMinutes, 45);
      expect(restored.equipment, ['Dumbbells', 'Barbell']);
    });

    test('clamps invalid duration and filters invalid days and equipment', () {
      final profile = TrainingProfile.fromJson({
        'goal': 'unknown',
        'experience': 'unknown',
        'trainingDays': [0, 2, 2, 8, '4'],
        'sessionMinutes': 999,
        'equipment': ['Barbell', 'Unknown'],
      });
      expect(profile.goal, TrainingGoal.generalFitness);
      expect(profile.experience, TrainingExperience.beginner);
      expect(profile.trainingDays, [2]);
      expect(profile.sessionMinutes, 180);
      expect(profile.equipment, ['Barbell']);
    });
  });

  group('TrainingProfileStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('returns safe defaults when no profile exists', () async {
      final profile = await TrainingProfileStore.load();
      expect(profile.goal, TrainingGoal.generalFitness);
      expect(profile.trainingDays, [1, 3, 5]);
    });

    test('saves, loads and clears the local profile', () async {
      const profile = TrainingProfile(
        goal: TrainingGoal.endurance,
        trainingDays: [1, 5],
        sessionMinutes: 60,
        equipment: ['Bodyweight'],
      );
      await TrainingProfileStore.save(profile);
      expect((await TrainingProfileStore.load()).goal, TrainingGoal.endurance);
      await TrainingProfileStore.clear();
      expect((await TrainingProfileStore.load()).goal, TrainingGoal.generalFitness);
    });

    test('ignores corrupt stored JSON without throwing', () async {
      SharedPreferences.setMockInitialValues({
        TrainingProfileStore.storageKey: '{not-json',
      });
      expect((await TrainingProfileStore.load()).goal, TrainingGoal.generalFitness);
    });
  });
}
