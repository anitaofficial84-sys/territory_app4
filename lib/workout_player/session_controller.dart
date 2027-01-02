import 'dart:async';

import 'package:flutter/foundation.dart';

import 'session_state.dart';

/// Minimal contract for cancelling a scheduled rest notification.
abstract class RestNotificationCanceller {
  Future<void> cancelRestNotification();
}

/// Contract for scheduling and cancelling the current rest-complete alert.
abstract class RestNotificationScheduler extends RestNotificationCanceller {
  Future<void> scheduleRestNotification(DateTime deadline);
}

/// Minimal contract for stopping the rest timer ticker.
abstract class RestTimerStopper {
  Future<void> stop();
}

/// Contract for keeping the screen awake during an active workout.
///
/// Implementations must be safe to call repeatedly. The controller acquires
/// on start/resume and releases on pause or terminal cleanup.
abstract class ScreenWakelockReleaser {
  Future<void> acquire();
  Future<void> release();
}

enum TerminalIntent { naturalCompletion, earlyFinish }

enum SaveState { notSaved, saving, saved }

/// Controller for a single workout session.
///
/// ## Save state transitions
///
/// Valid: `notSaved → saving → (saved | notSaved)`.
/// All other transitions are silent no-ops (idempotent).
///
/// [markSaving], [markSaved], [markNotSaved] are called by the save
/// flow in 2A.4. External code should not call them directly.
///
/// ## History view interaction with terminal
///
/// `_maybeTransitionToSummary()` contains a defensive branch
/// (`if (s.isViewingHistory) return;`) that defers summary while
/// viewing history. In current public API this branch is unreachable:
/// terminal claim paths are guarded against history view, and
/// navigation is guarded after terminal claim. The branch is defensive
/// for future API changes and is not claimed as tested user behavior.
class WorkoutSessionController extends ChangeNotifier {
  WorkoutSessionController({
    DateTime Function()? now,
    SessionIdGenerator? idGenerator,
    RestNotificationCanceller? notificationCanceller,
    RestNotificationScheduler? notificationScheduler,
    RestTimerStopper? timerStopper,
    ScreenWakelockReleaser? wakelockReleaser,
  })  : _now = now ?? DateTime.now,
        _idGen = idGenerator ?? SessionIdGeneratorFactory.shared,
        _notificationCanceller = notificationCanceller,
        _notificationScheduler = notificationScheduler,
        _timerStopper = timerStopper,
        _wakelockReleaser = wakelockReleaser;

  final DateTime Function() _now;
  final SessionIdGenerator _idGen;
  final RestNotificationCanceller? _notificationCanceller;
  final RestNotificationScheduler? _notificationScheduler;
  final RestTimerStopper? _timerStopper;
  final ScreenWakelockReleaser? _wakelockReleaser;

  WorkoutSession? _session;
  SaveState _saveState = SaveState.notSaved;

  TerminalIntent? _terminalIntent;
  Future<void>? _terminalOperation;
  Future<void>? _cleanupFuture;
  bool _summaryTransitioned = false;
  bool _readyForSummary = false;
  bool _disposed = false;
  PlayerState _priorStatus = PlayerState.idle;

  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    super.dispose();
  }

  WorkoutSession get session {
    final s = _session;
    if (s == null) {
      throw StateError('startSession() has not been called');
    }
    return s;
  }

  PlayerState get status => _session?.status ?? PlayerState.idle;
  SaveState get saveState => _saveState;
  bool get isViewingHistory => _session?.isViewingHistory ?? false;
  TerminalIntent? get terminalIntent => _terminalIntent;
  Future<void>? get terminalFuture => _terminalOperation;

  bool get _isTerminal => _terminalOperation != null;

  Duration get remainingRest {
    final s = _session;
    if (s == null) return Duration.zero;
    if (s.status == PlayerState.paused && s.pausedRemaining != null) {
      return s.pausedRemaining!;
    }
    if (s.restEndsAt == null) return Duration.zero;
    final r = s.restEndsAt!.difference(_now());
    return r.isNegative ? Duration.zero : r;
  }

  // ---------------------------------------------------------------------
  // Save state machine
  // ---------------------------------------------------------------------

  void markSaving() {
    if (_saveState != SaveState.notSaved) return;
    _saveState = SaveState.saving;
    notifyListeners();
  }

  void markSaved() {
    if (_saveState != SaveState.saving) return;
    _saveState = SaveState.saved;
    notifyListeners();
  }

  void markNotSaved() {
    if (_saveState != SaveState.saving) return;
    _saveState = SaveState.notSaved;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Session lifecycle
  // ---------------------------------------------------------------------

  void startSession(List<SessionExercise> exercises) {
    if (_isTerminal) return;

    if (_session != null) {
      throw StateError('startSession() called after session already started');
    }

    if (exercises.isEmpty) {
      throw ArgumentError.value(exercises, 'exercises', 'must be non-empty');
    }

    final seenIds = <String>{};
    for (var i = 0; i < exercises.length; i++) {
      final e = exercises[i];
      if (e.exerciseId.isEmpty) {
        throw ArgumentError.value(
            e.exerciseId, 'exercises[$i].exerciseId', 'must be non-empty');
      }
      if (e.displayName.isEmpty) {
        throw ArgumentError.value(
            e.displayName, 'exercises[$i].displayName', 'must be non-empty');
      }
      if (e.targetReps <= 0) {
        throw ArgumentError.value(
            e.targetReps, 'exercises[$i].targetReps', 'must be > 0');
      }
      if (e.plannedSets <= 0) {
        throw ArgumentError.value(
            e.plannedSets, 'exercises[$i].plannedSets', 'must be > 0');
      }
      if (e.restBetweenSets < Duration.zero) {
        throw ArgumentError.value(e.restBetweenSets,
            'exercises[$i].restBetweenSets', 'must be >= 0');
      }
      if (e.restBetweenExercises < Duration.zero) {
        throw ArgumentError.value(e.restBetweenExercises,
            'exercises[$i].restBetweenExercises', 'must be >= 0');
      }
      if (!seenIds.add(e.exerciseId)) {
        throw ArgumentError.value(e.exerciseId, 'exercises[$i].exerciseId',
            'duplicate exerciseId — all IDs must be unique');
      }
    }

    final startedAt = _now();
    final sessionId = _idGen.generate(startedAt);

    _session = WorkoutSession(
      sessionId: sessionId,
      startedAt: startedAt,
      exercises: exercises,
      status: PlayerState.active,
    );

    unawaited(_acquireScreenWakelock());
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Progression mutators
  // ---------------------------------------------------------------------

  void markSetDone({
    required double weightKg,
    required int reps,
    double? rpe,
    bool warmup = false,
  }) {
    if (_isTerminal) return;
    if (isViewingHistory) return;
    if (_session?.status != PlayerState.active) return;

    if (reps <= 0) {
      throw ArgumentError.value(reps, 'reps', 'must be > 0');
    }
    if (!weightKg.isFinite || weightKg < 0) {
      throw ArgumentError.value(weightKg, 'weightKg',
          'must be finite and >= 0');
    }
    if (rpe != null && (!rpe.isFinite || rpe < 0 || rpe > 10)) {
      throw ArgumentError.value(rpe, 'rpe', 'must be finite and in [0, 10]');
    }

    final s = _session!;
    final ex = s.exercises[s.progressExerciseIndex];
    final setNumber = s.progressSetIndex + 1;

    final newSet = CompletedSet(
      setNumber: setNumber,
      weightKg: weightKg,
      reps: reps,
      rpe: rpe,
      warmup: warmup,
    );

    final updatedSets = <CompletedSet>[
      ...(s.completedByExerciseId[ex.exerciseId] ?? const []),
      newSet,
    ];
    final updatedMap = Map<String, List<CompletedSet>>.from(
        s.completedByExerciseId)
      ..[ex.exerciseId] = updatedSets;

    final isLastSetOfExercise = setNumber >= ex.plannedSets;
    final isLastExercise = s.progressExerciseIndex == s.exercises.length - 1;
    final isLastSetOverall = isLastSetOfExercise && isLastExercise;

    if (isLastSetOverall) {
      _session = s.copyWith(completedByExerciseId: updatedMap);
      notifyListeners();
      unawaited(_onFinalSetComplete());
      return;
    }

    if (isLastSetOfExercise) {
      final nextExIndex = s.progressExerciseIndex + 1;
      _session = s.copyWith(
        completedByExerciseId: updatedMap,
        progressExerciseIndex: nextExIndex,
        progressSetIndex: 0,
        viewingExerciseIndex: nextExIndex,
        status: PlayerState.resting,
        restEndsAt: _now().add(ex.restBetweenExercises),
      );
      unawaited(_scheduleRestNotification());
      notifyListeners();
      return;
    }

    _session = s.copyWith(
      completedByExerciseId: updatedMap,
      progressSetIndex: s.progressSetIndex + 1,
      status: PlayerState.resting,
      restEndsAt: _now().add(ex.restBetweenSets),
    );
    unawaited(_scheduleRestNotification());
    notifyListeners();
  }

  void skipExercise() {
    if (_isTerminal) return;
    if (isViewingHistory) return;
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.active) return;

    final ex = s.exercises[s.progressExerciseIndex];
    final newSkipped = Set<String>.from(s.skippedExerciseIds)
      ..add(ex.exerciseId);

    final isLastExercise = s.progressExerciseIndex == s.exercises.length - 1;

    if (isLastExercise) {
      _session = s.copyWith(skippedExerciseIds: newSkipped);
      notifyListeners();
      unawaited(_onFinalSetComplete());
      return;
    }

    final nextIndex = s.progressExerciseIndex + 1;
    _session = s.copyWith(
      skippedExerciseIds: newSkipped,
      progressExerciseIndex: nextIndex,
      progressSetIndex: 0,
      viewingExerciseIndex: nextIndex,
      status: PlayerState.resting,
      restEndsAt: _now().add(ex.restBetweenExercises),
    );
    unawaited(_scheduleRestNotification());
    notifyListeners();
  }

  void skipRest() {
    if (_isTerminal) return;
    if (isViewingHistory) return;
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.resting) return;

    _session = s.copyWith(
      status: PlayerState.active,
      clearRestEndsAt: true,
    );
    unawaited(_cancelRestNotification());
    notifyListeners();
  }

  void pause() {
    if (_isTerminal) return;
    if (isViewingHistory) return;
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.active && s.status != PlayerState.resting) {
      return;
    }

    _priorStatus = s.status;

    if (s.status == PlayerState.resting && s.restEndsAt != null) {
      final r = s.restEndsAt!.difference(_now());
      final clamped = r.isNegative ? Duration.zero : r;
      _session = s.copyWith(
        status: PlayerState.paused,
        pausedRemaining: clamped,
        clearRestEndsAt: true,
      );
      unawaited(_cancelRestNotification());
    } else {
      _session = s.copyWith(
        status: PlayerState.paused,
        clearPausedRemaining: true,
      );
    }
    unawaited(_releaseScreenWakelock());
    notifyListeners();
  }

  void resume() {
    if (_isTerminal) return;
    if (isViewingHistory) return;
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.paused) return;
    if (_priorStatus != PlayerState.active &&
        _priorStatus != PlayerState.resting) {
      return;
    }

    unawaited(_acquireScreenWakelock());
    if (_priorStatus == PlayerState.resting && s.pausedRemaining != null) {
      if (s.pausedRemaining == Duration.zero) {
        _session = s.copyWith(
          status: _priorStatus,
          clearPausedRemaining: true,
        );
        _advanceFromRest();
        notifyListeners();
      } else {
        final newDeadline = _now().add(s.pausedRemaining!);
        _session = s.copyWith(
          status: PlayerState.resting,
          restEndsAt: newDeadline,
          clearPausedRemaining: true,
        );
        unawaited(_scheduleRestNotification());
        notifyListeners();
      }
    } else {
      _session = s.copyWith(
        status: _priorStatus,
        clearPausedRemaining: true,
      );
      notifyListeners();
    }
  }

  void tick() {
    if (_isTerminal) return;
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.resting) return;
    if (s.restEndsAt == null) return;
    if (_readyForSummary || _summaryTransitioned) return;

    if (!_now().isBefore(s.restEndsAt!)) {
      _advanceFromRest();
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------

  void goToPreviousExercise() {
    if (_isTerminal) return;
    final s = _session;
    if (s == null) return;
    if (s.viewingExerciseIndex <= 0) return;

    _session = s.copyWith(viewingExerciseIndex: s.viewingExerciseIndex - 1);
    notifyListeners();
  }

  void goToNextExercise() {
    if (_isTerminal) return;
    final s = _session;
    if (s == null) return;
    if (s.viewingExerciseIndex >= s.progressExerciseIndex) return;

    _session = s.copyWith(viewingExerciseIndex: s.viewingExerciseIndex + 1);
    notifyListeners();
  }

  Future<void> returnToCurrentFromHistory() async {
    final s = _session;
    if (s == null) return;
    if (!s.isViewingHistory) return;

    _session = s.copyWith(viewingExerciseIndex: s.progressExerciseIndex);
    notifyListeners();

    if (_terminalOperation != null) {
      try {
        await _terminalOperation;
      } catch (_) {
        // Terminal errored — screen layer handles via safe-exit.
        // Do NOT open summary on terminal failure.
        return;
      }
      _maybeTransitionToSummary();
    }
  }

  // ---------------------------------------------------------------------
  // Terminal paths
  // ---------------------------------------------------------------------

  Future<void> finishEarly() {
    if (_terminalOperation != null) return _terminalOperation!;
    if (isViewingHistory) return Future.value();
    final s = _session;
    if (s == null) return Future.value();
    if (s.status != PlayerState.active && s.status != PlayerState.resting) {
      return Future.value();
    }
    return _claimTerminal(TerminalIntent.earlyFinish);
  }

  Future<void> _onFinalSetComplete() {
    if (_terminalOperation != null) return _terminalOperation!;
    if (_session == null) return Future.value();
    return _claimTerminal(TerminalIntent.naturalCompletion);
  }

  Future<void> _claimTerminal(TerminalIntent intent) {
    if (_terminalOperation != null) return _terminalOperation!;

    _terminalIntent = intent;
    _readyForSummary = true;

    final completer = Completer<void>();
    _terminalOperation = completer.future;

    Future<void> op;
    try {
      op = intent == TerminalIntent.naturalCompletion
          ? _performNaturalCompletion()
          : _performEarlyFinish();
    } catch (e, st) {
      completer.completeError(e, st);
      return _terminalOperation!;
    }

    op.then(
      (_) => completer.complete(),
      onError: (Object e, StackTrace st) => completer.completeError(e, st),
    );

    return _terminalOperation!;
  }

  Future<void> _performNaturalCompletion() async {
    _session = _session!.copyWith(finishedAt: _now());
    await _cleanupTerminalResources();
    _maybeTransitionToSummary();
    notifyListeners();
  }

  Future<void> _performEarlyFinish() async {
    _session = _session!.copyWith(finishedAt: _now());
    await _cleanupTerminalResources();
    _maybeTransitionToSummary();
    notifyListeners();
  }

  /// Defensive `isViewingHistory` branch documented in class doc —
  /// unreachable in current public API.
  void _maybeTransitionToSummary() {
    final s = _session;
    if (s == null) return;
    if (s.status != PlayerState.active && s.status != PlayerState.resting) {
      return;
    }
    if (!_readyForSummary) return;
    if (_summaryTransitioned) return;
    if (s.isViewingHistory) return;

    _summaryTransitioned = true;
    _session = s.copyWith(status: PlayerState.summary);
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Cleanup
  // ---------------------------------------------------------------------

  Future<void> _cleanupTerminalResources() {
    return _cleanupFuture ??= _performTerminalCleanup();
  }

  Future<void> _performTerminalCleanup() async {
    await _cancelRestNotification();

    try {
      await _timerStopper?.stop();
    } catch (e) {
      debugPrint('cleanup: timer stop failed: $e');
    }

    _session = _session?.copyWith(clearRestEndsAt: true);

    await _releaseScreenWakelock();
  }

  Future<void> _acquireScreenWakelock() async {
    try {
      await _wakelockReleaser?.acquire();
    } catch (e) {
      // A platform failure must never block workout progression or saving.
      debugPrint('workout wakelock acquire failed: $e');
    }
  }

  Future<void> _releaseScreenWakelock() async {
    try {
      await _wakelockReleaser?.release();
    } catch (e) {
      // A platform failure must never block workout progression or saving.
      debugPrint('workout wakelock release failed: $e');
    }
  }

  Future<void> safeExitFromError() async {
    await _cleanupTerminalResources();
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Rest notification lifecycle
  // ---------------------------------------------------------------------

  Future<void> _scheduleRestNotification() async {
    final scheduler = _notificationScheduler;
    final current = _session;
    final deadline = current?.restEndsAt;
    if (scheduler == null) return;

    if (current?.status != PlayerState.resting ||
        deadline == null ||
        !deadline.isAfter(_now())) {
      await _cancelRestNotification();
      return;
    }

    try {
      await scheduler.scheduleRestNotification(deadline);
    } catch (e) {
      // Permission denial or a platform error must not interrupt the workout.
      debugPrint('rest notification schedule failed: $e');
    }
  }

  Future<void> _cancelRestNotification() async {
    final canceller = _notificationScheduler ?? _notificationCanceller;
    try {
      await canceller?.cancelRestNotification();
    } catch (e) {
      debugPrint('rest notification cancel failed: $e');
    }
  }

  // ---------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------

  void _advanceFromRest() {
    final s = _session;
    if (s == null) return;
    _session = s.copyWith(
      status: PlayerState.active,
      clearRestEndsAt: true,
    );
    unawaited(_cancelRestNotification());
  }
}
