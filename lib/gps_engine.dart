import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

class GpsSample {
  final LatLng position;
  final DateTime timestamp;
  final double accuracyM;
  final double? speedMps;
  final double? motionAccelerationMps2;
  const GpsSample({
    required this.position,
    required this.timestamp,
    required this.accuracyM,
    this.speedMps,
    this.motionAccelerationMps2,
  });
}

enum GpsSampleDecision {
  accepted,
  rejectedInvalid,
  rejectedSpeed,
  ignoredSignalGap,
  acceptedStationary,
}

class GpsEngineConfig {
  final double maxSpeedMps, maxAccuracyM, stationarySpeedMps, resumeSpeedMps, minimumMovementM;
  final Duration stationaryTimeout, maxGap;
  const GpsEngineConfig({
    this.maxSpeedMps = 12.5,
    this.maxAccuracyM = 15,
    this.stationarySpeedMps = .8,
    this.stationaryTimeout = const Duration(seconds: 12),
    this.resumeSpeedMps = 1.5,
    this.maxGap = const Duration(seconds: 15),
    this.minimumMovementM = 1.5,
  });
}

class GpsEngineResult {
  final GpsSampleDecision decision;
  final bool moving, autoPaused;
  final double distanceM;
  final int movingSeconds;
  final String reason;
  const GpsEngineResult({
    required this.decision,
    required this.moving,
    required this.autoPaused,
    required this.distanceM,
    required this.movingSeconds,
    required this.reason,
  });
}

class GpsEngine {
  GpsEngine({GpsEngineConfig config = const GpsEngineConfig()}) : _config = config;

  final GpsEngineConfig _config;
  final Distance _distance = const Distance();
  GpsSample? _lastAccepted;
  DateTime? _lastMovingAt, _stationarySince;
  bool _autoPaused = false, _hasMovement = false;
  double _distanceM = 0, _maxSpeedMps = 0;
  int _movingSeconds = 0;

  GpsEngineResult process(GpsSample sample) {
    if (!_valid(sample)) {
      return _result(GpsSampleDecision.rejectedInvalid, 0, 'invalid sample');
    }

    final previous = _lastAccepted;
    if (previous == null) {
      _lastAccepted = sample;
      _lastMovingAt = null;
      _hasMovement = false;
      return _result(GpsSampleDecision.accepted, 0, 'first fix');
    }

    final elapsed = sample.timestamp.difference(previous.timestamp);
    if (elapsed <= Duration.zero) {
      return _result(
        GpsSampleDecision.rejectedInvalid,
        0,
        'timestamp moved backwards',
      );
    }

    if (elapsed > _config.maxGap) {
      _lastAccepted = null;
      _lastMovingAt = null;
      _stationarySince = null;
      _hasMovement = false;
      return _result(
        GpsSampleDecision.ignoredSignalGap,
        0,
        'signal gap',
      );
    }

    final meters = _distance.as(
      LengthUnit.Meter,
      previous.position,
      sample.position,
    );
    final derivedSpeed = meters / elapsed.inMilliseconds * 1000;
    final reported = sample.speedMps;
    final hasReported =
        reported != null && reported.isFinite && reported >= 0;

    if (derivedSpeed > _config.maxSpeedMps ||
        (hasReported && reported > _config.maxSpeedMps)) {
      return _result(
        GpsSampleDecision.rejectedSpeed,
        0,
        'unrealistic speed',
      );
    }

    var movementThreshold = math.max(
      _config.minimumMovementM,
      sample.accuracyM * 0.35,
    );

    final motionStill = sample.motionAccelerationMps2 != null &&
        sample.motionAccelerationMps2!.isFinite &&
        sample.motionAccelerationMps2! < 0.18;

    if (motionStill && sample.accuracyM > 8) {
      movementThreshold = math.max(
        movementThreshold,
        sample.accuracyM * 0.60,
      );
    }

    // Reported device speed is useful as a secondary motion signal when the
    // positional displacement is large enough to clear the GPS-confidence
    // threshold. It must not override that displacement guard, otherwise a
    // noisy speed reading can turn stationary GPS jitter into movement.
    final effectiveSpeed = hasReported ? reported : derivedSpeed;
    final positionalMovement =
        effectiveSpeed > _config.stationarySpeedMps &&
        meters >= movementThreshold;

    // While auto-paused, a sufficiently strong reported speed can resume the
    // session even before a full positional displacement threshold is reached.
    // The current sample becomes the new baseline, so the pause jump is never
    // added to distance or moving time.
    final canResumeFromReportedSpeed =
        _autoPaused &&
        hasReported &&
        reported >= _config.resumeSpeedMps;

    if (!positionalMovement && !canResumeFromReportedSpeed) {
      _lastMovingAt = null;
      _hasMovement = false;
      _stationarySince ??= previous.timestamp;
      if (sample.timestamp.difference(_stationarySince!) >=
          _config.stationaryTimeout) {
        _autoPaused = true;
      }
    } else if (_autoPaused &&
        (canResumeFromReportedSpeed ||
            effectiveSpeed >= _config.resumeSpeedMps)) {
      _autoPaused = false;
      _stationarySince = null;
      _lastMovingAt = sample.timestamp;
      _lastAccepted = sample;
      _hasMovement = true;
      return _result(GpsSampleDecision.accepted, 0, 'resumed');
    } else if (!_autoPaused) {
      _stationarySince = null;
    }

    final movingNow = !_autoPaused && positionalMovement;
    var acceptedDistance = 0.0;

    if (movingNow) {
      if (_lastMovingAt != null) {
        final seconds =
            sample.timestamp.difference(_lastMovingAt!).inSeconds;
        if (seconds > 0) {
          _movingSeconds += seconds;
        }
      }
      _lastMovingAt = sample.timestamp;
      _hasMovement = true;
      _maxSpeedMps = math.max(_maxSpeedMps, effectiveSpeed);
      acceptedDistance = meters;
      _distanceM += meters;
    }

    _lastAccepted = sample;
    return _result(
      _autoPaused
          ? GpsSampleDecision.acceptedStationary
          : GpsSampleDecision.accepted,
      acceptedDistance,
      _autoPaused ? 'auto-paused: stationary' : 'accepted',
    );
  }

  /// Starts a fresh segment without clearing accumulated activity totals.
  void breakSegment() {
    _lastAccepted = null;
    _lastMovingAt = null;
    _stationarySince = null;
    _autoPaused = false;
    _hasMovement = false;
  }

  void reset() {
    breakSegment();
    _distanceM = 0;
    _maxSpeedMps = 0;
    _movingSeconds = 0;
  }

  bool get isAutoPaused => _autoPaused;
  bool get isMoving => !_autoPaused && _hasMovement;
  double get distanceM => _distanceM;
  double get maxSpeedMps => _maxSpeedMps;
  int get movingSeconds => _movingSeconds;

  bool _valid(GpsSample s) =>
      s.position.latitude.isFinite &&
      s.position.longitude.isFinite &&
      s.position.latitude >= -90 &&
      s.position.latitude <= 90 &&
      s.position.longitude >= -180 &&
      s.position.longitude <= 180 &&
      s.accuracyM.isFinite &&
      s.accuracyM > 0 &&
      s.accuracyM <= _config.maxAccuracyM;

  GpsEngineResult _result(
    GpsSampleDecision d,
    double distance,
    String reason,
  ) =>
      GpsEngineResult(
        decision: d,
        moving: isMoving,
        autoPaused: _autoPaused,
        distanceM: distance,
        movingSeconds: _movingSeconds,
        reason: reason,
      );
}
