import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:territory_app/exercise_guide.dart';
import 'package:territory_app/exercise_guide_screen.dart';

void main() {
  group('exercise guide data', () {
    test('ids are unique', () {
      final ids = kExerciseGuides.map((guide) => guide.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('every guide is complete', () {
      for (final guide in kExerciseGuides) {
        expect(guide.steps.length, greaterThanOrEqualTo(3), reason: guide.id);
        expect(guide.mistakes.length, greaterThanOrEqualTo(3),
            reason: guide.id);
        expect(guide.primary, isNotEmpty, reason: guide.id);
        expect(guide.tip.trim(), isNotEmpty, reason: guide.id);
      }
    });

    test('repetition guides have two poses and holds have one', () {
      for (final guide in kExerciseGuides) {
        final expected = guide.motion == GuideMotion.reps ? 2 : 1;
        expect(guide.poseAssets, hasLength(expected), reason: guide.id);
      }
    });

    test('pose images exist on disk', () {
      for (final guide in kExerciseGuides) {
        for (final asset in guide.poseAssets) {
          expect(File(asset).existsSync(), isTrue, reason: asset);
        }
      }
    });

    test('guideForExerciseId finds guides', () {
      expect(guideForExerciseId('bw_push_up')?.name, 'Push-Up');
      expect(guideForExerciseId('does_not_exist'), isNull);
    });
  });

  group('exercise guide screens', () {
    void useTallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('list opens the detail screen', (tester) async {
      useTallScreen(tester);
      await tester.pumpWidget(
        const MaterialApp(home: ExerciseGuideListScreen()),
      );
      for (final guide in kExerciseGuides) {
        expect(find.text(guide.name), findsOneWidget);
      }
      await tester.tap(find.text(kExerciseGuides.first.name));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('How to do it'), findsOneWidget);
      expect(find.text('Common mistakes'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('detail screen shows every section', (tester) async {
      useTallScreen(tester);
      for (final guide in kExerciseGuides) {
        await tester.pumpWidget(
          MaterialApp(home: ExerciseGuideDetailScreen(guide: guide)),
        );
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.text('Focus area'), findsOneWidget, reason: guide.id);
        expect(find.text('How to do it'), findsOneWidget, reason: guide.id);
        expect(find.text('Common mistakes'), findsOneWidget,
            reason: guide.id);
        expect(find.text(guide.steps.first), findsOneWidget, reason: guide.id);
        expect(find.byType(ExerciseFigure), findsOneWidget, reason: guide.id);
      }
      await tester.pumpWidget(const SizedBox());
    });
  });
}
