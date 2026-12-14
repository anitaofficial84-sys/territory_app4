import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

// The tracker screen uses a longer bridge window and a slightly looser accuracy limit than the engine
// defaults, so a stretch where the phone delivered no fixes (screen locked, weak signal) is not lost
// from distance and moving time.

const double _mPerDegLat = 110819.0; // approx. meridian degree length at 28 N

LatLng _at(double metersNorth) => LatLng(28.0 + metersNorth / _mPerDegLat, 77.0);

GpsSample _fix(double metersNorth, int seconds, {double accuracy = 5, double? speed}) => GpsSample(
      position: _at(metersNorth),
      timestamp: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      accuracyM: accuracy,
      speedMps: speed,
    );

GpsEngine _tracker() => GpsEngine(
      config: const GpsEngineConfig(
        maxAccuracyM: 25,
        minimumMovementM: 1.5,
        maxBridgeGap: Duration(minutes: 5),
      ),
    );

void main() {
  test('multi-minute gap while running is bridged with distance and moving time', () {
    final e = _tracker();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s, speed: mps));
    }
    // 240 s with no fixes, then the runner is 720 m further on.
    final r = e.process(_fix(250 * mps, 250, speed: mps));
    expect(r.decision, GpsSampleDecision.accepted);
    for (var s = 251; s <= 260; s++) {
      e.process(_fix(s * mps, s, speed: mps));
    }
    final truth = const Distance(roundResult: false).as(LengthUnit.Meter, _at(0), _at(260 * mps));
    expect(e.distanceM, closeTo(truth, truth * 0.03));
    expect(e.movingSeconds, greaterThan(250));
  });

  test('gap longer than five minutes is still dropped', () {
    final e = _tracker();
    const mps = 3.0;
    for (var s = 0; s <= 10; s++) {
      e.process(_fix(s * mps, s, speed: mps));
    }
    final before = e.distanceM;
    final r = e.process(_fix(400 * mps, 400, speed: mps));
    expect(r.decision, GpsSampleDecision.ignoredSignalGap);
    expect(e.distanceM, before);
  });

  test('20 m accuracy fix is accepted by the tracker config but not the default', () {
    expect(GpsEngine().process(_fix(0, 0, accuracy: 20)).decision, GpsSampleDecision.rejectedInvalid);
    expect(_tracker().process(_fix(0, 0, accuracy: 20)).decision, GpsSampleDecision.accepted);
  });
}
