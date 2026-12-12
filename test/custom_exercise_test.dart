import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_exercise_store.dart';
import 'package:territory_app/exercise.dart';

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
    CustomExerciseStore.useDirectoryForTest(tempDirectory);
    store = CustomExerciseStore(userId: 'userA');
  });

  tearDown(() async {
    CustomExerciseStore.resetForTest();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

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
      final otherUserStore = CustomExerciseStore(userId: 'userB');

      expect(await otherUserStore.load(), isEmpty);
      expect((await store.load()).length, 1);
    });

    test('#23a corrupted JSON returns empty and remains on disk', () async {
      final userDirectory =
          Directory('${tempDirectory.path}/${Uri.encodeComponent('userA')}');
      await userDirectory.create(recursive: true);
      final file = File('${userDirectory.path}/custom_exercises.json');
      await file.writeAsString('{not valid json');

      expect(await store.load(), isEmpty);
      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), '{not valid json');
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
  });
}
