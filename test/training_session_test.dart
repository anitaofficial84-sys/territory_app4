import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/exercise_catalog.dart';
import 'package:territory_app/exercise_figure.dart';
import 'package:territory_app/training_session_screen.dart';

void main() {
  test('exercise ids are unique', () {
    final ids = kExercises.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('every session step points to a real exercise with a positive amount',
      () {
    for (final s in kSessions) {
      expect(s.steps, isNotEmpty, reason: s.id);
      for (final st in s.steps) {
        expect(() => exerciseById(st.exerciseId), returnsNormally,
            reason: '${s.id}/${st.exerciseId}');
        expect(st.amount, greaterThan(0), reason: '${s.id}/${st.exerciseId}');
      }
      expect(s.minutes, greaterThan(0));
    }
  });

  test('every exercise has frames, muscles and sane timing', () {
    for (final e in kExercises) {
      expect(e.frames.length, greaterThanOrEqualTo(2), reason: e.id);
      expect(e.muscles, isNotEmpty, reason: e.id);
      expect(e.cycleMs, greaterThan(0), reason: e.id);
      expect(e.repsPerCycle, greaterThanOrEqualTo(1), reason: e.id);
    }
  });

  test('poses stay inside the drawing square', () {
    for (final e in kExercises) {
      for (final pose in e.frames) {
        for (final j in pose.joints) {
          expect(j.dx, inInclusiveRange(0.0, 1.0), reason: e.id);
          expect(j.dy, inInclusiveRange(0.0, 1.0), reason: e.id);
        }
      }
    }
  });

  test('frames of an exercise really differ, so it animates', () {
    for (final e in kExercises) {
      var maxMove = 0.0;
      for (final fa in e.frames) {
        for (final fb in e.frames) {
          final a = fa.joints;
          final b = fb.joints;
          for (var i = 0; i < a.length; i++) {
            final d = (a[i] - b[i]).distance;
            if (d > maxMove) maxMove = d;
          }
        }
      }
      expect(maxMove, greaterThan(0.05), reason: e.id);
    }
  });

  test('swapLegs exchanges the near and far leg', () {
    final p = kExercises.firstWhere((e) => e.id == 'lunges').frames[1];
    final q = p.swapLegs();
    expect(q.kneeA, p.kneeB);
    expect(q.footB, p.footA);
    expect(q.head, p.head);
  });

  testWidgets('animated figure draws without errors', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 200,
            child: AnimatedExerciseFigure(exercise: kExercises.first),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('session player starts from the get-ready screen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SessionPlayerScreen(session: kSessions.first)),
    );
    expect(find.text('GET READY'), findsOneWidget);
    await tester.tap(find.text('Start now'));
    await tester.pump();
    expect(find.text('GET READY'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
