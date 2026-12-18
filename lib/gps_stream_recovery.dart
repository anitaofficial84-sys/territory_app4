import 'dart:async';
typedef GpsTimerFactory = Timer Function(Duration delay, void Function() callback);
Timer _defaultGpsTimer(Duration delay, void Function() callback) => Timer(delay, callback);

enum GpsStreamRecoveryState { idle, connecting, connected, recovering, lost }

/// Owns only the GPS stream lifecycle. It never changes route or GPS calculations.
class GpsStreamRecovery<T> {
  GpsStreamRecovery({
    required Stream<T> Function() streamProvider,
    required void Function(T value) onData,
    required void Function() onInterruption,
    required void Function(GpsStreamRecoveryState state) onStateChanged,
    this.retryBaseDelay = const Duration(seconds: 1),
    this.maxRetries = 5,
    this.timerFactory = _defaultGpsTimer,
  })  : _streamProvider = streamProvider,
        _onData = onData,
        _onInterruption = onInterruption,
        _onStateChanged = onStateChanged;

  final Stream<T> Function() _streamProvider;
  final void Function(T value) _onData;
  final void Function() _onInterruption;
  final void Function(GpsStreamRecoveryState state) _onStateChanged;
  final GpsTimerFactory timerFactory;
  final Duration retryBaseDelay;
  final int maxRetries;

  StreamSubscription<T>? _subscription;
  Timer? _retryTimer;
  int _generation = 0;
  int _retryCount = 0;
  bool _stopped = true;
  GpsStreamRecoveryState _state = GpsStreamRecoveryState.idle;

  GpsStreamRecoveryState get state => _state;
  int get retryCount => _retryCount;

  void start() {
    if (!_stopped) return;
    _stopped = false;
    _retryCount = 0;
    _generation++;
    _subscribe();
  }

  Future<void> restartNow() async {
    if (_stopped) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryCount = 0;
    final old = _subscription;
    _subscription = null;
    final generation = ++_generation;
    await old?.cancel();
    if (_stopped || generation != _generation) return;
    _subscribe();
  }

  Future<void> manualRetry() async {
    if (_stopped) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryCount = 0;
    final old = _subscription;
    _subscription = null;
    final generation = ++_generation;
    await old?.cancel();
    if (_stopped || generation != _generation) return;
    _subscribe();
  }

  Future<void> stop() async {
    _stopped = true;
    ++_generation;
    _retryTimer?.cancel();
    _retryTimer = null;
    final old = _subscription;
    _subscription = null;
    await old?.cancel();
    _emit(GpsStreamRecoveryState.idle);
  }

  void _subscribe() {
    if (_stopped) return;
    final generation = _generation;
    _emit(_retryCount == 0
        ? GpsStreamRecoveryState.connecting
        : GpsStreamRecoveryState.recovering);
    try {
      final stream = _streamProvider();
      _subscription = stream.listen(
        (value) {
          if (_stopped || generation != _generation) return;
          if (_state != GpsStreamRecoveryState.connected) {
            _retryCount = 0;
            _emit(GpsStreamRecoveryState.connected);
          }
          _onData(value);
        },
        onError: (Object error, StackTrace stack) => _handleFailure(generation),
        onDone: () => _handleFailure(generation),
        cancelOnError: true,
      );
    } catch (_) {
      _handleFailure(generation);
    }
  }

  void _handleFailure(int generation) {
    if (_stopped || generation != _generation) return;
    ++_generation; // Invalidates both late data and the onDone following onError.
    final old = _subscription;
    _subscription = null;
    if (old != null) unawaited(old.cancel());
    _onInterruption();
    if (_retryCount >= maxRetries) {
      _retryTimer = null;
      _emit(GpsStreamRecoveryState.lost);
      return;
    }
    final delay = retryBaseDelay * (1 << _retryCount);
    _retryCount++;
    _emit(GpsStreamRecoveryState.recovering);
    _retryTimer = timerFactory(delay, () {
      _retryTimer = null;
      if (_stopped) return;
      _subscribe();
    });
  }

  void _emit(GpsStreamRecoveryState state) {
    _state = state;
    _onStateChanged(state);
  }
}
