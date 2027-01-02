// Tests for WorkoutSessionController.
//
// ## Release-mode verification (Tier 3)
//
// The following controller validations are defense-in-depth for
// release builds, where SessionExercise constructor asserts are stripped:
//   - exerciseId non-empty
//   - displayName non-empty
//   - targetReps > 0
//   - plannedSets > 0
//
// These paths CANNOT be exercised by standard Flutter unit tests in
// debug mode (asserts fire at SessionExercise constructor first).
//
// ## Manual release-APK verification procedure (Tier 3a)
//
// Two-APK procedure with explicit evidence:
//
// TEMPORARY VERIFICATION APK:
// 1. Create branch `verify-tier3-temp` from current feature branch.
// 2. Add a temporary harness file guarded `if (kReleaseMode)` plus a
//    temporary verification-only trigger (explicitly enabled in the
//    Tier 3 verification build, removed before shipping). Harness
//    invokes startSession() with an invalid SessionExercise built via
//    a non-asserted path (e.g., JSON deserialization or direct
//    unchecked constructor).
// 3. Build release APK from this branch. Tag as `verify-tier3-v1`.
// 4. Install, trigger harness. Expected: ArgumentError; session does
//    not start. Document device, Android version, result.
// 5. Delete branch `verify-tier3-temp` (do NOT merge into feature).
//
// SHIPPING APK:
// 6. Rebuild clean release APK from feature branch (no harness).
//    Verify normal operation. This is the shipping APK.
//
// EVIDENCE (recorded in 2C.2 QA log):
// - Temporary branch name: verify-tier3-temp
// - Verification APK tag: verify-tier3-v1
// - Device + Android version + ArgumentError result
// - Branch deletion confirmation
// - Shipping APK tag (no harness)
//
// If branch deletion, harness removal, or rebuild verification cannot
// be evidenced: verification is INVALID and must be re-done.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';

class _RecordingIdGenerator implements SessionIdGenerator {
  _RecordingIdGenerator({required this.onGenerate});
  final String Function(DateTime) onGenerate;
  @override
  String generate(DateTime now) => onGenerate(now);
}

class _FakeNotification implements RestNotificationScheduler {
  int cancelCount = 0;
  int scheduleCount = 0;
  bool throwOnSchedule = false;
  final scheduledDeadlines = <DateTime>[];
  bool throwOnCancel = false;
  Completer<void>? holdCompleter;

  @override
  Future<void> scheduleRestNotification(DateTime deadline) async {
    scheduleCount++;
    scheduledDeadlines.add(deadline);
    if (throwOnSchedule) throw StateError('schedule failed');
  }

  @override
  Future<void> cancelRestNotification() async {
    cancelCount++;
    if (holdCompleter != null) await holdCompleter!.future;
    if (throwOnCancel) throw StateError('cancel failed');
  }
}

class _FakeTimer implements RestTimerStopper {
  int stopCount = 0;
  bool throwOnStop = false;

  @override
  Future<void> stop() async {
    stopCount++;
    if (throwOnStop) throw StateError('timer stop failed');
  }
}

class _FakeWakelock implements ScreenWakelockReleaser {
  int acquireCount = 0;
  int releaseCount = 0;
  bool throwOnAcquire = false;
  bool throwOnRelease = false;

  @override
  Future<void> acquire() async {
    acquireCount++;
    if (throwOnAcquire) throw StateError('acquire failed');
  }

  @override
  Future<void> release() async {
    releaseCount++;
    if (throwOnRelease) throw StateError('release failed');
  }
}

SessionExercise _ex({
  String id = 'bb_bench_press',
  String name = 'Bench Press',
  int reps = 8,
  int sets = 3,
  Duration restSets = const Duration(seconds: 90),
  Duration restExs = const Duration(seconds: 120),
}) =>
    SessionExercise(
      exerciseId: id,
      displayName: name,
      targetReps: reps,
      plannedSets: sets,
      restBetweenSets: restSets,
      restBetweenExercises: restExs,
    );

class _Harness {
  _Harness({DateTime? start}) {
    now = start ?? DateTime(2026, 1, 1, 10, 0, 0);
  }

  late DateTime now;
  final notification = _FakeNotification();
  final timer = _FakeTimer();
  final wakelock = _FakeWakelock();
  int clockCalls = 0;
  final receivedTimestamps = <DateTime>[];
  late final _RecordingIdGenerator generator = _RecordingIdGenerator(
    onGenerate: (dt) {
      receivedTimestamps.add(dt);
      return 'fake_session_' + receivedTimestamps.length.toString();
    },
  );

  late final WorkoutSessionController controller = WorkoutSessionController(
    now: () {
      clockCalls++;
      return now;
    },
    idGenerator: generator,
    notificationScheduler: notification,
    timerStopper: timer,
    wakelockReleaser: wakelock,
  );

  void advance(Duration d) => now = now.add(d);
}

void main() {
  group('G1 — Initialization', () {
    test('session getter throws before startSession', () {
      final h = _Harness();
      expect(() => h.controller.session, throwsStateError);
    });

    test('startSession creates active session at ex 0 set 0', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(h.controller.session.status, PlayerState.active);
      expect(h.controller.session.progressExerciseIndex, 0);
      expect(h.controller.session.progressSetIndex, 0);
      expect(h.wakelock.acquireCount, 1);
    });

    test('wakelock acquisition failure does not block session start', () async {
      final h = _Harness();
      h.wakelock.throwOnAcquire = true;
      h.controller.startSession([_ex()]);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.active);
      expect(h.wakelock.acquireCount, 1);
    });

    test('startSession empty exercises → ArgumentError', () {
      final h = _Harness();
      expect(() => h.controller.startSession([]), throwsArgumentError);
    });

    test('startSession twice → StateError', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(() => h.controller.startSession([_ex()]),
          throwsA(isA<StateError>()));
    });

    test('startSession duplicate IDs → ArgumentError', () {
      final h = _Harness();
      expect(
        () => h.controller
            .startSession([_ex(id: 'dup'), _ex(id: 'dup')]),
        throwsArgumentError,
      );
    });

    test('startSession negative restBetweenSets → ArgumentError', () {
      final h = _Harness();
      expect(
        () => h.controller.startSession([
          _ex(restSets: const Duration(seconds: -1)),
        ]),
        throwsArgumentError,
      );
    });

    test('startSession negative restBetweenExercises → ArgumentError', () {
      final h = _Harness();
      expect(
        () => h.controller.startSession([
          _ex(restExs: const Duration(seconds: -1)),
        ]),
        throwsArgumentError,
      );
    });

    test('startSession calls clock exactly once and generator exactly once',
        () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(h.clockCalls, 1,
          reason: '_now() must be called exactly once');
      expect(h.receivedTimestamps, hasLength(1),
          reason: 'generator must be called exactly once');
      expect(h.receivedTimestamps.single, h.now);
      expect(h.controller.session.sessionId, 'fake_session_1');
      expect(h.controller.session.startedAt, h.now);
    });
  });

  group('G2 — Set progression', () {
    test('markSetDone mid-exercise → resting with restBetweenSets deadline',
        () {
      final h = _Harness();
      final fixedNow = h.now;
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      expect(h.controller.status, PlayerState.resting);
      expect(h.controller.session.progressSetIndex, 1);
      expect(h.controller.session.restEndsAt,
          fixedNow.add(const Duration(seconds: 90)));
      expect(
        h.controller.session.completedByExerciseId['bb_bench_press'],
        hasLength(1),
      );
    });

    test('markSetDone last set of exercise (not last ex) → resting with '
        'restBetweenExercises deadline', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 2),
      ]);
      final fixedNow = h.now;
      h.controller.markSetDone(weightKg: 50, reps: 8);
      expect(h.controller.status, PlayerState.resting);
      expect(h.controller.session.progressExerciseIndex, 1);
      expect(h.controller.session.progressSetIndex, 0);
      expect(h.controller.session.restEndsAt,
          fixedNow.add(const Duration(seconds: 120)));
    });

    test('markSetDone final set last exercise → terminal completion',
        () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 1)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      await h.controller.terminalFuture;
      expect(h.controller.status, PlayerState.summary);
      expect(h.controller.session.finishedAt, isNotNull);
    });

    test('markSetDone reps = 0 → ArgumentError, state unchanged', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      final before = h.controller.session;
      expect(
        () => h.controller.markSetDone(weightKg: 80, reps: 0),
        throwsArgumentError,
      );
      expect(h.controller.session.progressSetIndex, before.progressSetIndex);
    });

    test('markSetDone weightKg = NaN → ArgumentError', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(
        () => h.controller.markSetDone(weightKg: double.nan, reps: 8),
        throwsArgumentError,
      );
    });

    test('markSetDone weightKg = +Infinity → ArgumentError', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(
        () =>
            h.controller.markSetDone(weightKg: double.infinity, reps: 8),
        throwsArgumentError,
      );
    });

    test('markSetDone weightKg = -1 → ArgumentError', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(
        () => h.controller.markSetDone(weightKg: -1, reps: 8),
        throwsArgumentError,
      );
    });

    test('markSetDone rpe = 11 → ArgumentError', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(
        () => h.controller.markSetDone(weightKg: 80, reps: 8, rpe: 11),
        throwsArgumentError,
      );
    });

    test('markSetDone rpe = NaN → ArgumentError (NaN bypass guard)', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      expect(
        () =>
            h.controller.markSetDone(weightKg: 80, reps: 8, rpe: double.nan),
        throwsArgumentError,
      );
    });

    test('markSetDone during resting → no-op', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      final before = h.controller.session;
      h.controller.markSetDone(weightKg: 80, reps: 8);
      expect(h.controller.session.progressSetIndex, before.progressSetIndex);
    });
  });

  group('G3 — Exercise skip', () {
    test('skipExercise mid-session → resting to next exercise', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 3),
        _ex(id: 'ex2', sets: 3),
      ]);
      h.controller.skipExercise();
      expect(h.controller.session.skippedExerciseIds, contains('ex1'));
      expect(h.controller.session.progressExerciseIndex, 1);
      expect(h.controller.status, PlayerState.resting);
    });

    test('skipExercise on last exercise → terminal', () async {
      final h = _Harness();
      h.controller.startSession([_ex(id: 'only', sets: 3)]);
      h.controller.skipExercise();
      await h.controller.terminalFuture;
      expect(h.controller.status, PlayerState.summary);
    });
  });

  group('G4 — Rest + tick', () {
    test('tick before deadline → no change', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 30));
      h.controller.tick();
      expect(h.controller.status, PlayerState.resting);
    });

    test('tick exactly at deadline → advances to active', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 90));
      h.controller.tick();
      expect(h.controller.status, PlayerState.active);
      expect(h.controller.session.restEndsAt, isNull);
      expect(h.controller.session.progressSetIndex, 1);
    });

    test('tick after deadline → advances exactly once', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 200));
      h.controller.tick();
      final afterFirst = h.controller.session.progressSetIndex;
      h.controller.tick();
      expect(h.controller.session.progressSetIndex, afterFirst);
    });

    test('skipRest during resting → active immediately', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      expect(h.controller.status, PlayerState.resting);
      h.controller.skipRest();
      expect(h.controller.status, PlayerState.active);
      expect(h.controller.session.restEndsAt, isNull);
    });

    test('skipRest during active → no-op', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      final before = h.controller.session;
      h.controller.skipRest();
      expect(h.controller.session.status, before.status);
    });
  });

  group('G5 — Pause / resume', () {
    test('pause from active → paused and releases screen wakelock', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      h.controller.pause();
      expect(h.controller.status, PlayerState.paused);
      expect(h.wakelock.releaseCount, 1);
    });

    test('resume from paused reacquires screen wakelock', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      h.controller.pause();
      h.controller.resume();
      expect(h.controller.status, PlayerState.active);
      expect(h.wakelock.acquireCount, 2);
      expect(h.wakelock.releaseCount, 1);
    });

    test('pause from resting → paused with snapshot AND cleared deadline',
        () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 30));
      h.controller.pause();
      expect(h.controller.status, PlayerState.paused);
      expect(h.controller.session.pausedRemaining,
          const Duration(seconds: 60));
      expect(h.controller.session.restEndsAt, isNull,
          reason: 'restEndsAt must be cleared on pause-from-resting '
              '(mutual exclusion with pausedRemaining)');
    });

    test('pause from paused → no-op', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      h.controller.pause();
      final before = h.controller.session;
      h.controller.pause();
      expect(h.controller.session.status, before.status);
    });

    test('resume from active-pause → active', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      h.controller.pause();
      h.controller.resume();
      expect(h.controller.status, PlayerState.active);
    });

    test('resume from resting-pause → new deadline = now + snapshot', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 30));
      h.controller.pause();
      h.advance(const Duration(seconds: 60));
      h.controller.resume();
      expect(h.controller.status, PlayerState.resting);
      expect(h.controller.session.restEndsAt,
          h.now.add(const Duration(seconds: 60)));
    });

    test('resume resting-pause with zero snapshot → active immediately', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 100));
      h.controller.pause();
      expect(h.controller.session.pausedRemaining, Duration.zero);
      h.controller.resume();
      expect(h.controller.status, PlayerState.active);
      expect(h.controller.session.restEndsAt, isNull);
    });
  });

  group('G6 — Navigation', () {
    test('goToPreviousExercise at ex 0 → no-op', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      h.controller.goToPreviousExercise();
      expect(h.controller.session.viewingExerciseIndex, 0);
    });

    test('goToPreviousExercise from progress 1 → viewing 0', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 1),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.controller.skipRest();
      h.controller.goToPreviousExercise();
      expect(h.controller.session.viewingExerciseIndex, 0);
      expect(h.controller.isViewingHistory, isTrue);
    });

    test('goToNextExercise bounded by progress', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 1),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.controller.skipRest();
      h.controller.goToPreviousExercise();
      h.controller.goToNextExercise();
      expect(h.controller.session.viewingExerciseIndex, 1);
      h.controller.goToNextExercise();
      expect(h.controller.session.viewingExerciseIndex, 1);
    });

    test('reading history does not modify completed sets', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 1),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      final completedBefore =
          h.controller.session.completedByExerciseId['ex1'];
      h.controller.skipRest();
      h.controller.goToPreviousExercise();
      expect(
        h.controller.session.completedByExerciseId['ex1'],
        same(completedBefore),
      );
    });
  });

  group('G7 — Terminal claim', () {
    test('finishEarly from active → summary', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      expect(h.controller.status, PlayerState.summary);
    });

    test('finishEarly triggers cleanup', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      expect(h.notification.cancelCount, 1);
      expect(h.timer.stopCount, 1);
      expect(h.wakelock.releaseCount, 1);
    });

    test('finishEarly concurrent calls return identical Future', () {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      final f1 = h.controller.finishEarly();
      final f2 = h.controller.finishEarly();
      expect(identical(f1, f2), isTrue);
    });

    test('finishEarly from history view → no-op', () {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 1),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.controller.skipRest();
      h.controller.goToPreviousExercise();
      final f = h.controller.finishEarly();
      expect(f, isA<Future<void>>());
      expect(h.controller.status, isNot(PlayerState.summary));
    });

    test('natural completion → summary', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 1)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      await h.controller.terminalFuture;
      expect(h.controller.status, PlayerState.summary);
    });

    test('markSetDone during history view is no-op', () async {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 2),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.controller.skipRest();
      expect(h.controller.status, PlayerState.active);
      expect(h.controller.session.progressExerciseIndex, 1);
      h.controller.goToPreviousExercise();
      expect(h.controller.isViewingHistory, isTrue);
      final before = h.controller.session;
      h.controller.markSetDone(weightKg: 80, reps: 8);
      expect(h.controller.session.completedByExerciseId,
          same(before.completedByExerciseId),
          reason: 'markSetDone must be guarded in history view');
      expect(h.controller.status, before.status);
    });

    test('goToPreviousExercise blocked after terminal claim', () async {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'ex1', sets: 1),
        _ex(id: 'ex2', sets: 1),
      ]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.controller.skipRest();
      expect(h.controller.session.progressExerciseIndex, 1);
      h.controller.markSetDone(weightKg: 90, reps: 8);
      expect(h.controller.terminalFuture, isNotNull);
      final viewingBefore = h.controller.session.viewingExerciseIndex;
      expect(viewingBefore, 1,
          reason: 'Setup: viewing must be at progress (ex 1) before nav test');
      h.controller.goToPreviousExercise();
      expect(h.controller.session.viewingExerciseIndex, viewingBefore,
          reason: 'Navigation blocked after terminal claim');
      await h.controller.terminalFuture;
    });

    test('post-terminal markSetDone → no-op', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 1)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      await h.controller.terminalFuture;
      final beforeCount = h.controller
          .session.completedByExerciseId['bb_bench_press']!.length;
      h.controller.markSetDone(weightKg: 100, reps: 10);
      final afterCount = h.controller
          .session.completedByExerciseId['bb_bench_press']!.length;
      expect(afterCount, beforeCount,
          reason: 'Post-terminal markSetDone must not add sets');
    });
  });

  group('G8 — Cleanup concurrency', () {
    test('cleanup runs once even with repeated calls', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      expect(h.notification.cancelCount, 1);
    });

    test('cleanup failure (throw) → session continues', () async {
      final h = _Harness();
      h.notification.throwOnCancel = true;
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      expect(h.controller.status, PlayerState.summary);
    });

    test('cleanup Future shared across concurrent callers', () async {
      final h = _Harness();
      h.notification.holdCompleter = Completer<void>();
      h.controller.startSession([_ex()]);
      final f1 = h.controller.finishEarly();
      final f2 = h.controller.finishEarly();
      expect(identical(f1, f2), isTrue);
      h.notification.holdCompleter!.complete();
      await f1;
    });
  });

  group('G9 — Safe exit', () {
    test('safeExitFromError reuses cleanup Future', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      h.notification.cancelCount = 0;
      await h.controller.safeExitFromError();
      expect(h.notification.cancelCount, 0,
          reason: 'Cleanup already cached; safe-exit must not re-run');
    });

    test('safeExitFromError does not reset terminal', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      await h.controller.finishEarly();
      await h.controller.safeExitFromError();
      expect(h.controller.terminalIntent, TerminalIntent.earlyFinish);
      expect(h.controller.terminalFuture, isNotNull);
      final before = h.controller.session;
      h.controller.markSetDone(weightKg: 100, reps: 10);
      expect(h.controller.session.progressSetIndex, before.progressSetIndex);
    });
  });

  group('G10 — Terminal mutator guards', () {
    test('post-terminal mutators no-op', () async {
      final h = _Harness();
      h.controller.startSession([_ex(id: 'ex', sets: 3)]);
      await h.controller.finishEarly();
      final before = h.controller.session;

      h.controller.markSetDone(weightKg: 100, reps: 10);
      h.controller.skipExercise();
      h.controller.skipRest();
      h.controller.pause();
      h.controller.resume();
      h.controller.tick();
      h.controller.goToPreviousExercise();
      h.controller.goToNextExercise();

      expect(h.controller.session.progressSetIndex, before.progressSetIndex);
      expect(h.controller.session.status, before.status);
    });

    test('finishEarly post-terminal returns same Future', () async {
      final h = _Harness();
      h.controller.startSession([_ex()]);
      final f1 = h.controller.finishEarly();
      await f1;
      final f2 = h.controller.finishEarly();
      expect(identical(f1, f2), isTrue);
    });
  });

  group('G11 — Save state machine', () {
    test('initial state notSaved', () {
      final h = _Harness();
      expect(h.controller.saveState, SaveState.notSaved);
    });

    test('markSaving from notSaved → saving', () {
      final h = _Harness();
      h.controller.markSaving();
      expect(h.controller.saveState, SaveState.saving);
    });

    test('markSaving from saving → no-op', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaving();
      expect(h.controller.saveState, SaveState.saving);
    });

    test('markSaving from saved → no-op', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaved();
      h.controller.markSaving();
      expect(h.controller.saveState, SaveState.saved);
    });

    test('markSaved from saving → saved', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaved();
      expect(h.controller.saveState, SaveState.saved);
    });

    test('markSaved from notSaved → no-op', () {
      final h = _Harness();
      h.controller.markSaved();
      expect(h.controller.saveState, SaveState.notSaved);
    });

    test('markSaved from saved → no-op', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaved();
      h.controller.markSaved();
      expect(h.controller.saveState, SaveState.saved);
    });

    test('markNotSaved from saving → notSaved', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markNotSaved();
      expect(h.controller.saveState, SaveState.notSaved);
    });

    test('markNotSaved from notSaved → no-op', () {
      final h = _Harness();
      h.controller.markNotSaved();
      expect(h.controller.saveState, SaveState.notSaved);
    });

    test('markNotSaved from saved → no-op', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaved();
      h.controller.markNotSaved();
      expect(h.controller.saveState, SaveState.saved);
    });

    test('full happy path: notSaved → saving → saved', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markSaved();
      expect(h.controller.saveState, SaveState.saved);
    });

    test('full failure path: notSaved → saving → notSaved', () {
      final h = _Harness();
      h.controller.markSaving();
      h.controller.markNotSaved();
      expect(h.controller.saveState, SaveState.notSaved);
    });
  });

  group('G12 — Clock + service integration', () {
    test('injected clock advances deadline checks', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 90));
      expect(h.controller.remainingRest, Duration.zero);
    });

    test('remainingRest before deadline returns correct duration', () {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 80, reps: 8);
      h.advance(const Duration(seconds: 30));
      expect(h.controller.remainingRest, const Duration(seconds: 60));
    });
  });


  group('G11 — Rest notification lifecycle', () {
    test('completed set schedules the absolute rest deadline', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 50, reps: 8);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.resting);
      expect(h.notification.scheduleCount, 1);
      expect(h.notification.scheduledDeadlines.single,
          h.now.add(const Duration(seconds: 90)));
    });

    test('Skip Rest cancels the pending notification', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 50, reps: 8);
      h.controller.skipRest();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.active);
      expect(h.notification.cancelCount, 1);
    });

    test('pause cancels and resume schedules the remaining rest', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 50, reps: 8);
      h.advance(const Duration(seconds: 15));
      h.controller.pause();
      await Future<void>.delayed(Duration.zero);
      expect(h.notification.cancelCount, 1);
      h.advance(const Duration(seconds: 10));
      h.controller.resume();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.resting);
      expect(h.notification.scheduleCount, 2);
      expect(h.notification.scheduledDeadlines.last,
          h.now.add(const Duration(seconds: 75)));
    });

    test('natural rest expiry cancels the pending notification', () async {
      final h = _Harness();
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 50, reps: 8);
      h.advance(const Duration(seconds: 91));
      h.controller.tick();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.active);
      expect(h.notification.cancelCount, 1);
    });

    test('notification scheduling failure does not block the workout', () async {
      final h = _Harness();
      h.notification.throwOnSchedule = true;
      h.controller.startSession([_ex(sets: 3)]);
      h.controller.markSetDone(weightKg: 50, reps: 8);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.resting);
      expect(h.controller.remainingRest, const Duration(seconds: 90));
    });

    test('skipping an exercise schedules the exercise rest duration', () async {
      final h = _Harness();
      h.controller.startSession([
        _ex(id: 'one', restExs: const Duration(seconds: 120)),
        _ex(id: 'two'),
      ]);
      h.controller.skipExercise();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.status, PlayerState.resting);
      expect(h.notification.scheduledDeadlines.single,
          h.now.add(const Duration(seconds: 120)));
    });
  });

}
