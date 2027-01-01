import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/player_widgets/summary_view.dart';
import 'package:territory_app/workout_player/player_screen.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';
import 'package:territory_app/workout_store.dart';
import 'package:territory_app/strength_models.dart';

Future<void> _pumpUntilSaveSettles(
  WidgetTester tester,
  WorkoutSessionController controller,
) async {
  await tester.pump();
  // Save callbacks in these widget tests are deterministic Futures; pump the
  // fake-async microtask queue instead of waiting on real filesystem I/O.
  await tester.pump();
  await tester.pump();
  expect(controller.saveState, isNot(SaveState.saving));
}

class _FixedIdGenerator implements SessionIdGenerator {
  @override
  String generate(DateTime now) => 'session_summary_test';
}

void main() {
  late Directory tempDir;
  final controllers = <WorkoutSessionController>[];
  final savedWorkouts = <Workout>[];

  Future<void> saveWorkout(Workout workout, {String? ownerId}) async {
    savedWorkouts.removeWhere((saved) => saved.id == workout.id);
    savedWorkouts.add(workout);
  }

  WorkoutSessionController makeController({bool completeOneSet = true}) {
    final controller = WorkoutSessionController(
      now: () => DateTime.utc(2027, 1, 1, 10),
      idGenerator: _FixedIdGenerator(),
    );
    controller.startSession(const [
      SessionExercise(
        exerciseId: 'squat',
        displayName: 'Squat',
        targetReps: 8,
        plannedSets: 2,
        restBetweenSets: Duration(seconds: 60),
        restBetweenExercises: Duration(seconds: 90),
      ),
    ]);
    if (completeOneSet) {
      controller.markSetDone(weightKg: 20, reps: 8, rpe: 7);
    }
    controllers.add(controller);
    return controller;
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('territory_player_summary_');
    WorkoutStore.useDirectoryForTest(tempDir);
    WorkoutStore.ownerProvider = () => 'u1';
  });

  tearDown(() async {
    for (final controller in controllers) {
      controller.dispose();
    }
    controllers.clear();
    savedWorkouts.clear();
    WorkoutStore.resetForTest();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  testWidgets('automatically saves a partial workout to existing history', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {}, saveWorkout: saveWorkout)),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.saved);
    expect(savedWorkouts, hasLength(1));
    expect(savedWorkouts.single.id, 'session_summary_test');
    expect(savedWorkouts.single.exercises.single.name, 'Squat');
    expect(savedWorkouts.single.exercises.single.sets, hasLength(1));
  });

  testWidgets('shows retry after local failure and saves on retry', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    var failFirstSave = true;
    Future<void> saveWithRetry(Workout workout, {String? ownerId}) async {
      if (failFirstSave) {
        failFirstSave = false;
        throw FileSystemException('simulated local save failure');
      }
      await saveWorkout(workout, ownerId: ownerId);
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {}, saveWorkout: saveWithRetry)),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.notSaved);
    expect(find.text('Retry save'), findsOneWidget);
    expect(find.text('Could not save this workout. Your session is still here. Retry the save.'), findsOneWidget);
    await tester.tap(find.text('Retry save'));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.saved);
    expect(savedWorkouts, hasLength(1));
  });

  testWidgets('back cannot discard a workout whose local save needs retry', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    Future<void> failSave(Workout workout, {String? ownerId}) async {
      throw FileSystemException('simulated local save failure');
    }

    await tester.pumpWidget(MaterialApp(
      home: PlayerScreen(controller: controller, saveWorkout: failSave),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.notSaved);
    expect(find.text('Retry save'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to Strength'));
    await _pumpUntilSaveSettles(tester, controller);
    expect(find.text('Workout Complete'), findsOneWidget);
    expect(find.text('Retry save'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controllers.remove(controller);
  });

  testWidgets('does not save an empty session and allows Done', (tester) async {
    final controller = makeController(completeOneSet: false);
    await controller.finishEarly();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {}, saveWorkout: saveWorkout)),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.notSaved);
    expect(find.textContaining('No completed sets to save'), findsOneWidget);
    expect(savedWorkouts, isEmpty);
    expect(
      tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Done'),
      ).onPressed,
      isNotNull,
    );
  });
}
