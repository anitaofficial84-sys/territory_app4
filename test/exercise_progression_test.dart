import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise_progression.dart';
import 'package:territory_app/strength_models.dart';

Workout workout(String id, int day, {double weight = 40, int reps = 8, double? rpe = 7, bool warmup = false}) => Workout(
  id: id,
  started: DateTime.utc(2027, 1, day),
  ended: DateTime.utc(2027, 1, day, 10, 30),
  exercises: [ExerciseEntry(name: 'Bench Press', sets: [
    StrengthSet(weightKg: weight + 10, reps: 10, warmup: true),
    StrengthSet(weightKg: weight, reps: reps, rpe: rpe, warmup: warmup),
    StrengthSet(weightKg: weight, reps: reps - 1, rpe: rpe),
  ])],
);

void main() {
  test('history uses completed working sets only and sorts chronologically', () {
    final insight = ExerciseProgressionInsight.analyze(' bench press ', [
      workout('later', 3), workout('earlier', 1),
    ]);
    expect(insight.history.map((p) => p.workoutId), ['earlier', 'later']);
    expect(insight.history.first.workingSets, 2);
    expect(insight.history.first.bestWeightKg, 40);
    expect(insight.history.first.volumeKg, 40 * 8 + 40 * 7);
  });

  test('insufficient history does not invent a progression', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [workout('a', 1), workout('b', 2)]);
    expect(insight.adviceKind, ProgressionAdviceKind.insufficientData);
  });

  test('consistent controlled sessions produce an optional gradual suggestion', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [
      workout('a', 1, weight: 40, reps: 8, rpe: 7),
      workout('b', 2, weight: 40, reps: 8, rpe: 7),
      workout('c', 3, weight: 40, reps: 9, rpe: 7),
    ]);
    expect(insight.adviceKind, ProgressionAdviceKind.gradualProgression);
    expect(insight.advice, contains('no change is automatic'));
  });

  test('high recent effort recommends recovery rather than progression', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [
      workout('a', 1), workout('b', 2), workout('c', 3, rpe: 9),
    ]);
    expect(insight.adviceKind, ProgressionAdviceKind.reviewRecovery);
  });

  test('missing effort ratings hold progression until better data exists', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [
      workout('a', 1, rpe: null), workout('b', 2, rpe: null), workout('c', 3, rpe: null),
    ]);
    expect(insight.adviceKind, ProgressionAdviceKind.keepSteady);
    expect(insight.advice, contains('effort rating'));
  });

  test('partial effort ratings do not produce a progression suggestion', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [
      Workout(id: 'a', started: DateTime.utc(2027, 1, 1), exercises: [
        const ExerciseEntry(name: 'Bench Press', sets: [
          StrengthSet(weightKg: 40, reps: 8, rpe: 7),
          StrengthSet(weightKg: 40, reps: 7),
        ]),
      ]),
      workout('b', 2),
      workout('c', 3),
    ]);
    expect(insight.adviceKind, ProgressionAdviceKind.keepSteady);
    expect(insight.history.first.averageRpe, isNull);
  });

  test('warmup-only exercise entries are not treated as performance sessions', () {
    final insight = ExerciseProgressionInsight.analyze('Bench Press', [
      Workout(id: 'warmup', started: DateTime.utc(2027, 1, 1), exercises: [
        const ExerciseEntry(name: 'Bench Press', sets: [StrengthSet(weightKg: 100, reps: 5, warmup: true)]),
      ]),
    ]);
    expect(insight.history, isEmpty);
    expect(insight.personalRecord.isEmpty, isTrue);
  });
}
