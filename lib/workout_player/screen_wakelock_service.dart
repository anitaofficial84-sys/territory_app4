import 'package:wakelock_plus/wakelock_plus.dart';

import 'session_controller.dart';

typedef WakelockOperation = Future<void> Function();

/// Platform adapter for the workout screen wakelock.
///
/// This is a screen-only wakelock: it prevents display sleep while Territory's
/// workout Player is active/resting. It does not keep the CPU running after
/// the app is backgrounded and does not request Android permissions.
class ScreenWakelockService implements ScreenWakelockReleaser {
  ScreenWakelockService({
    WakelockOperation? enable,
    WakelockOperation? disable,
  })  : _enable = enable ?? WakelockPlus.enable,
        _disable = disable ?? WakelockPlus.disable;

  static final ScreenWakelockService instance = ScreenWakelockService();

  final WakelockOperation _enable;
  final WakelockOperation _disable;

  @override
  Future<void> acquire() => _enable();

  @override
  Future<void> release() => _disable();
}
