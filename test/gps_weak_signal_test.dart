import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

// Weak-signal behaviour: do not auto-pause too early on jittery fixes, and
// do not throw away the distance a slow walker covers before a pause ends.

const double _mPerDegLat = 110819.0; // approx. meridian degree length at 28 N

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
  test('weak accuracy waits longer before auto-pausing', () {
    final e = GpsEngine(config: const GpsEngineConfig(maxAccuracyM: 25));
    e.process(_fix(0, 0, accuracy: 20));
    e.process(_fix(0, 5, accuracy: 20, speed: 0.2));
    e.process(_fix(0, 13, accuracy: 20, speed: 0.2));
    expect(e.isAutoPaused, isFalse);
    e.process(_fix(0, 25, accuracy: 20, speed: 0.2));
    expect(e.isAutoPaused, isFalse);
    e.process(_fix(0, 31, accuracy: 20, speed: 0.2));
    expect(e.isAutoPaused, isTrue);
  });

  test('slow walk resume credits the distance walked since the pause began', () {
    final e = GpsEngine();
    for (var s = 0; s <= 20; s++) {
      e.process(_fix(0, s, accuracy: 6, speed: 0.1));
    }
    expect(e.isAutoPaused, isTrue);
    const mps = 1.3;
    for (var s = 21; s <= 40; s++) {
      e.process(_fix((s - 20) * mps, s, accuracy: 6, speed: mps));
    }
    expect(e.isAutoPaused, isFalse);
    expect(e.distanceM, greaterThan(22));
    // The pause interval is excluded, while confirmed post-resume movement is counted.
    expect(e.movingSeconds, 13);
    final distanceBeforeBreak = e.distanceM;
    e.breakSegment();
    expect(e.distanceM, distanceBeforeBreak);
    expect(e.movingSeconds, 13);
  });
}
