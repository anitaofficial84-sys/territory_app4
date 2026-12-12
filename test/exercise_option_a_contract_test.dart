import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_lookup.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/strength_stats.dart';

void main() {
  group('Option A contract — aliases never merge PR groups', () {
    final now = DateTime(2026, 1, 1);

    Workout makeWorkout({
      required String id,
      required String exerciseName,
      required double weightKg,
      required int reps,
    }) {
      return Workout(
        id: id,
        started: now,
        exercises: [
          ExerciseEntry(
            name: exerciseName,
            sets: [
              StrengthSet(weightKg: weightKg, reps: reps),
            ],
          ),
        ],
      );
    }

    test('#23 aliases do NOT merge PR groups', () {
      // "Bench Press"         → alias match → bb_bench_press
      // "Barbell Bench Press" → display name match → bb_bench_press
      //
      // Option A: two DIFFERENT workout names → two DIFFERENT PR groups,
      // even though both resolve to the same catalogue exercise.

      final w1 = makeWorkout(
        id: 'w1',
        exerciseName: 'Bench Press',
        weightKg: 80,
        reps: 5,
      );
      final w2 = makeWorkout(
        id: 'w2',
        exerciseName: 'Barbell Bench Press',
        weightKg: 90,
        reps: 5,
      );

      // PR grouping key uses ExerciseEntry.key = normalizeExerciseName(name).
      // The two names normalise to DIFFERENT keys → different PR groups.
      expect(w1.exercises.first.key, 'bench press');
      expect(w2.exercises.first.key, 'barbell bench press');
      expect(w1.exercises.first.key, isNot(w2.exercises.first.key));

      // Verify via the real stats engine.
      final prs = computePRs([w1, w2]);
      expect(prs.keys, containsAll(['bench press', 'barbell bench press']),
          reason: 'Both names must remain as separate PR groups');

      expect(prs['bench press']!.maxWeightKg, 80.0,
          reason: 'Bench Press PR must stay 80kg, not merged with 90kg');
      expect(prs['barbell bench press']!.maxWeightKg, 90.0,
          reason: 'Barbell Bench Press PR must stay 90kg');
    });

    test('#23b both historical names independently resolve via Chest filter',
        () {
      // Verify EACH name resolves to Chest catalogue on its own.
      // (filterByMuscle dedupes catalogue IDs, so combining the names
      // would hide a failure of either one; test them separately.)

      final fromAlias = filterByMuscle(
        MuscleGroup.chest,
        ['Bench Press'],
      );
      final fromDisplay = filterByMuscle(
        MuscleGroup.chest,
        ['Barbell Bench Press'],
      );

      expect(
        fromAlias.map((e) => e.id),
        contains('bb_bench_press'),
        reason: 'Alias "Bench Press" must resolve to bb_bench_press '
            'under Chest filter',
      );
      expect(
        fromDisplay.map((e) => e.id),
        contains('bb_bench_press'),
        reason: 'Display name "Barbell Bench Press" must resolve to '
            'bb_bench_press under Chest filter',
      );
    });

    test('#23c both names resolve — neither is unclassified', () {
      final unclassified = findUnclassified(
        ['Bench Press', 'Barbell Bench Press'],
      );
      expect(unclassified, isEmpty,
          reason: 'Alias / display-name match must prevent '
              'unclassified flag for both names');
    });

    test('#23d unknown name remains unclassified', () {
      // Negative case: typo must NOT be silently classified.
      final unclassified = findUnclassified(
        ['Bench Press', 'bench presssss'],
      );
      expect(unclassified, contains('bench presssss'),
          reason: 'Unmatched name must stay unclassified');
      expect(unclassified.length, 1);
      expect(unclassified.contains('bench press'), isFalse,
          reason: 'Matched name must NOT appear in unclassified set');
    });
  });
}