import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_exercise_store.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/strength_screen.dart';

class _MemoryCustomExerciseStore extends CustomExerciseStore {
  _MemoryCustomExerciseStore() : super(userId: 'local');

  final List<Exercise> _items = [];
  int _nextId = 0;

  @override
  Future<List<Exercise>> load() async => List<Exercise>.of(_items);

  @override
  Future<void> add(Exercise exercise) async {
    if (_items.any((item) => item.id == exercise.id)) {
      throw ArgumentError('Exercise ID already exists: ${exercise.id}');
    }
    _items.add(exercise);
  }

  @override
  Future<void> update(Exercise exercise) async {
    if (!exercise.isCustom) throw ArgumentError('Only custom exercises can be updated.');
    final index = _items.indexWhere((item) => item.id == exercise.id);
    if (index < 0) throw ArgumentError('Custom exercise does not exist: ${exercise.id}');
    _items[index] = exercise;
  }

  @override
  Future<void> remove(String exerciseId) async {
    _items.removeWhere((item) => item.id == exerciseId);
  }

  @override
  Future<String> generateId(String name) async {
    _nextId++;
    return 'custom_widget_$_nextId';
  }
}

void main() {
  late _MemoryCustomExerciseStore memoryStore;

  CustomExerciseStore storeFor(String userId) => memoryStore;

  Widget editor() => MaterialApp(
        home: WorkoutEditorScreen(
          others: const [],
          customExerciseStoreFactory: storeFor,
        ),
      );

  Future<void> openPicker(WidgetTester tester) async {
    final exerciseField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.readOnly,
    );
    await tester.tap(exerciseField.first);
    await tester.pump();
    await tester.pumpAndSettle();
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

  setUp(() {
    memoryStore = _MemoryCustomExerciseStore();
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
    await tester.pumpAndSettle();

    await search(tester, 'My New Lift');
    expect(find.byKey(const ValueKey('exercise-custom_widget_1')), findsOneWidget);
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
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await search(tester, 'Renamed Lift');
    expect(find.byKey(const ValueKey('exercise-custom_edit_me')), findsOneWidget);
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
    expect(find.byKey(const ValueKey('exercise-custom_delete_me')), findsOneWidget);
    expect(await store.load(), hasLength(1));

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exercise-custom_delete_me')), findsNothing);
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
