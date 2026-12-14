import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_exercise_store.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/strength_screen.dart';

void main() {
  late Directory storageDirectory;

  CustomExerciseStore storeFor(String userId) => CustomExerciseStore(
        userId: userId,
        storageDirectoryProvider: () async => storageDirectory,
      );

  Widget editor() => MaterialApp(
        home: WorkoutEditorScreen(
          others: const [],
          customExerciseStoreFactory: storeFor,
        ),
      );

  Future<void> settleStorageIo(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    // Flush the async store-load continuation before checking scheduled frames.
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester tester) async {
    final exerciseField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.readOnly,
    );
    await tester.tap(exerciseField.first);
    await settleStorageIo(tester);
    expect(find.byKey(const Key('add-custom-exercise')), findsOneWidget);
  }

  Future<void> search(WidgetTester tester, String value) async {
    await tester.enterText(find.byKey(const Key('exercise-search-field')), value);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, Key key, String label) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  setUp(() async {
    CustomExerciseStore.resetForTest();
    storageDirectory = await Directory.systemTemp.createTemp('strength_screen_custom_');
  });

  tearDown(() async {
    CustomExerciseStore.resetForTest();
    if (await storageDirectory.exists()) {
      await storageDirectory.delete(recursive: true);
    }
  });

  testWidgets('13. picker refreshes immediately after custom exercise creation',
      (tester) async {
    await tester.pumpWidget(editor());
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.tap(find.byKey(const Key('add-custom-exercise')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-exercise-name')), 'My New Lift');
    await choose(tester, const Key('custom-exercise-muscle'), 'Chest');
    await choose(tester, const Key('custom-exercise-equipment'), 'Dumbbell');
    await tester.ensureVisible(find.byKey(const Key('custom-exercise-save')));
    await tester.tap(find.byKey(const Key('custom-exercise-save')));
    await settleStorageIo(tester);

    await search(tester, 'My New Lift');
    expect(find.text('My New Lift'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(await storeFor('local').load(), hasLength(1));
  });

  testWidgets('editing a custom exercise refreshes the picker and preserves its ID',
      (tester) async {
    final store = storeFor('local');
    await store.add(Exercise.custom(
      id: 'custom_edit_me',
      name: 'Original Lift',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: const [MuscleGroup.biceps],
      equipment: Equipment.band,
      aliases: const ['original alias'],
    ));
    await tester.pumpWidget(editor());
    await tester.pumpAndSettle();
    await openPicker(tester);
    await search(tester, 'Original Lift');
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-exercise-name')), 'Renamed Lift');
    await tester.ensureVisible(find.byKey(const Key('custom-exercise-save')));
    await tester.tap(find.byKey(const Key('custom-exercise-save')));
    await settleStorageIo(tester);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await search(tester, 'Renamed Lift');
    expect(find.text('Renamed Lift'), findsOneWidget);
    expect(find.text('Original Lift'), findsNothing);
    final saved = (await store.load()).single;
    expect(saved.id, 'custom_edit_me');
    expect(saved.secondaryMuscles, [MuscleGroup.biceps]);
    expect(saved.aliases, ['original alias']);
  });

  testWidgets('delete requires confirmation and refreshes only after confirmation',
      (tester) async {
    final store = storeFor('local');
    await store.add(Exercise.custom(
      id: 'custom_delete_me',
      name: 'Delete Me Lift',
      primaryMuscle: MuscleGroup.quads,
      equipment: Equipment.machine,
    ));
    await tester.pumpWidget(editor());
    await tester.pumpAndSettle();
    await openPicker(tester);
    await search(tester, 'Delete Me Lift');

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Me Lift'), findsOneWidget);
    expect(await store.load(), hasLength(1));

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settleStorageIo(tester);
    expect(find.text('Delete Me Lift'), findsNothing);
    expect(await store.load(), isEmpty);
  });

  testWidgets('selecting a custom exercise returns its name to the workout editor',
      (tester) async {
    await storeFor('local').add(Exercise.custom(
      id: 'custom_select_me',
      name: 'Selected Custom Lift',
      primaryMuscle: MuscleGroup.glutes,
      equipment: Equipment.bodyweight,
    ));
    await tester.pumpWidget(editor());
    await tester.pumpAndSettle();
    await openPicker(tester);
    await search(tester, 'Selected Custom Lift');
    await tester.tap(find.byKey(const ValueKey('exercise-custom_select_me')));
    await tester.pumpAndSettle();

    final exerciseField = tester.widget<TextField>(find.byWidgetPredicate(
      (widget) => widget is TextField && widget.readOnly,
    ).first);
    expect(exerciseField.controller?.text, 'Selected Custom Lift');
  });
}
