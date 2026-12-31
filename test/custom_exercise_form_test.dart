import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_exercise_form.dart';
import 'package:territory_app/exercise.dart';

void main() {
  Widget host({
    Exercise? initialExercise,
    String? Function(String)? validateName,
    Future<void> Function(String, MuscleGroup, Equipment)? onSave,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => CustomExerciseForm(
                  initialExercise: initialExercise,
                  validateName: validateName ??
                      (name) => name.trim().isEmpty ? 'Enter an exercise name.' : null,
                  onSave: onSave ?? (_, __, ___) async {},
                ),
              ),
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester, Widget app) async {
    await tester.pumpWidget(app);
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, Key key, String label) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('empty name and missing dropdown values show validation', (tester) async {
    await open(tester, host());
    await tester.ensureVisible(find.byKey(const Key('custom-exercise-save')));
    await tester.tap(find.byKey(const Key('custom-exercise-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an exercise name.'), findsOneWidget);
    expect(find.text('Choose a primary muscle.'), findsOneWidget);
    expect(find.text('Choose equipment.'), findsOneWidget);
  });

  testWidgets('successful save passes trimmed values and closes the form', (tester) async {
    String? savedName;
    MuscleGroup? savedMuscle;
    Equipment? savedEquipment;
    await open(tester, host(onSave: (name, muscle, equipment) async {
      savedName = name;
      savedMuscle = muscle;
      savedEquipment = equipment;
    }));
    await tester.enterText(find.byKey(const Key('custom-exercise-name')), '  My Lift  ');
    await choose(tester, const Key('custom-exercise-muscle'), 'Back');
    await choose(tester, const Key('custom-exercise-equipment'), 'Band');
    await tester.ensureVisible(find.byKey(const Key('custom-exercise-save')));
    await tester.tap(find.byKey(const Key('custom-exercise-save')));
    await tester.pumpAndSettle();
    expect(savedName, 'My Lift');
    expect(savedMuscle, MuscleGroup.back);
    expect(savedEquipment, Equipment.band);
    expect(find.text('Create custom exercise'), findsNothing);
  });

  testWidgets('storage failure keeps the form and entered values', (tester) async {
    await open(tester, host(onSave: (_, __, ___) async {
      throw StateError('disk unavailable');
    }));
    await tester.enterText(find.byKey(const Key('custom-exercise-name')), 'Keep My Entry');
    await choose(tester, const Key('custom-exercise-muscle'), 'Chest');
    await choose(tester, const Key('custom-exercise-equipment'), 'Barbell');
    await tester.ensureVisible(find.byKey(const Key('custom-exercise-save')));
    await tester.tap(find.byKey(const Key('custom-exercise-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('custom-exercise-save-error')), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('custom-exercise-name')))
          .controller!.text,
      'Keep My Entry',
    );
    expect(find.text('Create custom exercise'), findsOneWidget);
  });

  testWidgets('edit form preloads existing values', (tester) async {
    final exercise = Exercise.custom(
      id: 'custom_edit_form',
      name: 'Existing Lift',
      primaryMuscle: MuscleGroup.back,
      equipment: Equipment.band,
      aliases: const ['old alias'],
    );
    await open(tester, host(initialExercise: exercise));
    expect(find.text('Edit custom exercise'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('custom-exercise-name')))
          .controller!.text,
      'Existing Lift',
    );
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Band'), findsOneWidget);
  });
}
