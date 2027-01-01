import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/player_widgets/summary_view.dart';
import 'package:territory_app/workout_player/player_screen.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';
import 'package:territory_app/workout_store.dart';

Future<void> _pumpUntilSaveSettles(
  WidgetTester tester,
  WorkoutSessionController controller,
) async {
  await tester.pump();
  await tester.runAsync(() async {
    // File-system writes are real async work under WidgetTester. Allow a
    // generous bounded window, then pump the completion back into the widget.
    for (var i = 0; i < 200 && controller.saveState == SaveState.saving; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });
  await tester.pump();
  if (controller.saveState == SaveState.saving) {
    fail('Workout history save did not settle within 10 seconds.');
  }
}

class _FixedIdGenerator implements SessionIdGenerator {
  @override
  String generate(DateTime now) => 'session_summary_test';
}

void main() {
  late Directory tempDir;
  final controllers = <WorkoutSessionController>[];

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
    WorkoutStore.resetForTest();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  testWidgets('automatically saves a partial workout to existing history', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {})),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.saved);
    final workouts = await tester.runAsync(
      () => WorkoutStore.loadAll(ownerId: 'u1'),
    );
    // WidgetTester.runAsync is nullable by contract; assert before dereferencing.
    expect(workouts, isNotNull);
    final savedWorkouts = workouts!;
    expect(savedWorkouts, hasLength(1));
    expect(savedWorkouts.single.id, 'session_summary_test');
    expect(savedWorkouts.single.exercises.single.name, 'Squat');
    expect(savedWorkouts.single.exercises.single.sets, hasLength(1));
  });

  testWidgets('shows retry after local failure and saves on retry', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    final blockedPath = '${tempDir.path}/u1';
    File(blockedPath).writeAsStringSync('not a directory');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {})),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.notSaved);
    expect(find.text('Retry save'), findsOneWidget);
    expect(find.text('Could not save this workout. Your session is still here. Retry the save.'), findsOneWidget);
    File(blockedPath).deleteSync();
    Directory(blockedPath).createSync();
    await tester.tap(find.text('Retry save'));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.saved);
    expect(await tester.runAsync(() => WorkoutStore.loadAll(ownerId: 'u1')), hasLength(1));
  });

  testWidgets('back cannot discard a workout whose local save needs retry', (tester) async {
    final controller = makeController();
    await controller.finishEarly();
    final blockedPath = '${tempDir.path}/u1';
    File(blockedPath).writeAsStringSync('not a directory');

    await tester.pumpWidget(MaterialApp(
      home: PlayerScreen(controller: controller),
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
      home: Scaffold(body: SummaryView(controller: controller, onExit: () {})),
    ));
    await _pumpUntilSaveSettles(tester, controller);
    expect(controller.saveState, SaveState.notSaved);
    expect(find.textContaining('No completed sets to save'), findsOneWidget);
    expect(await tester.runAsync(() => WorkoutStore.loadAll(ownerId: 'u1')), isEmpty);
    expect(
      tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Done'),
      ).onPressed,
      isNotNull,
    );
  });
}
