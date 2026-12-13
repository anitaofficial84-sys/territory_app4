/// Session data models for the workout player.
///
/// ## Assertion usage
///
/// All `assert(...)` statements in this file are development-time
/// invariants. Dart strips asserts in release builds (unless explicitly
/// enabled). These are NOT a runtime validation or security boundary.
/// Callers are expected to provide valid inputs; the asserts catch
/// programming errors during development and CI.
///
/// ## Immutable ownership contract
///
/// The collections in [WorkoutSession] (`exercises`,
/// `completedByExerciseId`, `skippedExerciseIds`) are treated as
/// immutable ownership after construction. Callers MUST NOT mutate the
/// original collections after passing them. This class does not perform
/// defensive deep copies. All session updates must go through
/// [WorkoutSession.copyWith], which returns a new instance.
library;

import 'dart:math';

/// Current state of the workout player.
enum PlayerState {
  idle,
  active,
  resting,
  paused,
  summary,
}

/// Immutable snapshot of a single exercise within a session.
///
/// ## Duration validation limitation
///
/// [restBetweenSets] and [restBetweenExercises] are NOT validated for
/// non-negativity in this const constructor. Dart's `Duration` comparison
/// operators are not guaranteed to be const-evaluable, so including these
/// checks would break const-constructibility.
///
/// **Validation contract:** creation-boundary code (2A.3 selection screen)
/// MUST validate `restBetweenSets >= Duration.zero` and
/// `restBetweenExercises >= Duration.zero` before constructing a
/// [SessionExercise].
class SessionExercise {
  const SessionExercise({
    required this.exerciseId,
    required this.displayName,
    required this.targetReps,
    required this.plannedSets,
    required this.restBetweenSets,
    required this.restBetweenExercises,
  })  : assert(exerciseId.length > 0),
        assert(displayName.length > 0),
        assert(targetReps > 0),
        assert(plannedSets > 0);

  /// Catalogue ID. Session-only; NOT persisted to workout JSON.
  final String exerciseId;

  /// Display name snapshot. Persisted to `ExerciseEntry.name`.
  final String displayName;

  /// Reps target per set. Reps-only in v1.
  final int targetReps;

  /// Number of planned sets.
  final int plannedSets;

  /// Rest between sets of this exercise.
  final Duration restBetweenSets;

  /// Rest between this exercise's last set and the next exercise's first set.
  final Duration restBetweenExercises;
}

/// Immutable record of a completed set.
class CompletedSet {
  const CompletedSet({
    required this.setNumber,
    required this.weightKg,
    required this.reps,
    this.rpe,
    this.warmup = false,
  })  : assert(setNumber >= 1),
        assert(weightKg >= 0),
        assert(reps >= 1);

  /// 1-indexed set number within the exercise.
  final int setNumber;

  /// Weight in kg (0 allowed for bodyweight exercises).
  final double weightKg;

  /// Reps completed (`>= 1`).
  final int reps;

  /// Optional RPE (null when not provided).
  final double? rpe;

  /// Warmup flag.
  final bool warmup;
}

/// Immutable snapshot of an in-progress or completed workout session.
///
/// **Invariant:** each [SessionExercise.exerciseId] in [exercises] is
/// unique. This guarantees that [completedByExerciseId] and
/// [skippedExerciseIds] — both keyed by exerciseId — never collide.
/// Duplicate exercise IDs are rejected with [ArgumentError] in both debug
/// and release builds.
class WorkoutSession {
  WorkoutSession({
    required this.sessionId,
    required this.startedAt,
    required this.exercises,
    this.completedByExerciseId = const {},
    this.skippedExerciseIds = const {},
    this.status = PlayerState.idle,
    this.progressExerciseIndex = 0,
    this.progressSetIndex = 0,
    this.viewingExerciseIndex = 0,
    this.restEndsAt,
    this.pausedRemaining,
    this.finishedAt,
  })  : assert(sessionId.length > 0),
        assert(exercises.length > 0),
        assert(progressExerciseIndex >= 0),
        assert(progressSetIndex >= 0),
        assert(viewingExerciseIndex >= 0) {
    // Release-safe correctness invariant — runs in debug AND release.
    // Duplicate exercise IDs would collide on completedByExerciseId and
    // skippedExerciseIds map keys → data corruption.
    if (!_exercisesHaveUniqueIds(exercises)) {
      throw ArgumentError(
        'WorkoutSession.exercises must have unique exerciseId values',
      );
    }
  }

  static bool _exercisesHaveUniqueIds(List<SessionExercise> exercises) {
    final seen = <String>{};
    for (final e in exercises) {
      if (!seen.add(e.exerciseId)) return false;
    }
    return true;
  }

  /// Stable, unique session ID — used as `Workout.id` on save.
  final String sessionId;

  /// Session start timestamp.
  final DateTime startedAt;

  /// Ordered exercise snapshots.
  final List<SessionExercise> exercises;

  /// Completed sets per exercise ID. Only exercises with completed sets
  /// appear as keys.
  final Map<String, List<CompletedSet>> completedByExerciseId;

  /// Exercise IDs explicitly skipped by the user (whole-exercise skip).
  final Set<String> skippedExerciseIds;

  /// Current player state.
  final PlayerState status;

  /// Exercise index of actual workout progression.
  final int progressExerciseIndex;

  /// Set index within `exercises[progressExerciseIndex]`.
  final int progressSetIndex;

  /// Exercise index currently displayed (may differ from
  /// [progressExerciseIndex] when viewing history).
  final int viewingExerciseIndex;

  /// Rest deadline timestamp (set while resting or paused-from-resting).
  final DateTime? restEndsAt;

  /// Remaining rest snapshot at pause time (set while paused-from-resting).
  final Duration? pausedRemaining;

  /// Terminal timestamp (null while running).
  final DateTime? finishedAt;

  /// True when the viewing cursor differs from the progress cursor.
  bool get isViewingHistory =>
      viewingExerciseIndex != progressExerciseIndex;

  /// Returns a new instance with the given fields replaced.
  ///
  /// Nullable fields ([restEndsAt], [pausedRemaining], [finishedAt]) are
  /// preserved when their argument is null. Use the corresponding
  /// `clear*` flag to explicitly set them to null. Supplying both a value
  /// and the matching `clear*` flag raises an assertion in debug builds.
  WorkoutSession copyWith({
    String? sessionId,
    DateTime? startedAt,
    List<SessionExercise>? exercises,
    Map<String, List<CompletedSet>>? completedByExerciseId,
    Set<String>? skippedExerciseIds,
    PlayerState? status,
    int? progressExerciseIndex,
    int? progressSetIndex,
    int? viewingExerciseIndex,
    DateTime? restEndsAt,
    bool clearRestEndsAt = false,
    Duration? pausedRemaining,
    bool clearPausedRemaining = false,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
  }) {
    assert(
      !(clearRestEndsAt && restEndsAt != null),
      'Provide either restEndsAt or clearRestEndsAt=true, not both',
    );
    assert(
      !(clearPausedRemaining && pausedRemaining != null),
      'Provide either pausedRemaining or clearPausedRemaining=true, not both',
    );
    assert(
      !(clearFinishedAt && finishedAt != null),
      'Provide either finishedAt or clearFinishedAt=true, not both',
    );

    return WorkoutSession(
      sessionId: sessionId ?? this.sessionId,
      startedAt: startedAt ?? this.startedAt,
      exercises: exercises ?? this.exercises,
      completedByExerciseId:
          completedByExerciseId ?? this.completedByExerciseId,
      skippedExerciseIds: skippedExerciseIds ?? this.skippedExerciseIds,
      status: status ?? this.status,
      progressExerciseIndex:
          progressExerciseIndex ?? this.progressExerciseIndex,
      progressSetIndex: progressSetIndex ?? this.progressSetIndex,
      viewingExerciseIndex:
          viewingExerciseIndex ?? this.viewingExerciseIndex,
      restEndsAt:
          clearRestEndsAt ? null : (restEndsAt ?? this.restEndsAt),
      pausedRemaining: clearPausedRemaining
          ? null
          : (pausedRemaining ?? this.pausedRemaining),
      finishedAt:
          clearFinishedAt ? null : (finishedAt ?? this.finishedAt),
    );
  }
}

/// Generates stable session IDs.
abstract class SessionIdGenerator {
  String generate(DateTime now);
}

/// Fallback session ID generator — uses process prefix + timestamp +
/// monotonic counter. Collision-resistant within a single process;
/// probabilistically unique across processes.
///
/// **Collision caveat:** the 32-bit random process prefix means that
/// cross-process collisions are possible (birthday-bound risk). For
/// Phase 2 scope (single-device sessions), this is acceptable. If
/// multi-device session sync is ever added, switch to UUID v4.
class FallbackSessionIdGenerator implements SessionIdGenerator {
  FallbackSessionIdGenerator({required String processRandomPrefix})
      : _processRandom = _validatePrefix(processRandomPrefix);

  final String _processRandom;
  int _counter = 0;

  static String _validatePrefix(String prefix) {
    if (!RegExp(r'^[0-9a-f]{8}$').hasMatch(prefix)) {
      throw ArgumentError(
        'processRandomPrefix must be 8 lowercase hex chars, got: "$prefix"',
      );
    }
    return prefix;
  }

  @override
  String generate(DateTime now) {
    final us = now.microsecondsSinceEpoch;
    final c = (_counter++).toRadixString(36).padLeft(4, '0');
    return 'session_${_processRandom}_${us}_${c}';
  }
}

/// Process-scope shared ID generator. MUST be used by all sessions in the
/// process so that counter uniqueness holds. Tests inject their own
/// generators (do NOT reset this singleton).
class SessionIdGeneratorFactory {
  static final FallbackSessionIdGenerator shared =
      FallbackSessionIdGenerator(processRandomPrefix: _generateProcessPrefix());

  static String _generateProcessPrefix() {
    final v = Random.secure().nextInt(0x100000000);
    return v.toRadixString(16).padLeft(8, '0');
  }

  const SessionIdGeneratorFactory._();
}
