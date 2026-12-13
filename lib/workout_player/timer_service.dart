import 'dart:async';

import 'session_controller.dart';

/// Foreground ticker that asks the controller to reconcile its absolute
/// rest deadline. The controller remains the source of truth for time.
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
    _timer = Timer.periodic(
      Duration(milliseconds: tickMs),
      (_) => controller.tick(),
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
