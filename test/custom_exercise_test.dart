import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_exercise_store.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_catalogue.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/workout_store.dart';

void main() {
  late Directory tempDirectory;
  late CustomExerciseStore store;

  Exercise sampleExercise({
    String id = 'custom_1_my_lift',
    String name = 'My Lift',
  }) =>
      Exercise.custom(
        id: id,
        name: name,
        primaryMuscle: MuscleGroup.back,
        secondaryMuscles: const [MuscleGroup.biceps],
        equipment: Equipment.band,
        aliases: const ['band lift', 'my row'],
      );

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('custom_exercise_test_');
    CustomExerciseStore.resetForTest();
    store = CustomExerciseStore(
      userId: 'userA',
      storageDirectoryProvider: () async => tempDirectory,
    );
  });

  tearDown(() async {
    CustomExerciseStore.resetForTest();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  Future<List<File>> findBackups() async {
    final userDirectory =
        Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
    if (!await userDirectory.exists()) return <File>[];
    final entities = await userDirectory.list().toList();
    return entities
        .whereType<File>()
        .where((candidate) =>
            candidate.path.contains('.corrupt.') &&
            candidate.path.endsWith('.bak'))
        .toList();
  }

  group('custom exercise store', () {
    test('#19 add, load, and remove lifecycle', () async {
      await store.add(sampleExercise());
      expect((await store.load()).map((e) => e.id), ['custom_1_my_lift']);

      await store.remove('custom_1_my_lift');
      expect(await store.load(), isEmpty);
    });

    test('#20 JSON round-trip preserves every field and custom status', () async {
      final exercise = sampleExercise();
      await store.add(exercise);

      final loaded = (await store.load()).single;
      expect(loaded.id, exercise.id);
      expect(loaded.name, exercise.name);
      expect(loaded.primaryMuscle, exercise.primaryMuscle);
      expect(loaded.secondaryMuscles, exercise.secondaryMuscles);
      expect(loaded.equipment, exercise.equipment);
      expect(loaded.aliases, exercise.aliases);
      expect(loaded.isCustom, isTrue);
    });

    test('#21 generated IDs differ for repeated same-name calls', () async {
      final first = await store.generateId('Band Pull Apart');
      final second = await store.generateId('Band Pull Apart');

      expect(first, startsWith('custom_'));
      expect(second, startsWith('custom_'));
      expect(first, isNot(second));
      expect(first, endsWith('band_pull_apart'));
      expect(second, endsWith('band_pull_apart'));
    });

    test('#22 stores are isolated by user ID', () async {
      await store.add(sampleExercise());
      final otherUserStore = CustomExerciseStore(
        userId: 'userB',
        storageDirectoryProvider: () async => tempDirectory,
      );

      expect(await otherUserStore.load(), isEmpty);
      expect((await store.load()).length, 1);
    });

    test('#23a malformed exercise structure is backed up', () async {
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');
      const damaged = '{"exercises": "not a list"}';
      await file.writeAsString(damaged);

      expect(await store.load(), isEmpty);
      expect(await file.exists(), isFalse);
      final backups = await findBackups();
      expect(backups, hasLength(1));
      expect(await backups.single.readAsString(), damaged);
    });

    test('#49 corrupt JSON is backed up before load returns empty', () async {
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');
      const damaged = '{invalid';
      await file.writeAsString(damaged);

      expect(await store.load(), isEmpty);
      final backups = await findBackups();
      expect(backups, hasLength(1));
      expect(await backups.single.readAsString(), damaged);
    });

    test('#50 add after corrupt load preserves backup and writes valid data',
        () async {
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');
      const damaged = '{invalid';
      await file.writeAsString(damaged);

      await store.load();
      await store.add(sampleExercise(id: 'custom_test_x', name: 'Test'));

      final backups = await findBackups();
      expect(backups, hasLength(1));
      expect(await backups.single.readAsString(), damaged);
      expect(await store.load(), hasLength(1));
      expect(await file.exists(), isTrue);
    });

    test('#51 repeated corrupt loads allocate unique backup names', () async {
      CustomExerciseStore.useBackupTimestampForTest(123456789);
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');

      await file.writeAsString('{invalid1');
      await store.load();
      await file.writeAsString('{invalid2');
      await store.load();

      final backups = await findBackups();
      expect(backups, hasLength(2));
      expect(backups.map((backup) => backup.path).toSet(), hasLength(2));
      final contents = <String>{};
      for (final backup in backups) {
        contents.add(await backup.readAsString());
      }
      expect(contents, {'{invalid1', '{invalid2'});
    });

    test('#23b duplicate IDs are rejected', () async {
      await store.add(sampleExercise());
      await expectLater(
        store.add(sampleExercise(name: 'Another Name')),
        throwsA(isA<ArgumentError>()),
      );
      expect((await store.load()).length, 1);
    });

    test('custom factory collections are unmodifiable', () {
      final exercise = sampleExercise();
      expect(
        () => exercise.aliases.add('another alias'),
        throwsUnsupportedError,
      );
      expect(
        () => exercise.secondaryMuscles.add(MuscleGroup.chest),
        throwsUnsupportedError,
      );
    });

    test('unknown enum values safely fall back', () {
      final exercise = Exercise.fromJson({
        'id': 'custom_future',
        'name': 'Future Exercise',
        'primaryMuscle': 'newMuscleInFuture',
        'secondaryMuscles': ['notYetKnown'],
        'equipment': 'newEquipmentInFuture',
        'aliases': <String>[],
      });

      expect(exercise.primaryMuscle, MuscleGroup.fullBody);
      expect(exercise.secondaryMuscles, [MuscleGroup.fullBody]);
      expect(exercise.equipment, Equipment.other);
      expect(exercise.isCustom, isTrue);
    });

    test('store load forces isCustom true even if JSON says false', () async {
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');
      await file.writeAsString(jsonEncode({
        'version': 1,
        'exercises': [
          {
            ...sampleExercise().toJson(),
            'isCustom': false,
          },
        ],
      }));

      expect((await store.load()).single.isCustom, isTrue);
    });

    test('2a custom duplicate names are rejected case-insensitively', () async {
      final custom = sampleExercise(name: 'My Custom Row');
      expect(
        validateCustomExerciseName('  MY   CUSTOM ROW ', [custom]),
        'An exercise with this name already exists.',
      );
    });

    test('2b built-in exact names are rejected', () {
      final builtin = kBuiltinExercises.first;
      expect(
        validateCustomExerciseName(builtin.name, []),
        'This name matches a built-in exercise or alias.',
      );
    });

    test('2c built-in aliases are rejected using a real catalogue alias', () {
      final aliasEntry = kBuiltinExercises.firstWhere(
        (exercise) => exercise.aliases.any((alias) => alias.trim().isNotEmpty),
        orElse: () => throw StateError(
          'No built-in exercise has a non-empty alias; review this test assumption.',
        ),
      );
      final alias = aliasEntry.aliases.firstWhere((value) => value.trim().isNotEmpty);
      expect(alias.trim(), isNotEmpty);
      expect(
        validateCustomExerciseName(alias, []),
        'This name matches a built-in exercise or alias.',
      );
    });

    test('2d editing own name is allowed but built-in collisions are not', () {
      final custom = sampleExercise(id: 'custom_edit', name: 'My Row');
      expect(
        validateCustomExerciseName(' my   row ', [custom], excludeId: custom.id),
        isNull,
      );
      final builtinAlias = kBuiltinExercises
          .firstWhere((exercise) => exercise.aliases.any((a) => a.trim().isNotEmpty))
          .aliases
          .firstWhere((alias) => alias.trim().isNotEmpty);
      expect(
        validateCustomExerciseName(builtinAlias, [custom], excludeId: custom.id),
        'This name matches a built-in exercise or alias.',
      );
    });

    test('empty custom names are rejected', () {
      expect(validateCustomExerciseName('  \n ', []), 'Enter an exercise name.');
    });

    test('update replaces a custom exercise and preserves its ID and metadata', () async {
      final original = sampleExercise(id: 'custom_stable', name: 'Old Name');
      await store.add(original);
      await store.update(Exercise.custom(
        id: original.id,
        name: 'New Name',
        primaryMuscle: MuscleGroup.chest,
        secondaryMuscles: original.secondaryMuscles,
        equipment: Equipment.dumbbell,
        aliases: original.aliases,
      ));
      final updated = (await store.load()).single;
      expect(updated.id, original.id);
      expect(updated.name, 'New Name');
      expect(updated.primaryMuscle, MuscleGroup.chest);
      expect(updated.equipment, Equipment.dumbbell);
      expect(updated.secondaryMuscles, original.secondaryMuscles);
      expect(updated.aliases, original.aliases);
      expect(updated.isCustom, isTrue);
    });

    test('update rejects built-in exercises', () async {
      await expectLater(
        store.update(kBuiltinExercises.first),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('update rejects an unknown custom ID', () async {
      await expectLater(
        store.update(sampleExercise(id: 'missing')),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('concurrent writes from store instances for one user are serialized', () async {
      final secondStore = CustomExerciseStore(
        userId: 'userA',
        storageDirectoryProvider: () async => tempDirectory,
      );
      await Future.wait([
        store.add(sampleExercise(id: 'custom_a', name: 'Lift A')),
        secondStore.add(sampleExercise(id: 'custom_b', name: 'Lift B')),
      ]);
      expect((await store.load()).map((exercise) => exercise.id).toSet(),
          {'custom_a', 'custom_b'});
      final files = await (await Directory(
        '${tempDirectory.path}/${Uri.encodeComponent('userA')}',
      ).list().toList()).whereType<File>().toList();
      expect(files.where((file) => file.path.contains('.tmp.')), isEmpty);
    });

    test('storage directory injection isolates separate roots', () async {
      final otherRoot = await Directory.systemTemp.createTemp('custom_exercise_other_');
      try {
        final other = CustomExerciseStore(
          userId: 'userA',
          storageDirectoryProvider: () async => otherRoot,
        );
        await store.add(sampleExercise());
        expect(await other.load(), isEmpty);
      } finally {
        await otherRoot.delete(recursive: true);
      }
    });

    test('custom exercise survives a fresh store instance', () async {
      await store.add(sampleExercise(id: 'custom_restart', name: 'Restart Lift'));
      final reopenedStore = CustomExerciseStore(
        userId: 'userA',
        storageDirectoryProvider: () async => tempDirectory,
      );
      final reopened = await reopenedStore.load();
      expect(reopened.single.id, 'custom_restart');
      expect(reopened.single.name, 'Restart Lift');
    });

    test('delete then recreate with the same name succeeds', () async {
      await store.add(sampleExercise(id: 'custom_first', name: 'Repeatable Lift'));
      await store.remove('custom_first');
      await store.add(sampleExercise(id: 'custom_second', name: 'Repeatable Lift'));
      final exercises = await store.load();
      expect(exercises, hasLength(1));
      expect(exercises.single.id, 'custom_second');
    });

    test('15. deleting a custom exercise does not modify any workout history field',
        () async {
      final originalOwner = WorkoutStore.ownerProvider;
      final workoutRoot = await Directory.systemTemp.createTemp('workout_history_isolated_');
      final customRoot = await Directory.systemTemp.createTemp('custom_history_isolated_');
      WorkoutStore.useDirectoryForTest(workoutRoot);
      WorkoutStore.ownerProvider = () => 'test-user-history';
      try {
        await WorkoutStore.save(Workout(
          id: 'w1',
          started: DateTime.utc(2026, 1, 1, 10),
          ended: DateTime.utc(2026, 1, 1, 11),
          note: 'Preserve this note',
          exercises: [
            ExerciseEntry(name: 'Squat', sets: [
              StrengthSet(weightKg: 100, reps: 5, rpe: 8, warmup: false),
              StrengthSet(weightKg: 60, reps: 8, rpe: null, warmup: true),
            ]),
          ],
        ));
        final before = await WorkoutStore.loadAll();
        final historyStore = CustomExerciseStore(
          userId: 'test-user-history',
          storageDirectoryProvider: () async => customRoot,
        );
        await historyStore.add(Exercise.custom(
          id: 'custom_squat',
          name: 'Squat',
          primaryMuscle: MuscleGroup.quads,
          equipment: Equipment.barbell,
        ));
        await historyStore.remove('custom_squat');
        final after = await WorkoutStore.loadAll();

        expect(after.length, before.length);
        for (var i = 0; i < before.length; i++) {
          final b = before[i];
          final a = after[i];
          expect(a.id, b.id);
          expect(a.started, b.started);
          expect(a.ended, b.ended);
          expect(a.note, b.note);
          expect(a.exercises.length, b.exercises.length);
          for (var j = 0; j < b.exercises.length; j++) {
            final be = b.exercises[j];
            final ae = a.exercises[j];
            expect(ae.name, be.name);
            expect(ae.sets.length, be.sets.length);
            for (var k = 0; k < be.sets.length; k++) {
              final bs = be.sets[k];
              final as_ = ae.sets[k];
              expect(as_.weightKg, bs.weightKg);
              expect(as_.reps, bs.reps);
              expect(as_.rpe, bs.rpe);
              expect(as_.warmup, bs.warmup);
            }
          }
        }
      } finally {
        WorkoutStore.useDirectoryForTest(null);
        WorkoutStore.ownerProvider = originalOwner;
        await workoutRoot.delete(recursive: true);
        await customRoot.delete(recursive: true);
      }
    });

  });
}
