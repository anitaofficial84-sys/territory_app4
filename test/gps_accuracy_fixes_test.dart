import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

// Regression tests for accuracy fixes: short signal gaps while running, millisecond moving time,
// and resuming from an auto-pause when walking slowly.

const double _mPerDegLat = 110819.0; // approx. meridian degree length at 28 N

LatLng _at(double metersNorth) => LatLng(28.0 + metersNorth / _mPerDegLat, 77.0);

GpsSample _fix(double metersNorth, int millis,
        {double accuracy = 5, double? speed}) =>
    GpsSample(
      position: _at(metersNorth),
      timestamp: DateTime.fromMillisecondsSinceEpoch(millis),
      accuracyM: accuracy,
      speedMps: speed,
    );

void main() {
  test('short signal gap while running is bridged instead of lost', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s * 1000, speed: mps));
    }
    // 30 s with no usable fix (trees / buildings), then the runner is 90 m further on.
    final r = e.process(_fix(40 * mps, 40 * 1000, speed: mps));
    expect(r.decision, GpsSampleDecision.accepted);
    for (var s = 41; s <= 50; s++) {
      e.process(_fix(s * mps, s * 1000, speed: mps));
    }
    final truth = const Distance(roundResult: false)
        .as(LengthUnit.Meter, _at(0), _at(50 * mps));
    expect(e.distanceM, closeTo(truth, truth * 0.03));
  });

  test('gap longer than maxBridgeGap is still dropped', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s * 1000, speed: mps));
    }
    final before = e.distanceM;
    final r = e.process(_fix(100 * mps, 100 * 1000, speed: mps)); // 90 s gap
    expect(r.decision, GpsSampleDecision.ignoredSignalGap);
    expect(e.distanceM, before);
  });

  test('gap with an implausible implied speed is not bridged', () {
    final e = GpsEngine();
    const mps = 1.3;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s * 1000, speed: mps));
    }
    final before = e.distanceM;
    final r = e.process(_fix(500, 50 * 1000, speed: mps)); // 500 m in 40 s while walking
    expect(r.decision, GpsSampleDecision.ignoredSignalGap);
    expect(e.distanceM, before);
  });

  test('moving time keeps sub-second precision', () {
    final e = GpsEngine();
    const mps = 3.0;
    // Fixes arrive every 999 ms; whole-second truncation used to turn each interval into 0 s.
    for (var i = 0; i <= 100; i++) {
      e.process(_fix(i * mps * 0.999, i * 999, speed: mps));
    }
    expect(e.movingSeconds, inInclusiveRange(98, 100));
  });

  test('slow walk after an auto-pause resumes and counts distance', () {
    final e = GpsEngine();
    for (var s = 0; s <= 20; s++) {
      e.process(_fix(0, s * 1000, accuracy: 6, speed: 0.1));
    }
    expect(e.isAutoPaused, isTrue);
    const mps = 1.3;
    for (var s = 21; s <= 40; s++) {
      e.process(_fix((s - 20) * mps, s * 1000, accuracy: 6, speed: mps));
    }
    expect(e.isAutoPaused, isFalse);
    expect(e.distanceM, greaterThan(12));
  });

  test('standing still with GPS jitter does not resume from auto-pause', () {
    final e = GpsEngine();
    for (var s = 0; s <= 20; s++) {
      e.process(_fix(0, s * 1000, accuracy: 10, speed: 0.1));
    }
    expect(e.isAutoPaused, isTrue);
    for (var s = 21; s <= 80; s++) {
      final jitter = s.isEven ? 1.5 : -1.5;
      e.process(_fix(jitter, s * 1000, accuracy: 10, speed: 0.3));
    }
    expect(e.isAutoPaused, isTrue);
    expect(e.distanceM, 0);
  });
}
