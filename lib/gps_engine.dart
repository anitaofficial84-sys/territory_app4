import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

class GpsSample {
  final LatLng position;
  final DateTime timestamp;
  final double accuracyM;
  final double? speedMps;
  const GpsSample({required this.position, required this.timestamp, required this.accuracyM, this.speedMps});
}

enum GpsSampleDecision { accepted, rejectedInvalid, rejectedSpeed, ignoredSignalGap, acceptedStationary }

class GpsEngineConfig {
  final double maxSpeedMps;
  final double maxAccuracyM;
  final double stationarySpeedMps;
  final Duration stationaryTimeout;
  final double resumeSpeedMps;
  final Duration maxGap;
  final double minimumMovementM;
  const GpsEngineConfig({
    this.maxSpeedMps = 12.5,
    this.maxAccuracyM = 15,
    this.stationarySpeedMps = 0.8,
    this.stationaryTimeout = const Duration(seconds: 12),
    this.resumeSpeedMps = 1.5,
    this.maxGap = const Duration(seconds: 15),
    this.minimumMovementM = 1.5,
  });
}

class GpsEngineResult {
  final GpsSampleDecision decision;
  final bool moving;
  final bool autoPaused;
  final double distanceM;
  final int movingSeconds;
  final String reason;
  const GpsEngineResult({required this.decision, required this.moving, required this.autoPaused, required this.distanceM, required this.movingSeconds, required this.reason});
}

class GpsEngine {
  GpsEngine({GpsEngineConfig config = const GpsEngineConfig()}) : _config = config;
  final GpsEngineConfig _config;
  final Distance _distance = const Distance();
  GpsSample? _lastAccepted;
  DateTime? _lastMovingAt;
  DateTime? _stationarySince;
  bool _autoPaused = false;
  double _distanceM = 0;
  int _movingSeconds = 0;

  GpsEngineResult process(GpsSample sample) {
    if (!_valid(sample)) return _result(GpsSampleDecision.rejectedInvalid, 0, 'invalid sample');
    final previous = _lastAccepted;
    if (previous == null) {
      _lastAccepted = sample;
      _lastMovingAt = sample.timestamp;
      return _result(GpsSampleDecision.accepted, 0, 'first fix');
    }
    final dt = sample.timestamp.difference(previous.timestamp);
    if (dt <= Duration.zero) return _result(GpsSampleDecision.rejectedInvalid, 0, 'timestamp moved backwards');
    if (dt > _config.maxGap) {
      _lastAccepted = sample;
      _stationarySince = null;
      return _result(GpsSampleDecision.ignoredSignalGap, 0, 'signal gap');
    }
    final meters = _distance.as(LengthUnit.Meter, previous.position, sample.position);
    final derivedSpeed = meters / dt.inMilliseconds * 1000;
    final reported = sample.speedMps;
    final effective = reported != null && reported.isFinite && reported >= 0 ? math.max(derivedSpeed, reported) : derivedSpeed;
    if (meters >= _config.minimumMovementM && (derivedSpeed > _config.maxSpeedMps || (reported != null && reported > _config.maxSpeedMps))) {
      return _result(GpsSampleDecision.rejectedSpeed, 0, 'unrealistic speed');
    }
    if (effective <= _config.stationarySpeedMps) {
      _stationarySince ??= previous.timestamp;
      if (sample.timestamp.difference(_stationarySince!) >= _config.stationaryTimeout) _autoPaused = true;
    } else if (_autoPaused && effective >= _config.resumeSpeedMps) {
      _autoPaused = false;
      _stationarySince = null;
      _lastMovingAt = sample.timestamp;
    } else if (!_autoPaused) {
      _stationarySince = null;
    }
    final movingNow = !_autoPaused && effective > _config.stationarySpeedMps;
    if (movingNow) {
      if (_lastMovingAt != null) {
        final elapsed = sample.timestamp.difference(_lastMovingAt!).inSeconds;
        if (elapsed > 0) _movingSeconds += elapsed;
      }
      _lastMovingAt = sample.timestamp;
      _distanceM += meters;
    }
    _lastAccepted = sample;
    return _result(_autoPaused ? GpsSampleDecision.acceptedStationary : GpsSampleDecision.accepted, movingNow ? meters : 0, _autoPaused ? 'auto-paused: stationary' : 'accepted');
  }

  void reset() {
    _lastAccepted = null;
    _lastMovingAt = null;
    _stationarySince = null;
    _autoPaused = false;
    _distanceM = 0;
    _movingSeconds = 0;
  }

  bool get isAutoPaused => _autoPaused;
  bool get isMoving => !_autoPaused && _lastMovingAt != null;
  double get distanceM => _distanceM;
  int get movingSeconds => _movingSeconds;

  bool _valid(GpsSample s) => s.position.latitude.isFinite && s.position.longitude.isFinite && s.accuracyM.isFinite && s.accuracyM >= 0 && s.accuracyM <= _config.maxAccuracyM;
  GpsEngineResult _result(GpsSampleDecision d, double distance, String reason) => GpsEngineResult(decision: d, moving: isMoving, autoPaused: _autoPaused, distanceM: distance, movingSeconds: _movingSeconds, reason: reason);
}
