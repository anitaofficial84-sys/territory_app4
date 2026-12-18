import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/session_state.dart';

// ---------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------

SessionExercise _exercise({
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

CompletedSet _set({
  int number = 1,
  double weight = 80,
  int reps = 5,
  double? rpe,
  bool warmup = false,
}) =>
    CompletedSet(
      setNumber: number,
      weightKg: weight,
      reps: reps,
      rpe: rpe,
      warmup: warmup,
    );

WorkoutSession _session({
  String id = 'session_test_a',
  DateTime? started,
  List<SessionExercise>? exercises,
  Map<String, List<CompletedSet>> completed = const {},
  Set<String> skipped = const {},
  PlayerState status = PlayerState.idle,
  int progressEx = 0,
  int progressSet = 0,
  int viewingEx = 0,
  DateTime? restEndsAt,
  Duration? pausedRemaining,
  DateTime? finishedAt,
}) =>
    WorkoutSession(
      sessionId: id,
      startedAt: started ?? DateTime(2026, 1, 1),
      exercises: exercises ?? [_exercise()],
      completedByExerciseId: completed,
      skippedExerciseIds: skipped,
      status: status,
      progressExerciseIndex: progressEx,
      progressSetIndex: progressSet,
      viewingExerciseIndex: viewingEx,
      restEndsAt: restEndsAt,
      pausedRemaining: pausedRemaining,
      finishedAt: finishedAt,
    );

// ---------------------------------------------------------------------

void main() {
  group('SessionIdGenerator', () {
    test('T1 sequential IDs from same generator are distinct', () {
      final gen =
          FallbackSessionIdGenerator(processRandomPrefix: 'deadbeef');
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final ids = List.generate(1000, (_) => gen.generate(now));
      expect(ids.toSet(), hasLength(1000));
    });

    test('T1b distinct injected prefixes produce distinct IDs', () {
      final genA =
          FallbackSessionIdGenerator(processRandomPrefix: 'aaaaaaaa');
      final genB =
          FallbackSessionIdGenerator(processRandomPrefix: 'bbbbbbbb');
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      expect(genA.generate(now), isNot(genB.generate(now)));
    });

    test('T1c shared factory returns identical instance', () {
      final g1 = SessionIdGeneratorFactory.shared;
      final g2 = SessionIdGeneratorFactory.shared;
      expect(identical(g1, g2), isTrue);
    });

    test('T1d invalid prefixes rejected', () {
      expect(
        () => FallbackSessionIdGenerator(processRandomPrefix: 'DEADBEEF'),
        throwsArgumentError,
        reason: 'uppercase rejected',
      );
      expect(
        () => FallbackSessionIdGenerator(processRandomPrefix: 'deadbee'),
        throwsArgumentError,
        reason: '7 chars (too short)',
      );
      expect(
        () => FallbackSessionIdGenerator(processRandomPrefix: 'deadbeef0'),
        throwsArgumentError,
        reason: '9 chars (too long)',
      );
      expect(
        () => FallbackSessionIdGenerator(processRandomPrefix: 'deadbeez'),
        throwsArgumentError,
        reason: 'non-hex char',
      );
    });

    test('T1e clock injection affects timestamp portion', () {
      final gen =
          FallbackSessionIdGenerator(processRandomPrefix: 'deadbeef');
      final a = gen.generate(DateTime(2026, 1, 1, 12, 0, 0));
      final b = gen.generate(DateTime(2026, 1, 1, 12, 0, 1));
      // Same prefix, different clock → different middle segment
      expect(a, isNot(b));
    });

    test('T1f counter monotonically increases without reset', () {
      final gen =
          FallbackSessionIdGenerator(processRandomPrefix: 'deadbeef');
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final id1 = gen.generate(now);
      final id2 = gen.generate(now);
      final id3 = gen.generate(now);
      String counter(String id) => id.split('_').last;
      expect(counter(id1), '0000');
      expect(counter(id2), '0001');
      expect(counter(id3), '0002');
    });
  });

  group('PlayerState', () {
    test('E1 has exactly 5 values', () {
      expect(PlayerState.values.length, 5);
    });

    test('E2 contains expected values', () {
      expect(
        PlayerState.values,
        containsAll([
          PlayerState.idle,
          PlayerState.active,
          PlayerState.resting,
          PlayerState.paused,
          PlayerState.summary,
        ]),
      );
    });
  });

  group('SessionExercise', () {
    test('SE1 construction round-trips all fields', () {
      final e = _exercise();
      expect(e.exerciseId, 'bb_bench_press');
      expect(e.displayName, 'Bench Press');
      expect(e.targetReps, 8);
      expect(e.plannedSets, 3);
      expect(e.restBetweenSets, const Duration(seconds: 90));
      expect(e.restBetweenExercises, const Duration(seconds: 120));
    });

    test('SE2 empty exerciseId rejected', () {
      expect(() => _exercise(id: ''), throwsA(isA<AssertionError>()));
    });

    test('SE3 empty displayName rejected', () {
      expect(() => _exercise(name: ''), throwsA(isA<AssertionError>()));
    });

    test('SE4 targetReps = 0 rejected', () {
      expect(() => _exercise(reps: 0), throwsA(isA<AssertionError>()));
    });

    test('SE5 plannedSets = 0 rejected', () {
      expect(() => _exercise(sets: 0), throwsA(isA<AssertionError>()));
    });

    test('SE6 negative Duration constructs (validation at creation boundary)',
        () {
      // Model does NOT validate Duration — see class doc.
      final e = _exercise(
        restSets: const Duration(seconds: -1),
        restExs: const Duration(seconds: -1),
      );
      expect(e.restBetweenSets, const Duration(seconds: -1));
      expect(e.restBetweenExercises, const Duration(seconds: -1));
    });

    test('SE7 zero Duration allowed', () {
      final e = _exercise(
        restSets: Duration.zero,
        restExs: Duration.zero,
      );
      expect(e.restBetweenSets, Duration.zero);
      expect(e.restBetweenExercises, Duration.zero);
    });
  });

  group('CompletedSet', () {
    test('CS1 construction round-trips all fields', () {
      final s = _set(number: 2, weight: 100, reps: 5, rpe: 8.5, warmup: true);
      expect(s.setNumber, 2);
      expect(s.weightKg, 100);
      expect(s.reps, 5);
      expect(s.rpe, 8.5);
      expect(s.warmup, isTrue);
    });

    test('CS2 rpe defaults to null', () {
      expect(_set().rpe, isNull);
    });

    test('CS3 setNumber = 0 rejected', () {
      expect(() => _set(number: 0), throwsA(isA<AssertionError>()));
    });

    test('CS4 negative weightKg rejected', () {
      expect(() => _set(weight: -1), throwsA(isA<AssertionError>()));
    });

    test('CS5 reps = 0 rejected', () {
      expect(() => _set(reps: 0), throwsA(isA<AssertionError>()));
    });

    test('CS6 warmup defaults to false', () {
      expect(_set().warmup, isFalse);
    });
  });

  group('WorkoutSession', () {
    test('WS1 minimum construction uses defaults', () {
      final s = _session();
      expect(s.status, PlayerState.idle);
      expect(s.completedByExerciseId, isEmpty);
      expect(s.skippedExerciseIds, isEmpty);
      expect(s.progressExerciseIndex, 0);
      expect(s.progressSetIndex, 0);
      expect(s.viewingExerciseIndex, 0);
      expect(s.restEndsAt, isNull);
      expect(s.pausedRemaining, isNull);
      expect(s.finishedAt, isNull);
      expect(s.isViewingHistory, isFalse);
    });

    test('WS2 full construction round-trips', () {
      final started = DateTime(2026, 1, 1, 10, 0);
      final rest = DateTime(2026, 1, 1, 10, 5);
      final finished = DateTime(2026, 1, 1, 11, 0);
      final s = _session(
        id: 'sess_xyz',
        started: started,
        completed: {
          'bb_bench_press': [_set()],
        },
        skipped: {'bb_squat'},
        status: PlayerState.summary,
        progressEx: 0,
        progressSet: 0,
        viewingEx: 0,
        restEndsAt: rest,
        pausedRemaining: const Duration(seconds: 30),
        finishedAt: finished,
      );
      expect(s.sessionId, 'sess_xyz');
      expect(s.startedAt, started);
      expect(s.completedByExerciseId['bb_bench_press'], hasLength(1));
      expect(s.skippedExerciseIds, contains('bb_squat'));
      expect(s.status, PlayerState.summary);
      expect(s.restEndsAt, rest);
      expect(s.pausedRemaining, const Duration(seconds: 30));
      expect(s.finishedAt, finished);
    });

    test('WS3 empty sessionId rejected', () {
      expect(() => _session(id: ''), throwsA(isA<AssertionError>()));
    });

    test('WS4 empty exercises rejected', () {
      expect(
        () => _session(exercises: const []),
        throwsA(isA<AssertionError>()),
      );
    });

    test('WS5 isViewingHistory false when viewing == progress', () {
      final s = _session(progressEx: 1, viewingEx: 1);
      expect(s.isViewingHistory, isFalse);
    });

    test('WS6 isViewingHistory true when viewing < progress', () {
      final s = _session(progressEx: 2, viewingEx: 0);
      expect(s.isViewingHistory, isTrue);
    });

    test('WS7 copyWith preserves unmodified fields', () {
      final s = _session(
        id: 'sess_a',
        completed: {
          'bb_bench_press': [_set()],
        },
        skipped: {'bb_squat'},
        status: PlayerState.active,
        progressEx: 1,
        progressSet: 2,
        viewingEx: 1,
      );
      final s2 = s.copyWith(status: PlayerState.paused);
      expect(s2.status, PlayerState.paused);
      expect(s2.sessionId, s.sessionId);
      expect(s2.completedByExerciseId, same(s.completedByExerciseId));
      expect(s2.skippedExerciseIds, same(s.skippedExerciseIds));
      expect(s2.progressExerciseIndex, s.progressExerciseIndex);
      expect(s2.progressSetIndex, s.progressSetIndex);
    });

    test('WS8 copyWith no args returns equivalent session', () {
      final s = _session(
        id: 'sess_a',
        status: PlayerState.active,
        progressEx: 1,
      );
      final s2 = s.copyWith();
      expect(s2.sessionId, s.sessionId);
      expect(s2.startedAt, s.startedAt);
      expect(s2.status, s.status);
      expect(s2.progressExerciseIndex, s.progressExerciseIndex);
    });

    test('WS9 copyWith replaces nested maps cleanly', () {
      final s = _session(
        completed: {
          'bb_bench_press': [_set()],
        },
      );
      final newSets = [_set(), _set(number: 2)];
      final s2 = s.copyWith(
        completedByExerciseId: {'bb_bench_press': newSets},
      );
      expect(s2.completedByExerciseId['bb_bench_press'], same(newSets));
      expect(s.exercises, same(s2.exercises));
    });

    test('WS10 copyWith clearRestEndsAt sets to null', () {
      final s = _session(restEndsAt: DateTime(2026, 1, 1, 0, 1, 30));
      final s2 = s.copyWith(clearRestEndsAt: true);
      expect(s2.restEndsAt, isNull);
      expect(s2.sessionId, s.sessionId);
    });

    test('WS11 copyWith clearPausedRemaining sets to null', () {
      final s = _session(pausedRemaining: const Duration(seconds: 45));
      final s2 = s.copyWith(clearPausedRemaining: true);
      expect(s2.pausedRemaining, isNull);
    });

    test('WS12 copyWith clearFinishedAt sets to null', () {
      final s = _session(finishedAt: DateTime(2026, 1, 1, 1, 0));
      final s2 = s.copyWith(clearFinishedAt: true);
      expect(s2.finishedAt, isNull);
    });

    test('WS13 copyWith rejects simultaneous value and clear', () {
      final s = _session();
      expect(
        () => s.copyWith(
          restEndsAt: DateTime(2026, 1, 1, 1, 0),
          clearRestEndsAt: true,
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('WS14 duplicate exercise IDs rejected (release-safe ArgumentError)',
        () {
      final dup = _exercise();
      expect(
        () => _session(exercises: [dup, dup]),
        throwsArgumentError,
      );
    });
  });

  group('Const-constructibility', () {
    test('C1 SessionExercise const-constructible', () {
      const e = SessionExercise(
        exerciseId: 'bb_bench_press',
        displayName: 'Bench Press',
        targetReps: 8,
        plannedSets: 3,
        restBetweenSets: Duration(seconds: 90),
        restBetweenExercises: Duration(seconds: 120),
      );
      expect(e.targetReps, 8);
      expect(e.plannedSets, 3);
    });

    test('C2 CompletedSet const-constructible', () {
      const s = CompletedSet(setNumber: 1, weightKg: 80, reps: 5);
      expect(s.weightKg, 80);
      expect(s.reps, 5);
      expect(s.warmup, isFalse);
    });

    test('C3 WorkoutSession non-const construction smoke test', () {
      final session = WorkoutSession(
        sessionId: 'session_a',
        startedAt: DateTime(2026, 1, 1),
        exercises: [_exercise()],
      );
      expect(session.status, PlayerState.idle);
      expect(session.completedByExerciseId, isEmpty);
      expect(session.isViewingHistory, isFalse);
    });
  });
}
