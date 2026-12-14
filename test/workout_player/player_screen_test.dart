import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/strength_models.dart';
import 'package:territory_app/workout_store.dart';
import 'package:territory_app/workout_player/player_screen.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';
import 'package:territory_app/workout_player/timer_service.dart';

class _SpyController extends WorkoutSessionController {
  _SpyController({super.now});

  int disposeCount = 0;
  int safeExitCount = 0;

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }

  @override
  Future<void> safeExitFromError() async {
    safeExitCount++;
    return super.safeExitFromError();
  }
}

SessionExercise _ex({
  String id = 'bb_bench_press',
  String name = 'Bench Press',
  int reps = 8,
  int sets = 3,
}) =>
    SessionExercise(
      exerciseId: id,
      displayName: name,
      targetReps: reps,
      plannedSets: sets,
      restBetweenSets: const Duration(seconds: 90),
      restBetweenExercises: const Duration(seconds: 120),
    );

_SpyController _activeController({
  List<SessionExercise>? exercises,
  DateTime Function()? now,
}) {
  final c = _SpyController(now: now);
  c.startSession(exercises ?? [_ex()]);
  return c;
}

Future<void> _pumpPlayer(
    WidgetTester tester, _SpyController controller,
    {TimerService? timerService,
    Future<void> Function(Workout)? saveWorkout,
    Future<void> Function(Workout)? syncWorkout}) async {
  await tester.pumpWidget(MaterialApp(
    home: PlayerScreen(
      controller: controller,
      timerService: timerService ??
          TimerService(controller: controller, tickMs: 9999999),
      saveWorkout: saveWorkout ?? (_) async {},
      syncWorkout: syncWorkout ?? (_) async {},
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _pumpPlayerViaLauncher(
    WidgetTester tester, _SpyController controller,
    {TimerService? timerService,
    Future<void> Function(Workout)? saveWorkout,
    Future<void> Function(Workout)? syncWorkout}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(
        body: Center(
          child: ElevatedButton(
            key: const ValueKey('player_launcher'),
            onPressed: () {
              Navigator.push(
                ctx,
                MaterialPageRoute(
                  builder: (_) => PlayerScreen(
                    controller: controller,
                    timerService: timerService ??
                        TimerService(
                            controller: controller, tickMs: 9999999),
                    saveWorkout: saveWorkout ?? (_) async {},
                    syncWorkout: syncWorkout ?? (_) async {},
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
  await tester.tap(find.byKey(const ValueKey('player_launcher')));
  await tester.pumpAndSettle();
}

void main() {
  group('PS1 — Active view', () {
    testWidgets('renders exercise name, set counter, target reps',
        (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      expect(find.text('Bench Press'), findsWidgets);
      expect(find.textContaining('Set 1 of 3'), findsOneWidget);
      expect(find.textContaining('target 8 reps'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });
  });

  group('PS2 — Resting view', () {
    testWidgets('renders Rest heading, no fake countdown', (tester) async {
      final c = _activeController();
      c.markSetDone(weightKg: 80, reps: 8);
      await _pumpPlayer(tester, c);

      expect(find.text('Rest'), findsOneWidget);
      expect(find.text('Skip Rest'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);
    });
  });

  group('PS3 — Paused view', () {
    testWidgets('renders Resume, Finish Early, Discard', (tester) async {
      final c = _activeController();
      c.pause();
      await _pumpPlayer(tester, c);

      // AppBar title "Paused" + PausedView heading "Paused" = 2 widgets
      expect(find.text('Paused'), findsNWidgets(2));
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('Finish Early'), findsOneWidget);
      expect(find.text('Discard Workout'), findsOneWidget);
    });

    testWidgets('Finish Early from paused resumes then finishes',
        (tester) async {
      final c = _activeController();
      c.pause();
      await _pumpPlayer(tester, c);

      await tester.tap(find.text('Finish Early'));
      await tester.pumpAndSettle();

      expect(c.status, PlayerState.summary);
    });
  });

  group('PS4 — Summary view', () {
    testWidgets('shows completed exercise from actual data', (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 80, reps: 8);
      await c.terminalFuture;
      await _pumpPlayer(tester, c);

      expect(find.text('Workout Complete'), findsWidgets);
      expect(find.textContaining('Completed'), findsOneWidget);
      expect(find.textContaining('1/1'), findsOneWidget);
      expect(find.text('Saved to workout history'), findsOneWidget);
    });

    testWidgets('automatically saves once when summary opens', (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 75, reps: 8);
      await c.terminalFuture;
      final saved = <Workout>[];

      await _pumpPlayer(
        tester,
        c,
        saveWorkout: (workout) async => saved.add(workout),
      );
      await tester.pump();

      expect(saved, hasLength(1));
      expect(saved.single.id, c.session.sessionId);
      expect(saved.single.exercises.single.name, 'Bench Press');
      expect(c.saveState, SaveState.saved);
      await tester.pump();
      expect(saved, hasLength(1));
    });

    testWidgets('local save failure exposes retry and retry succeeds',
        (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 75, reps: 8);
      await c.terminalFuture;
      var attempts = 0;

      await _pumpPlayer(
        tester,
        c,
        saveWorkout: (_) async {
          attempts++;
          if (attempts == 1) throw StateError('disk unavailable');
        },
      );
      await tester.pumpAndSettle();

      expect(c.saveState, SaveState.notSaved);
      expect(find.text('Retry Save'), findsOneWidget);
      expect(find.text('Could not save workout. Please retry.'), findsOneWidget);

      await tester.tap(find.text('Retry Save'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(c.saveState, SaveState.saved);
      expect(find.text('Saved to workout history'), findsOneWidget);
    });

    testWidgets('does not attempt to save a workout with zero completed sets',
        (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      await c.finishEarly();
      var attempts = 0;

      await _pumpPlayer(
        tester,
        c,
        saveWorkout: (_) async {
          attempts++;
        },
      );

      expect(attempts, 0);
      expect(find.text('No completed sets to save.'), findsOneWidget);
    });

    testWidgets('cloud sync failure does not undo local save or history',
        (tester) async {
      final dir = Directory.systemTemp.createTempSync('player_save_');
      WorkoutStore.useDirectoryForTest(dir);
      WorkoutStore.ownerProvider = () => 'player-test';
      addTearDown(() {
        WorkoutStore.resetForTest();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 75, reps: 8);
      await c.terminalFuture;

      await _pumpPlayer(
        tester,
        c,
        saveWorkout: WorkoutStore.save,
        syncWorkout: (_) async => throw StateError('offline'),
      );
      await tester.pumpAndSettle();

      final history = await WorkoutStore.loadAll();
      expect(history, hasLength(1));
      expect(history.single.id, c.session.sessionId);
      expect(c.saveState, SaveState.saved);
      expect(find.text('Saved to workout history'), findsOneWidget);
    });

    testWidgets('shows skipped exercise from actual data', (tester) async {
      final c = _activeController(exercises: [
        _ex(id: 'ex1', name: 'Exercise One', sets: 1),
      ]);
      c.skipExercise();
      await c.terminalFuture;
      await _pumpPlayer(tester, c);

      expect(find.textContaining('Skipped'), findsOneWidget);
    });

    testWidgets('shows partial state (early finish with partial sets)',
        (tester) async {
      final c = _activeController(exercises: [_ex(sets: 3)]);
      c.markSetDone(weightKg: 80, reps: 8);
      await c.finishEarly();
      await _pumpPlayer(tester, c);

      expect(find.textContaining('Partial'), findsOneWidget);
      expect(find.textContaining('1/3'), findsOneWidget);
    });

    testWidgets('shows not-attempted state', (tester) async {
      final c = _activeController(exercises: [
        _ex(id: 'ex1', name: 'Ex One', sets: 1),
        _ex(id: 'ex2', name: 'Ex Two', sets: 1),
      ]);
      c.markSetDone(weightKg: 80, reps: 8);
      await c.finishEarly();
      await _pumpPlayer(tester, c);

      expect(find.textContaining('Not attempted'), findsOneWidget);
    });
  });

  group('PS5 — Progress flow', () {
    testWidgets('Done set advances to resting state', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      final repsField = find.byType(TextField).at(1);
      await tester.enterText(repsField, '8');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(c.status, PlayerState.resting);
      expect(find.text('Rest'), findsOneWidget);
    });
  });

  group('PS6 — Back dialog', () {
    testWidgets('back during active shows discard dialog', (tester) async {
      final c = _activeController();
      await _pumpPlayerViaLauncher(tester, c);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text('Discard this workout?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(c.disposeCount, 0, reason: 'Cancel should not dispose');
    });

    testWidgets('back → confirm → safeExit called → popped → disposed',
        (tester) async {
      final c = _activeController();
      await _pumpPlayerViaLauncher(tester, c);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(c.safeExitCount, 1);
      expect(c.disposeCount, 1);
      expect(find.byType(PlayerScreen), findsNothing);
    });
  });

  group('PS7 — Viewing history', () {
    testWidgets('previous moves viewing index, Done disabled',
        (tester) async {
      final c = _activeController(exercises: [
        _ex(id: 'ex1', name: 'Ex One', sets: 1),
        _ex(id: 'ex2', name: 'Ex Two', sets: 2),
      ]);
      c.markSetDone(weightKg: 80, reps: 8);
      c.skipRest();
      expect(c.session.progressExerciseIndex, 1);

      c.goToPreviousExercise();
      expect(c.isViewingHistory, isTrue);

      await _pumpPlayer(tester, c);

      expect(find.text('Ex One'), findsWidgets);
      final doneBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Done'),
      );
      expect(doneBtn.onPressed, isNull);
    });

    testWidgets('Return to Current exits history view', (tester) async {
      final c = _activeController(exercises: [
        _ex(id: 'ex1', name: 'Ex One', sets: 1),
        _ex(id: 'ex2', name: 'Ex Two', sets: 2),
      ]);
      c.markSetDone(weightKg: 80, reps: 8);
      c.skipRest();
      c.goToPreviousExercise();
      await _pumpPlayer(tester, c);

      // Return to Current button is at bottom of scrollable ActiveView
      await tester.ensureVisible(find.text('Return to Current'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Return to Current'));
      await tester.pumpAndSettle();

      expect(c.isViewingHistory, isFalse);
    });
  });

  group('PS8 — Active set-entry validation', () {
    testWidgets('invalid reps (0) shows error snackbar', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      final repsField = find.byType(TextField).at(1);
      await tester.enterText(repsField, '0');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(c.session.progressSetIndex, 0, reason: 'No set recorded');
    });

    testWidgets('blank weight defaults to 0 and is valid', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      final weightField = find.byType(TextField).at(0);
      await tester.enterText(weightField, '');
      await tester.pump();

      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      final sets = c.session.completedByExerciseId['bb_bench_press']!;
      expect(sets, hasLength(1));
      expect(sets.first.weightKg, 0.0);
      expect(sets.first.reps, 8);
    });

    testWidgets('invalid RPE (abc) shows error', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      await tester.enterText(find.byType(TextField).at(0), '80');
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.enterText(find.byType(TextField).at(2), 'abc');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(c.session.completedByExerciseId['bb_bench_press'], isNull);
    });

    testWidgets('RPE = 11 rejected', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      await tester.enterText(find.byType(TextField).at(0), '80');
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.enterText(find.byType(TextField).at(2), '11');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('RPE = 8.5 accepted', (tester) async {
      final c = _activeController();
      await _pumpPlayer(tester, c);

      await tester.enterText(find.byType(TextField).at(0), '80');
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.enterText(find.byType(TextField).at(2), '8.5');
      await tester.pump();

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      final sets = c.session.completedByExerciseId['bb_bench_press']!;
      expect(sets.first.rpe, 8.5);
    });
  });

  group('PS9 — Controller lifecycle', () {
    testWidgets('discard disposes controller exactly once', (tester) async {
      final c = _activeController();
      await _pumpPlayerViaLauncher(tester, c);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(c.disposeCount, 1);
      expect(c.safeExitCount, 1);
    });

    testWidgets('summary back → cleanup cached → dispose once',
        (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 80, reps: 8);
      await c.terminalFuture;
      await _pumpPlayerViaLauncher(tester, c);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(c.disposeCount, 1);
      expect(c.safeExitCount, 1);
    });

    testWidgets('cancel discard does not dispose', (tester) async {
      final c = _activeController();
      await _pumpPlayerViaLauncher(tester, c);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(c.disposeCount, 0);
      expect(find.byType(PlayerScreen), findsOneWidget);
    });
  });

  // PS10 — Timer integration.
  //
  // ## Fake-clock policy
  //
  // Every test that asserts on countdown text OR deadline-driven state
  // transitions MUST inject a fixed clock via
  // `_activeController(now: () => DateTime(2026, 1, 1))`.
  //
  // Reason: the countdown reads DateTime.now() via the controller's
  // injected clock. Without injection, tests are time-dependent and
  // flaky on slow CI (Build #304 failure root cause — T7 asserted
  // exact "90s" but real time had advanced past the deadline).
  //
  // Non-timer tests (PS1–PS9) use the default wall-clock controller
  // because they don't assert on any time-derived value.
  group('PS10 — Timer integration', () {
    testWidgets('T7 countdown displays remaining seconds', (tester) async {
      final fixedNow = DateTime(2026, 1, 1);
      final c = _activeController(
        exercises: [_ex(sets: 3)],
        now: () => fixedNow,
      );
      final timer = TimerService(controller: c, tickMs: 9999999);
      await _pumpPlayer(tester, c, timerService: timer);

      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.tap(find.text('Done'));
      await tester.pump();

      expect(c.status, PlayerState.resting);
      expect(find.text('90s'), findsOneWidget);

      timer.dispose();
    });

    testWidgets('T8 tick advances state when deadline passed', (tester) async {
      var fakeNow = DateTime(2026, 1, 1);
      final c = _activeController(
        exercises: [_ex(sets: 3)],
        now: () => fakeNow,
      );
      final timer = TimerService(controller: c, tickMs: 100);
      await _pumpPlayer(tester, c, timerService: timer);

      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(c.status, PlayerState.resting);

      fakeNow = fakeNow.add(const Duration(seconds: 100));
      await tester.pump(const Duration(milliseconds: 150));

      expect(c.status, PlayerState.active);

      timer.dispose();
    });

    testWidgets('T9 leaving resting stops timer', (tester) async {
      final c = _activeController(
        exercises: [_ex(sets: 3)],
        now: () => DateTime(2026, 1, 1),
      );
      final timer = TimerService(controller: c, tickMs: 100);
      await _pumpPlayer(tester, c, timerService: timer);

      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(c.status, PlayerState.resting);
      expect(timer.isRunning, isTrue);

      await tester.tap(find.text('Skip Rest'));
      await tester.pump();
      expect(c.status, PlayerState.active);
      expect(timer.isRunning, isFalse);

      timer.dispose();
    });

    testWidgets('T10 screen dispose disposes timer', (tester) async {
      final c = _activeController(
        exercises: [_ex(sets: 3)],
        now: () => DateTime(2026, 1, 1),
      );
      final timer = TimerService(controller: c, tickMs: 9999999);
      await _pumpPlayerViaLauncher(tester, c, timerService: timer);

      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(c.status, PlayerState.resting);
      expect(timer.isRunning, isTrue);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(timer.isRunning, isFalse);
    });
  });

}
