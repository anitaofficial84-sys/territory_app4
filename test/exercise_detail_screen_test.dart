import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/exercise_catalogue.dart';
import 'package:territory_app/exercise_detail_screen.dart';
import 'package:territory_app/workout_player/player_exercise_selection_screen.dart';

void main() {
  testWidgets('built-in exercise details show catalogue fields and matching guide',
      (tester) async {
    final exercise = kBuiltinExercises.firstWhere((item) => item.id == 'bw_push_up');
    await tester.pumpWidget(MaterialApp(
      home: ExerciseDetailScreen(exercise: exercise),
    ));

    expect(find.text('Push-Up'), findsOneWidget);
    expect(find.text('Primary muscle'), findsOneWidget);
    expect(find.text('Equipment'), findsOneWidget);
    expect(find.text('Illustrated form guide'), findsOneWidget);
  });

  testWidgets('custom exercise details show its metadata and honest guide status',
      (tester) async {
    final exercise = Exercise.custom(
      id: 'custom_detail_test',
      name: 'My Band Row',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: const <MuscleGroup>[MuscleGroup.biceps],
      equipment: Equipment.band,
      aliases: const <String>['band row'],
    );
    await tester.pumpWidget(MaterialApp(
      home: ExerciseDetailScreen(exercise: exercise),
    ));

    expect(find.text('My Band Row'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Band'), findsOneWidget);
    expect(find.text('Biceps'), findsOneWidget);
    expect(find.text('band row'), findsOneWidget);
    expect(find.textContaining('not available for this exercise yet'),
        findsOneWidget);
    expect(find.text('Illustrated form guide'), findsNothing);
  });

  testWidgets('Workout Player opens details without changing selection',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: PlayerExerciseSelectionScreen(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Exercise details').first);
    await tester.pumpAndSettle();

    expect(find.text('Exercise details'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
  });
}
