import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise.dart';
import 'package:territory_app/workout_player/player_exercise_selection_screen.dart';
import 'package:territory_app/workout_player/session_controller.dart';

WorkoutSessionController? _captured;

Future<void> _launch(
  WidgetTester tester, {
  List<Exercise> customExercises = const <Exercise>[],
}) async {
  _captured = null;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(
        body: Center(
          child: ElevatedButton(
            key: const ValueKey('launcher_btn'),
            onPressed: () async {
              _captured = await Navigator.push<WorkoutSessionController>(
                ctx,
                MaterialPageRoute(
                  builder: (_) => PlayerExerciseSelectionScreen(
                    customExercises: customExercises,
                  ),
                ),
              );
            },
            child: const Text('LAUNCH'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('launcher_btn')));
  await tester.pumpAndSettle();
}

Finder _searchField() => find.byType(TextField).first;

void main() {
  group('SS1 — Rendering', () {
    testWidgets('renders search, chips, list, Start disabled',
        (tester) async {
      await _launch(tester);

      expect(find.text('Select Exercises'), findsOneWidget);
      expect(find.byType(TextField), findsWidgets);
      expect(find.byType(ChoiceChip), findsNWidgets(22));
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Chest'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);

      final startBtn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start'),
      );
      expect(startBtn.onPressed, isNull);
    });
  });

  group('SS2 — Search filter', () {
    testWidgets('search filters list to matching exercise', (tester) async {
      await _launch(tester);

      expect(find.text('Barbell Bench Press'), findsOneWidget);

      await tester.enterText(_searchField(), 'squat');
      await tester.pumpAndSettle();

      expect(find.text('Barbell Back Squat'), findsWidgets);
      expect(find.text('Barbell Bench Press'), findsNothing);
    });

    testWidgets('empty search result shows no rows', (tester) async {
      await _launch(tester);

      await tester.enterText(_searchField(), 'xyznotexist');
      await tester.pumpAndSettle();

      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('search is case insensitive', (tester) async {
      await _launch(tester);

      await tester.enterText(_searchField(), 'BENCH');
      await tester.pumpAndSettle();

      expect(find.text('Barbell Bench Press'), findsOneWidget);
    });

    testWidgets('clear search restores full list', (tester) async {
      await _launch(tester);

      await tester.enterText(_searchField(), 'squat');
      await tester.pumpAndSettle();
      expect(find.text('Barbell Bench Press'), findsNothing);

      await tester.enterText(_searchField(), '');
      await tester.pumpAndSettle();
      expect(find.text('Barbell Bench Press'), findsOneWidget);
    });
  });

  group('SS3 — Muscle filter', () {
    testWidgets('Chest filter shows only chest exercises', (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
      await tester.pumpAndSettle();

      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Conventional Deadlift'), findsNothing);
    });

    testWidgets('All filter restores full list', (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
      await tester.pumpAndSettle();
      expect(find.text('Conventional Deadlift'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();

      // Deadlift is off-screen in the full 140-item list — scroll to it
      await tester.dragUntilVisible(
        find.text('Conventional Deadlift'),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(find.text('Conventional Deadlift'), findsOneWidget);
    });

    testWidgets('filter combines with search', (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
      await tester.pumpAndSettle();
      await tester.enterText(_searchField(), 'bench');
      await tester.pumpAndSettle();

      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Conventional Deadlift'), findsNothing);
    });
  });

  group('SS4 — Selection', () {
    testWidgets('tap row expands config fields and enables Start',
        (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      expect(find.text('Reps'), findsWidgets);
      expect(find.text('Sets'), findsWidgets);
      expect(find.text('Rest (s)'), findsOneWidget);
      expect(find.text('Rest ex (s)'), findsOneWidget);

      expect(find.text('Start (1)'), findsOneWidget);
      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNotNull);
    });

    testWidgets('tap again deselects and disables Start', (tester) async {
      await _launch(tester);

      final row = find.widgetWithText(ListTile, 'Barbell Bench Press');
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      expect(find.text('Start'), findsOneWidget);
      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('selection order preserved across filter changes',
        (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      // Deadlift is off-screen — scroll to it before tapping
      await tester.dragUntilVisible(
        find.text('Conventional Deadlift'),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Conventional Deadlift'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();

      expect(find.text('Start (2)'), findsOneWidget);
    });
  });

  group('SS3b — Equipment filter', () {
    testWidgets('equipment filter shows only matching exercises',
        (tester) async {
      await _launch(tester);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.pumpAndSettle();
      expect(find.text('Dumbbell Flat Bench Press'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsNothing);
    });

    testWidgets('equipment filter combines with muscle filter',
        (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.pumpAndSettle();
      expect(find.text('Dumbbell Flat Bench Press'), findsOneWidget);
      expect(find.text('Barbell Back Squat'), findsNothing);
    });

    testWidgets('All equipment restores equipment results', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dumbbell'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'All equipment'));
      await tester.pumpAndSettle();
      expect(find.text('Barbell Bench Press'), findsOneWidget);
    });
  });

  group('SS5 — Duplicate prevention', () {
    testWidgets('same exercise cannot be selected twice', (tester) async {
      await _launch(tester);

      final row = find.widgetWithText(ListTile, 'Barbell Bench Press');
      await tester.tap(row);
      await tester.pumpAndSettle();

      final cb = tester.widget<Checkbox>(find.byType(Checkbox).first);
      expect(cb.value, isTrue);
      expect(find.text('Start (1)'), findsOneWidget);
    });
  });

  group('SS6 — Config validation', () {
    testWidgets('reps = 0 disables Start', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      final repsField = find.byType(TextField).at(1);
      await tester.enterText(repsField, '0');
      await tester.pumpAndSettle();

      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('reps blank disables Start', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(1), '');
      await tester.pumpAndSettle();

      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('reps non-numeric disables Start', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(1), 'abc');
      await tester.pumpAndSettle();

      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('sets = 0 disables Start', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(2), '0');
      await tester.pumpAndSettle();

      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('negative rest disables Start', (tester) async {
      await _launch(tester);
      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(3), '-1');
      await tester.pumpAndSettle();

      final btn = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Start (1)'),
      );
      expect(btn.onPressed, isNull);
    });
  });

  group('SS7 — Start creates controller and returns', () {
    testWidgets('valid selection + Start → controller returned via pop',
        (tester) async {
      await _launch(tester);

      await tester.tap(find.widgetWithText(ListTile, 'Barbell Bench Press'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start (1)'));
      await tester.pumpAndSettle();

      expect(_captured, isNotNull);
      expect(_captured!.session.exercises.length, 1);
      expect(_captured!.session.exercises.first.displayName,
          'Barbell Bench Press');
      expect(_captured!.session.status.name, 'active');

      _captured!.dispose();
    });
  });

  group('SS8 — Custom exercise integration', () {
    final custom = Exercise.custom(
      id: 'custom_user_band_row',
      name: 'User Band Row',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: const <MuscleGroup>[MuscleGroup.biceps],
      equipment: Equipment.band,
      aliases: const <String>['band row'],
    );

    testWidgets('custom exercises appear and participate in search',
        (tester) async {
      await _launch(tester, customExercises: <Exercise>[custom]);
      await tester.enterText(_searchField(), 'User Band Row');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'User Band Row'), findsOneWidget);
      await tester.enterText(_searchField(), 'band row');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'User Band Row'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsNothing);
    });

    testWidgets('custom exercises participate in muscle and equipment filters',
        (tester) async {
      await _launch(tester, customExercises: <Exercise>[custom]);
      await tester.enterText(_searchField(), 'User Band Row');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Back'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Band'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Band'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'User Band Row'), findsOneWidget);
      expect(find.text('Barbell Back Squat'), findsNothing);
    });

    testWidgets('selected custom exercise starts with its stable ID',
        (tester) async {
      await _launch(tester, customExercises: <Exercise>[custom]);
      await tester.enterText(_searchField(), 'User Band Row');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'User Band Row'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start (1)'));
      await tester.pumpAndSettle();

      expect(_captured, isNotNull);
      expect(_captured!.session.exercises.single.exerciseId,
          'custom_user_band_row');
      expect(_captured!.session.exercises.single.displayName, 'User Band Row');
      _captured!.dispose();
    });

    testWidgets('secondary muscle assignments match the muscle filter',
        (tester) async {
      await _launch(tester, customExercises: <Exercise>[custom]);
      await tester.enterText(_searchField(), 'User Band Row');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Biceps'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Biceps'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'User Band Row'), findsOneWidget);
    });
  });
}
