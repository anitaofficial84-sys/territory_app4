import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_catalogue.dart';
import 'package:territory_app/strength_models.dart';

void main() {
  group('exercise catalogue integrity', () {
    test('#13 all IDs unique', () {
      final duplicates = <String>{};
      final seen = <String>{};
      for (final exercise in kBuiltinExercises) {
        if (!seen.add(exercise.id)) duplicates.add(exercise.id);
      }
      expect(duplicates, isEmpty, reason: 'Duplicate IDs: $duplicates');
    });

    test('#13b display names unique after normalization', () {
      final names = <String>{};
      final dupes = <String>[];
      for (final e in kBuiltinExercises) {
        if (!names.add(normalizeExerciseName(e.name))) {
          dupes.add(e.id);
        }
      }
      expect(dupes, isEmpty, reason: 'Duplicate display names: $dupes');
    });

    test('#13c fundamental strength coverage is present', () {
      final ids = kBuiltinExercises.map((e) => e.id).toSet();
      expect(ids, containsAll(<String>[
        'bb_back_squat',
        'bb_front_squat',
        'bb_overhead_press',
        'bb_romanian_deadlift',
        'bb_hip_thrust',
        'bb_barbell_curl',
        'bb_upright_row',
        'db_lateral_raise',
        'db_shoulder_press',
      ]));
    });

    test('#13d key aliases present for top lifts', () {
      final required = <String, List<String>>{
        'bb_back_squat': ['squat', 'back squat'],
        'bb_bench_press': ['bench press', 'bp', 'flat bench'],
        'bb_deadlift': ['deadlift'],
        'bb_romanian_deadlift': ['rdl', 'romanian deadlift'],
        'bb_overhead_press': ['ohp', 'overhead press'],
        'bw_push_up': ['push up', 'pushup'],
        'db_farmer_carry': ['farmer carry'],
      };
      for (final entry in required.entries) {
        final exercise = kBuiltinExercises.firstWhere((e) => e.id == entry.key);
        final normalized = exercise.aliases.map(normalizeExerciseName).toSet();
        for (final alias in entry.value) {
          expect(normalized.contains(alias), isTrue,
              reason: '${entry.key} missing alias "$alias"');
        }
      }
    });

    test('#14 aliases globally unique after normalization', () {
      final aliases = <String, String>{};
      final duplicateAliases = <String>[];
      final displayNames = <String, String>{
        for (final exercise in kBuiltinExercises)
          normalizeExerciseName(exercise.name): exercise.id,
      };
      for (final exercise in kBuiltinExercises) {
        for (final rawAlias in exercise.aliases) {
          final alias = normalizeExerciseName(rawAlias);
          final previous = aliases[alias];
          if (previous != null) {
            duplicateAliases.add('$alias: $previous / ' + exercise.id);
          } else {
            aliases[alias] = exercise.id;
          }
          final nameOwner = displayNames[alias];
          if (nameOwner != null && nameOwner != exercise.id) {
            duplicateAliases.add('$alias alias for ' + exercise.id + ' collides with ' + nameOwner);
          }
        }
      }
      expect(duplicateAliases, isEmpty,
          reason: 'Ambiguous normalized aliases: $duplicateAliases');
    });

    test('#14b no redundant aliases matching own display name', () {
      final redundant = <String>[];
      for (final e in kBuiltinExercises) {
        final ownName = normalizeExerciseName(e.name);
        for (final alias in e.aliases) {
          if (normalizeExerciseName(alias) == ownName) {
            redundant.add('${e.id}: "$alias"');
          }
        }
      }
      expect(redundant, isEmpty, reason: 'Redundant aliases: $redundant');
    });

    test('#15 all builtin IDs use a valid equipment prefix', () {
      final validId = RegExp(r'^(bb|db|mach|cab|bw|kb|band|oth)_');
      final invalidIds = kBuiltinExercises
          .where((exercise) => !validId.hasMatch(exercise.id))
          .map((exercise) => exercise.id)
          .toList();
      expect(invalidIds, isEmpty, reason: 'Invalid prefixes: $invalidIds');
    });

    test('catalogue contains exactly 140 built-in exercises', () {
      expect(kBuiltinExercises, hasLength(140));
    });

    test('every primary muscle group is represented', () {
      for (final muscle in MuscleGroup.values) {
        expect(
          kBuiltinExercises.any((exercise) => exercise.primaryMuscle == muscle),
          isTrue,
          reason: 'No built-in exercise has primary muscle $muscle',
        );
      }
    });

    test('every equipment category is represented', () {
      for (final equipment in Equipment.values) {
        expect(
          kBuiltinExercises.any((exercise) => exercise.equipment == equipment),
          isTrue,
          reason: 'No built-in exercise uses equipment $equipment',
        );
      }
    });

    test('catalogue version is 1', () {
      expect(kCatalogueVersion, 1);
    });
  });
}
