import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

// Regression tests for distance lost on slow movement.
//
// Bug: GpsEngine moved its baseline to every new sample, even when the step
// from the previous sample was below the movement threshold. At 1 Hz a walking
// step (~1.3 m) is below max(1.5 m, accuracy * 0.35), so each step was dropped
// and the total distance came out near zero.

const double _mPerDegLat = 110819.0; // approx. meridian degree length at 28 N
const Distance _dist = Distance();

LatLng _at(double metersNorth) => LatLng(28.0 + metersNorth / _mPerDegLat, 77.0);

GpsSample _fix(double metersNorth, int seconds,
        {double accuracy = 6, double? speed}) =>
    GpsSample(
      position: _at(metersNorth),
      timestamp: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      accuracyM: accuracy,
      speedMps: speed,
    );

void main() {
  test('slow walk at 1 Hz is not lost to the per-sample threshold', () {
    final e = GpsEngine();
    const mps = 1.3;
    for (var s = 0; s <= 300; s++) {
      e.process(_fix(s * mps, s, accuracy: 6, speed: mps));
    }
    final truth = _dist.as(LengthUnit.Meter, _at(0), _at(300 * mps));
    expect(e.distanceM, greaterThan(truth * 0.95));
    expect(e.distanceM, lessThanOrEqualTo(truth * 1.01));
  });

  test('running at 3 m/s counts every step', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 120; s++) {
      e.process(_fix(s * mps, s, accuracy: 5, speed: mps));
    }
    final truth = _dist.as(LengthUnit.Meter, _at(0), _at(120 * mps));
    expect(e.distanceM, closeTo(truth, truth * 0.01));
  });

  test('stationary jitter around a point adds no distance', () {
    final e = GpsEngine();
    for (var s = 0; s <= 60; s++) {
      final jitter = s.isEven ? 1.0 : -1.0;
      e.process(_fix(jitter, s, accuracy: 10, speed: 1.0));
    }
    expect(e.distanceM, 0);
  });

  test('signal gap is never bridged by slow-movement accumulation', () {
    final e = GpsEngine();
    const mps = 1.3;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s, speed: mps));
    }
    // 40 s gap, then the person is 500 m further along.
    for (var s = 50; s <= 60; s++) {
      e.process(_fix(500 + (s - 50) * mps, s, speed: mps));
    }
    expect(e.distanceM, lessThan(40));
  });
}
