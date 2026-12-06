import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/training_log.dart';
import 'package:territory_app/training_session_screen.dart';

TrainingLogEntry _e(String id, DateTime t) => TrainingLogEntry(
      id: id,
      sessionId: 's',
      sessionName: 'Session',
      doneAt: t,
      seconds: 600,
      exercises: 5,
    );

void main() {
  // Sunday 6 Dec 2026.
  final now = DateTime(2026, 12, 6, 20);

  group('streaks and counts', () {
    test('no sessions means no streak', () {
      expect(TrainingLog.currentStreak([], now: now), 0);
      expect(TrainingLog.bestStreak([]), 0);
    });

    test('days in a row ending today', () {
      final list = [
        _e('a', DateTime(2026, 12, 4, 9)),
        _e('b', DateTime(2026, 12, 5, 9)),
        _e('c', DateTime(2026, 12, 6, 9)),
      ];
      expect(TrainingLog.currentStreak(list, now: now), 3);
    });

    test('streak is still alive if the last session was yesterday', () {
      final list = [_e('a', DateTime(2026, 12, 5, 9))];
      expect(TrainingLog.currentStreak(list, now: now), 1);
    });

    test('streak is gone after a missed day', () {
      final list = [_e('a', DateTime(2026, 12, 4, 9))];
      expect(TrainingLog.currentStreak(list, now: now), 0);
    });

    test('two sessions on one day count as one streak day', () {
      final list = [
        _e('a', DateTime(2026, 12, 6, 7)),
        _e('b', DateTime(2026, 12, 6, 19)),
      ];
      expect(TrainingLog.currentStreak(list, now: now), 1);
    });

    test('best streak looks at the whole history', () {
      final list = [
        _e('a', DateTime(2026, 12, 1, 9)),
        _e('b', DateTime(2026, 12, 2, 9)),
        _e('c', DateTime(2026, 12, 3, 9)),
        _e('d', DateTime(2026, 12, 5, 9)),
        _e('e', DateTime(2026, 12, 6, 9)),
      ];
      expect(TrainingLog.bestStreak(list), 3);
      expect(TrainingLog.currentStreak(list, now: now), 2);
    });

    test('week count starts on Monday', () {
      // now is Sunday 6 Dec, so this week runs Mon 30 Nov to Sun 6 Dec.
      final list = [
        _e('a', DateTime(2026, 11, 29, 9)), // Sunday of the previous week
        _e('b', DateTime(2026, 11, 30, 9)), // Monday: counts
        _e('c', DateTime(2026, 12, 6, 9)), // today (Sunday): counts
      ];
      expect(TrainingLog.thisWeekCount(list, now: now), 2);
    });
  });

  group('storage', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      TrainingLog.ownerProvider = () => 'u1';
    });

    test('saves and loads a session', () async {
      await TrainingLog.add(_e('a', DateTime(2026, 12, 6, 9)));
      final all = await TrainingLog.load();
      expect(all.length, 1);
      expect(all.first.sessionName, 'Session');
      expect(all.first.seconds, 600);
    });

    test('the same session is not saved twice', () async {
      await TrainingLog.add(_e('a', DateTime(2026, 12, 6, 9)));
      await TrainingLog.add(_e('a', DateTime(2026, 12, 6, 9)));
      expect((await TrainingLog.load()).length, 1);
    });

    test('another account does not see or keep the previous history',
        () async {
      await TrainingLog.add(_e('a', DateTime(2026, 12, 6, 9)));
      TrainingLog.ownerProvider = () => 'u2';
      expect(await TrainingLog.load(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().any((k) => k.contains('u1')), isFalse);
    });

    test('history saved while the account is not known yet is kept', () async {
      TrainingLog.ownerProvider = () => null;
      await TrainingLog.add(_e('a', DateTime(2026, 12, 6, 9)));
      TrainingLog.ownerProvider = () => 'u1';
      await TrainingLog.load();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().any((k) => k.endsWith('_local')), isTrue);
    });

    test('keeps at most 500 sessions', () async {
      for (var i = 0; i < 505; i++) {
        await TrainingLog.add(
          _e('id$i', DateTime(2026, 1, 1).add(Duration(days: i))),
        );
      }
      final all = await TrainingLog.load();
      expect(all.length, 500);
      expect(all.last.id, 'id504');
    });

    test('damaged data loads as empty instead of crashing', () async {
      SharedPreferences.setMockInitialValues({
        'training_log_v1_u1': 'not json at all',
      });
      expect(await TrainingLog.load(), isEmpty);
    });
  });

  testWidgets('home screen shows the progress card', (tester) async {
    SharedPreferences.setMockInitialValues({});
    TrainingLog.ownerProvider = () => 'u1';
    await tester.pumpWidget(const MaterialApp(home: TrainingHomeScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Finish a session to start your streak.'), findsOneWidget);
    expect(find.text('day streak'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
