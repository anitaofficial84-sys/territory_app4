import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/strength_stats.dart';

Workout _w(String id, DateTime t, List<ExerciseEntry> ex) =>
    Workout(id: id, started: t, exercises: ex);

ExerciseEntry _e(String name, List<StrengthSet> sets) =>
    ExerciseEntry(name: name, sets: sets);

StrengthSet _s(double kg, int reps, {bool warmup = false}) =>
    StrengthSet(weightKg: kg, reps: reps, warmup: warmup);

void main() {
  final t0 = DateTime.utc(2026, 1, 1);

  group('units', () {
    test('kg and lb round trip', () {
      expect(lbToKg(kgToLb(100)), closeTo(100, 1e-9));
      expect(formatWeight(100, WeightUnit.lb), '220.5');
      expect(formatWeight(60, WeightUnit.kg), '60');
      expect(formatWeight(62.5, WeightUnit.kg), '62.5');
      expect(formatWeight(lbToKg(135), WeightUnit.lb), '135');
    });
  });

  group('names', () {
    test('spacing and case do not matter', () {
      expect(normalizeExerciseName('  Bench   Press '), 'bench press');
    });
  });

  group('json', () {
    test('workout round trip', () {
      final w = Workout(
        id: 'a',
        started: t0,
        ended: t0.add(const Duration(hours: 1)),
        note: 'felt good',
        exercises: [
          _e('Squat', [
            const StrengthSet(weightKg: 100, reps: 5, rpe: 8.5),
            _s(60, 8, warmup: true),
          ]),
        ],
      );
      final back = Workout.fromJson(w.toJson());
      expect(back.id, 'a');
      expect(back.note, 'felt good');
      expect(back.exercises.single.sets.length, 2);
      expect(back.exercises.single.sets.first.rpe, 8.5);
      expect(back.exercises.single.sets.last.warmup, isTrue);
      expect(back.started, t0);
    });

    test('volume leaves out warm-ups', () {
      final w = _w('a', t0, [
        _e('Squat', [_s(100, 5), _s(60, 10, warmup: true)]),
      ]);
      expect(w.volumeKg, 500);
      expect(w.setCount, 2);
    });
  });

  group('one rep max', () {
    test('Epley estimate and limits', () {
      expect(estimatedOneRepMax(100, 1), 100);
      expect(estimatedOneRepMax(100, 5), closeTo(116.67, 0.01));
      expect(estimatedOneRepMax(100, 13), 0);
      expect(estimatedOneRepMax(0, 5), 0);
      expect(estimatedOneRepMax(100, 0), 0);
    });
  });

  group('records', () {
    test('warm-up sets never count', () {
      final prs = computePrs([
        _w('a', t0, [
          _e('Bench', [_s(100, 5, warmup: true), _s(80, 5)]),
        ]),
      ]);
      expect(prs['bench']!.maxWeightKg, 80);
    });

    test('same exercise with different spelling is one record', () {
      final prs = computePrs([
        _w('a', t0, [_e('Bench Press', [_s(80, 5)])]),
        _w('b', t0.add(const Duration(days: 1)), [_e(' bench  press', [_s(85, 3)])]),
      ]);
      expect(prs.length, 1);
      expect(prs['bench press']!.maxWeightKg, 85);
    });

    test('first time logging an exercise reports nothing', () {
      final w = _w('b', t0, [_e('Squat', [_s(100, 5)])]);
      expect(findNewPrs(w, const []), isEmpty);
    });

    test('heavier set gives a weight and a 1RM record', () {
      final before = [_w('a', t0, [_e('Bench', [_s(80, 5)])])];
      final now = _w('b', t0.add(const Duration(days: 7)), [_e('Bench', [_s(85, 5)])]);
      final kinds = findNewPrs(now, before).map((p) => p.kind).toSet();
      expect(kinds, {PrKind.weight, PrKind.oneRepMax});
    });

    test('a lighter day gives no record', () {
      final before = [_w('a', t0, [_e('Bench', [_s(80, 5)])])];
      final now = _w('b', t0.add(const Duration(days: 7)), [_e('Bench', [_s(70, 5)])]);
      expect(findNewPrs(now, before), isEmpty);
    });

    test('bodyweight exercise gets a reps record', () {
      final before = [_w('a', t0, [_e('Pull up', [_s(0, 8)])])];
      final now = _w('b', t0.add(const Duration(days: 7)), [_e('Pull up', [_s(0, 10)])]);
      final prs = findNewPrs(now, before);
      expect(prs.single.kind, PrKind.reps);
      expect(prs.single.value, 10);
    });

    test('a heavier warm-up is not a record', () {
      final before = [_w('a', t0, [_e('Bench', [_s(80, 5)])])];
      final now = _w('b', t0.add(const Duration(days: 7)), [
        _e('Bench', [_s(120, 1, warmup: true), _s(75, 5)]),
      ]);
      expect(findNewPrs(now, before), isEmpty);
    });
  });
}
