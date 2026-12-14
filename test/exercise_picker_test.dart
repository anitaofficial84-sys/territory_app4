import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_picker.dart';

void main() {
  Widget host({
    ValueChanged<Exercise>? onSelected,
    List<Exercise> customExercises = const [],
    Future<void> Function()? onAddCustom,
    Future<void> Function(Exercise)? onEditCustom,
    Future<void> Function(Exercise)? onDeleteCustom,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 700,
          child: ExercisePicker(
            onSelected: onSelected ?? (_) {},
            customExercises: customExercises,
            onAddCustom: onAddCustom,
            onEditCustom: onEditCustom,
            onDeleteCustom: onDeleteCustom,
          ),
        ),
      ),
    );
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byKey(const Key('exercise-search-field')), query);
    await tester.pumpAndSettle();
  }

  testWidgets('#33 opens with an empty search state', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exercise-search-field')), findsOneWidget);
    expect(find.text('Search by exercise name, alias or equipment.'), findsOneWidget);
  });

  testWidgets('#34 bench resolves Barbell Bench Press', (tester) async {
    await tester.pumpWidget(host());
    await search(tester, 'bench');
    expect(find.text('Barbell Bench Press'), findsOneWidget);
  });

  testWidgets('#35 unknown query shows empty result message', (tester) async {
    await tester.pumpWidget(host());
    await search(tester, 'xyz');
    expect(
      find.text('No exercise found. Try a different spelling.'),
      findsOneWidget,
    );
  });

  testWidgets('#36 selecting a row returns the matching exercise', (tester) async {
    Exercise? selected;
    await tester.pumpWidget(host(onSelected: (exercise) => selected = exercise));
    await search(tester, 'bench');
    await tester.tap(find.byKey(const Key('exercise-bb_bench_press')));
    expect(selected?.id, 'bb_bench_press');
  });

  testWidgets('#37 custom exercise is shown with Custom badge', (tester) async {
    final custom = Exercise.custom(
      id: 'custom_test_push',
      name: 'My Custom Push',
      primaryMuscle: MuscleGroup.chest,
      equipment: Equipment.bodyweight,
    );
    await tester.pumpWidget(host(customExercises: [custom]));
    await search(tester, 'custom push');
    expect(find.text('My Custom Push'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
  });

  testWidgets('#38 matching results show muscle group section headers', (tester) async {
    await tester.pumpWidget(host());
    await search(tester, 'press');
    expect(find.text('Chest'), findsWidgets);

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('muscle-header-shoulders')),
      find.byKey(const Key('exercise_picker_list')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('muscle-header-shoulders')), findsOneWidget);
  });

  testWidgets('#39 substring search shows multiple press variants', (tester) async {
    await tester.pumpWidget(host());
    await search(tester, 'press');
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Dumbbell Flat Bench Press'), findsOneWidget);
    expect(find.text('Machine Chest Press'), findsOneWidget);
  });

  testWidgets('#40 exact alias match is placed in the Best match section', (tester) async {
    await tester.pumpWidget(host());
    await search(tester, 'bench press');
    expect(find.text('Best match'), findsOneWidget);
    final bestMatchTop = tester.getTopLeft(find.text('Best match')).dy;
    final exactTop = tester.getTopLeft(find.byKey(const Key('exercise-bb_bench_press'))).dy;
    expect(exactTop, greaterThan(bestMatchTop));
  });

  testWidgets('#41 renders All + 12 muscle filter chips', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('filter-all')), findsOneWidget);
    expect(MuscleGroup.values, hasLength(12));
    for (final muscle in MuscleGroup.values) {
      expect(
        find.byKey(ValueKey('filter-${muscle.name}')),
        findsOneWidget,
        reason: 'Missing filter chip for ${muscle.name}',
      );
    }
  });

  testWidgets('#42 chest filter + empty search shows chest exercises', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-chest')));
    await tester.pumpAndSettle();

    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Conventional Deadlift'), findsNothing);
  });

  testWidgets('#43 filter + search combines correctly', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-chest')));
    await tester.pumpAndSettle();
    await search(tester, 'bench');

    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Conventional Deadlift'), findsNothing);
  });

  testWidgets('#52 equipment-only search matches built-in and custom exercises',
      (tester) async {
    final custom = Exercise.custom(
      id: 'custom_barbell_lift',
      name: 'My Custom Lift',
      primaryMuscle: MuscleGroup.back,
      equipment: Equipment.barbell,
    );
    await tester.pumpWidget(host(customExercises: [custom]));
    await search(tester, 'barbell');

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('exercise-bb_deadlift')),
      find.byKey(const Key('exercise_picker_list')),
      const Offset(0, -300),
    );
    expect(find.text('Conventional Deadlift'), findsOneWidget);
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('exercise-custom_barbell_lift')),
      find.byKey(const Key('exercise_picker_list')),
      const Offset(0, -300),
    );
    expect(find.text('My Custom Lift'), findsOneWidget);
  });

  testWidgets('#53 equipment search respects muscle filter', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-chest')));
    await tester.pumpAndSettle();
    await search(tester, 'barbell');

    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Conventional Deadlift'), findsNothing);
  });

  testWidgets('#44 tapping All resets to instruction state', (tester) async {
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-chest')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('filter-all')));
    await tester.pumpAndSettle();

    expect(
      find.text('Search by exercise name, alias or equipment.'),
      findsOneWidget,
    );
  });


  testWidgets('#55 empty result message remains focused when no match exists',
      (tester) async {
    await tester.pumpWidget(host(onAddCustom: () async {}));
    await tester.pumpAndSettle();
    await search(tester, 'xyznotexist');

    expect(
      find.text('No exercise found. Try a different spelling.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('add-custom-exercise')), findsOneWidget);
  });

  testWidgets('Add custom action is visible with an empty query', (tester) async {
    var adds = 0;
    await tester.pumpWidget(host(onAddCustom: () async { adds++; }));
    await tester.pumpAndSettle();
    expect(find.text('Search by exercise name, alias or equipment.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-custom-exercise')));
    expect(adds, 1);
  });

  testWidgets('custom rows expose edit and delete callbacks and retain highlight',
      (tester) async {
    final custom = Exercise.custom(
      id: 'custom_actions',
      name: 'My Action Exercise',
      primaryMuscle: MuscleGroup.back,
      equipment: Equipment.band,
    );
    Exercise? edited;
    Exercise? deleted;
    await tester.pumpWidget(host(
      customExercises: [custom],
      onEditCustom: (exercise) async { edited = exercise; },
      onDeleteCustom: (exercise) async { deleted = exercise; },
    ));
    await search(tester, 'My Action Exercise');
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    await tester.tap(find.byTooltip('Edit'));
    await tester.tap(find.byTooltip('Delete'));
    expect(edited?.id, custom.id);
    expect(deleted?.id, custom.id);
  });

  testWidgets('built-in rows never show custom edit or delete actions', (tester) async {
    await tester.pumpWidget(host(
      onEditCustom: (_) async {},
      onDeleteCustom: (_) async {},
    ));
    await search(tester, 'bench');
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byTooltip('Delete'), findsNothing);
  });
}
