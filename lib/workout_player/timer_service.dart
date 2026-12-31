import 'dart:async';

import 'session_controller.dart';

/// Foreground ticker that asks the controller to reconcile its absolute
/// rest deadline. The controller remains the source of truth for time.
/// Drives `controller.tick()` at [tickMs] intervals while the player
/// is in the resting state.
///
/// ## Contract
///
/// - [start] idempotent — repeat calls while a timer is running are no-ops.
/// - [stop] idempotent — repeat calls are no-ops.
/// - [dispose] stops the running timer and prevents further [start]
///   calls. [start] after [dispose] is a no-op.
/// - [tickMs] must be positive (debug-only assert).
///
/// ## Why 250ms
///
/// Locked Phase 2 spec §3.1. The timer drives UI rebuild; deadline
/// arithmetic always reads `WorkoutSessionController.restEndsAt` via
/// the injected clock. A faster tick is wasted CPU; a slower tick
/// delays the resting→active transition visibly.
///
/// ## Ownership
///
/// Caller owns the instance. [PlayerScreen] creates one by default in
/// `State.initState` and disposes it in `State.dispose`. Tests may
/// inject via [PlayerScreen.timerService] — the screen still owns
/// disposal in all cases.
class TimerService {
  TimerService({required this.controller, this.tickMs = 250})
      : assert(tickMs > 0, 'tickMs must be positive');

  final WorkoutSessionController controller;
  final int tickMs;

  Timer? _timer;
  bool _disposed = false;

  bool get isRunning => _timer != null;

  /// Starts one periodic ticker. Repeated calls are harmless.
  void start() {
    if (_disposed || _timer != null) return;
    final safeTickMs = tickMs < 1 ? 1 : tickMs;
    _timer = Timer.periodic(
      Duration(milliseconds: safeTickMs),
      (_) {
        if (!controller.isDisposed) controller.tick();
      },
    );
  }

  /// Stops the ticker. Repeated calls are harmless.
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Stops the ticker and permanently prevents restarting this service.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    stop();
  }
}
