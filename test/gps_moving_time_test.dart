import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

// Regression tests from a real 5 km run that was recorded with the right distance but only ~8 of 38 minutes of
// moving time (average speed 38 km/h) and a 43 km/h max speed. Positions on a smoothed track can stall for a few
// seconds and then catch up while the reported (Doppler) speed stays steady.

const double _mPerDegLat = 110819.0; // approx. meridian degree length at 28 N
const Distance _dist = Distance(roundResult: false);

LatLng _at(double metersNorth) => LatLng(28.0 + metersNorth / _mPerDegLat, 77.0);

GpsSample _fix(double metersNorth, int seconds, {double accuracy = 12, double? speed}) => GpsSample(
      position: _at(metersNorth),
      timestamp: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      accuracyM: accuracy,
      speedMps: speed,
    );

void main() {
  test('stop-start smoothed track keeps its moving time', () {
    final e = GpsEngine();
    const mps = 2.2;
    for (var s = 0; s <= 240; s++) {
      // The track holds still for 3 s, then jumps ahead by 4 s of running.
      final held = (s ~/ 4) * 4;
      e.process(_fix(held * mps, s, speed: mps));
    }
    final truth = _dist.as(LengthUnit.Meter, _at(0), _at(240 * mps));
    expect(e.distanceM, closeTo(truth, truth * 0.02));
    expect(e.movingSeconds, greaterThan(200));
    expect(e.isAutoPaused, isFalse);
  });

  test('a real stop is not credited as moving time', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s, accuracy: 5, speed: mps));
    }
    for (var s = 11; s <= 20; s++) {
      e.process(_fix(10 * mps, s, accuracy: 5, speed: 0));
    }
    for (var s = 21; s <= 30; s++) {
      e.process(_fix(10 * mps + (s - 20) * mps, s, accuracy: 5, speed: mps));
    }
    // 9 s before the stop, 9 s after it; the 11 s standing still must not be counted.
    expect(e.movingSeconds, inInclusiveRange(17, 19));
  });

  test('a single GPS spike does not set max speed', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 30; s++) {
      final extra = s == 15 ? 8.0 : 0.0; // one fix 8 m ahead, the next one is back on track
      e.process(_fix(s * mps + extra, s, accuracy: 5, speed: mps));
    }
    expect(e.maxSpeedMps, inInclusiveRange(2.5, 4.0));
  });

  test('a gap right after a stop-start flicker is still bridged', () {
    final e = GpsEngine();
    const mps = 2.2;
    for (var s = 0; s <= 29; s++) {
      final held = (s ~/ 4) * 4;
      e.process(_fix(held * mps, s, speed: mps));
    }
    // 40 s without fixes, then the runner is 88 m further on.
    final r = e.process(_fix(69 * mps, 69, speed: mps));
    expect(r.decision, GpsSampleDecision.accepted);
    final truth = _dist.as(LengthUnit.Meter, _at(0), _at(69 * mps));
    expect(e.distanceM, closeTo(truth, truth * 0.03));
    expect(e.diagnostics.gapsBridged, 1);
    expect(e.diagnostics.gapsLost, 0);
  });

  test('diagnostics count rejected fixes and lost gaps', () {
    final e = GpsEngine();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s, accuracy: 5, speed: mps));
    }
    e.process(_fix(11 * mps, 11, accuracy: 60, speed: mps)); // too inaccurate
    e.process(_fix(30 * mps + 5000, 12, accuracy: 5, speed: mps)); // 5 km in 1 s
    e.process(_fix(400 * mps, 400, accuracy: 5, speed: mps)); // ~6.5 min with no fix
    final d = e.diagnostics;
    expect(d.rejectedAccuracy, 1);
    expect(d.rejectedSpeed, 1);
    expect(d.gapsLost, 1);
    expect(d.lostGapSeconds, greaterThan(300));
    e.reset();
    expect(e.diagnostics.gapsLost, 0);
    expect(e.diagnostics.rejectedAccuracy, 0);
  });
}
