import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_picker.dart';

void main() {
  Widget host({
    ValueChanged<Exercise>? onSelected,
    List<Exercise> customExercises = const [],
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 700,
          child: ExercisePicker(
            onSelected: onSelected ?? (_) {},
            customExercises: customExercises,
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
      find.text('No exercise found. Try different spelling or add custom exercise.'),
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

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('muscle-header-shoulders')),
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('exercise_picker_list')),
        matching: find.byType(Scrollable),
      ),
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
}
