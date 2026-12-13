import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_lookup.dart';

void main() {
  group('exercise lookup', () {
    test('#16 findExerciseByQuery is case-insensitive', () {
      expect(findExerciseByQuery('BENCH PRESS')?.id, 'bb_bench_press');
    });

    test('#17 findExerciseByQuery collapses whitespace', () {
      expect(findExerciseByQuery('  bench   press  ')?.id, 'bb_bench_press');
    });

    test('#18 short squat alias resolves to the canonical barbell exercise', () {
      expect(findExerciseByQuery('squat')?.id, 'bb_back_squat');
      expect(findExerciseByQuery('sQuAt')?.id, 'bb_back_squat');
    });

    test('#24 findUnclassified returns normalized unresolved names', () {
      expect(
        findUnclassified(['Bench Press', 'Unknown Lift']),
        equals(<String>{'unknown lift'}),
      );
    });

    test('#25 filterByMuscle excludes unclassified names', () {
      expect(
        filterByMuscle(MuscleGroup.chest, ['Unknown Lift']),
        isEmpty,
      );
    });

    test('#26 filterByMuscle includes alias-matched catalogue exercises', () {
      final results = filterByMuscle(MuscleGroup.chest, ['Bench Press']);
      expect(results.map((exercise) => exercise.id),
          contains('bb_bench_press'));
    });

    test('#27 filterByMuscle handles empty input', () {
      expect(filterByMuscle(MuscleGroup.chest, <String>[]), isEmpty);
    });

    test('#28 findExerciseByQuery does not use fuzzy matching', () {
      expect(findExerciseByQuery('benhc'), isNull);
      expect(findExerciseByQuery('bench pres'), isNull);
    });

    test('#29 findExerciseByQuery rejects empty queries', () {
      expect(findExerciseByQuery(''), isNull);
      expect(findExerciseByQuery('   '), isNull);
    });

    test('#30 findUnclassified deduplicates normalized names', () {
      expect(
        findUnclassified(['Unknown A', 'Unknown A', 'Unknown B']),
        equals(<String>{'unknown a', 'unknown b'}),
      );
    });

    test('#31 isValidQuery reflects exact lookup validity', () {
      expect(isValidQuery('bench'), isTrue);
      expect(isValidQuery('xyz'), isFalse);
    });

    test('#52b findExerciseByQuery stays name/alias only (no equipment)', () {
      expect(findExerciseByQuery('barbell'), isNull,
          reason: 'Equipment names are not valid exact-match queries');
      expect(findExerciseByQuery('bodyweight'), isNull,
          reason: 'Equipment names are not valid exact-match queries');
    });

    test('#32 cached lookup is stable across repeated calls', () {
      final first = findExerciseByQuery('bench');
      final second = findExerciseByQuery('bench');
      expect(first, isNotNull);
      expect(second, same(first));
    });
  });
}
