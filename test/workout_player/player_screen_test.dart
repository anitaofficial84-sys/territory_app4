import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/player_screen.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';

class _SpyController extends WorkoutSessionController {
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
}) {
  final c = _SpyController();
  c.startSession(exercises ?? [_ex()]);
  return c;
}

Future<void> _pumpPlayer(
    WidgetTester tester, _SpyController controller) async {
  await tester.pumpWidget(MaterialApp(
    home: PlayerScreen(controller: controller),
  ));
  await tester.pumpAndSettle();
}

Future<void> _pumpPlayerViaLauncher(
    WidgetTester tester, _SpyController controller) async {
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
                  builder: (_) => PlayerScreen(controller: controller),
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
  group('PS1 â Active view', () {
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

  group('PS2 â Resting view', () {
    testWidgets('renders Rest heading, no fake countdown', (tester) async {
      final c = _activeController();
      c.markSetDone(weightKg: 80, reps: 8);
      await _pumpPlayer(tester, c);

      expect(find.text('Rest'), findsOneWidget);
      expect(find.text('Skip Rest'), findsOneWidget);
      expect(find.text('Pause'), findsOneWidget);
    });
  });

  group('PS3 â Paused view', () {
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

  group('PS4 â Summary view', () {
    testWidgets('shows completed exercise from actual data', (tester) async {
      final c = _activeController(exercises: [_ex(sets: 1)]);
      c.markSetDone(weightKg: 80, reps: 8);
      await c.terminalFuture;
      await _pumpPlayer(tester, c);

      expect(find.text('Workout Complete'), findsWidgets);
      expect(find.textContaining('Completed'), findsOneWidget);
      expect(find.textContaining('1/1'), findsOneWidget);
      expect(find.text('Save Workout (coming in 2A.4)'), findsOneWidget);

      final saveBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save Workout (coming in 2A.4)'),
      );
      expect(saveBtn.onPressed, isNull);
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

  group('PS5 â Progress flow', () {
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

  group('PS6 â Back dialog', () {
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

    testWidgets('back â confirm â safeExit called â popped â disposed',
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

  group('PS7 â Viewing history', () {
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

  group('PS8 â Active set-entry validation', () {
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

  group('PS9 â Controller lifecycle', () {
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

    testWidgets('summary back â cleanup cached â dispose once',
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
}
