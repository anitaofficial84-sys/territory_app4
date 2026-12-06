import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

GpsSample sample(double lat, double lng, int seconds,
        {double accuracy = 5, double? speed}) =>
    GpsSample(
      position: LatLng(lat, lng),
      timestamp: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      accuracyM: accuracy,
      speedMps: speed,
    );

void main() {
  test('rejects unrealistic GPS jump without changing distance', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    final r = e.process(sample(28.01, 77, 1));
    expect(r.decision, GpsSampleDecision.rejectedSpeed);
    expect(e.distanceM, 0);
  });

  test('rejects poor, zero, and invalid-coordinate fixes', () {
    final e = GpsEngine();
    expect(e.process(sample(28, 77, 0, accuracy: 80)).decision,
        GpsSampleDecision.rejectedInvalid);
    expect(e.process(sample(28, 77, 1, accuracy: 0)).decision,
        GpsSampleDecision.rejectedInvalid);
    expect(e.process(sample(91, 77, 2)).decision,
        GpsSampleDecision.rejectedInvalid);
  });

  test('rejects impossible reported speed', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    final r = e.process(sample(28, 77.00001, 1, speed: 30));
    expect(r.decision, GpsSampleDecision.rejectedSpeed);
    expect(e.distanceM, 0);
  });

  test('auto pauses after sustained stationary period', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    e.process(sample(28, 77.00001, 5, speed: .2));
    final r = e.process(sample(28, 77.00001, 13, speed: .2));
    expect(r.decision, GpsSampleDecision.acceptedStationary);
    expect(e.isAutoPaused, isTrue);
  });

  test('resumes from new baseline without counting pause jump', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    e.process(sample(28, 77.00001, 5, speed: .2));
    e.process(sample(28, 77.00001, 13, speed: .2));
    final r = e.process(sample(28, 77.00002, 14, speed: 2));
    expect(e.isAutoPaused, isFalse);
    expect(e.isMoving, isTrue);
    expect(r.distanceM, 0);
  });

  test('signal gap breaks segment and never bridges distance', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    final gap = e.process(sample(28, 77.001, 30, speed: 2));
    expect(gap.decision, GpsSampleDecision.ignoredSignalGap);
    expect(e.distanceM, 0);
    expect(e.process(sample(28, 77.001, 31, speed: 2)).distanceM, 0);
    expect(e.process(sample(28, 77.00102, 32, speed: 2)).distanceM,
        greaterThan(0));
  });

  test('accuracy-scaled movement threshold suppresses GPS jitter', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0, accuracy: 10));
    final r = e.process(sample(28, 77.00002, 1, accuracy: 10, speed: 1.0));
    expect(r.decision, GpsSampleDecision.acceptedStationary);
    expect(r.moving, isFalse);
    expect(e.distanceM, 0);
  });

  test('moving time counts positional displacement above threshold', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    e.process(sample(28.00009, 77, 5, speed: 2));
    e.process(sample(28.00018, 77, 10, speed: 2));
    expect(e.movingSeconds, 5);
  });

  test('moving time uses positional evidence, not reported speed', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0, accuracy: 5));
    final r = e.process(sample(28.000004, 77, 5, accuracy: 5, speed: 5));
    expect(r.decision, GpsSampleDecision.acceptedStationary);
    expect(r.moving, isFalse);
    expect(e.movingSeconds, 0);
    expect(e.distanceM, 0);
  });

  test('manual segment break preserves totals and prevents pause bridging', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0));
    e.process(sample(28, 77.00002, 5, speed: 2));
    final d = e.distanceM, t = e.movingSeconds;
    e.breakSegment();
    expect(e.process(sample(28, 77.01, 100, speed: 2)).distanceM, 0);
    expect(e.distanceM, d);
    expect(e.movingSeconds, t);
    expect(e.process(sample(28, 77.01002, 101, speed: 2)).distanceM,
        greaterThan(0));
  });

  test('reported speed cannot mark low-confidence positional jitter as moving',
      () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0, accuracy: 10));
    final r = e.process(sample(28, 77.00002, 1, accuracy: 10, speed: 2));
    expect(r.decision, GpsSampleDecision.acceptedStationary);
    expect(r.moving, isFalse);
    expect(e.distanceM, 0);
  });

  test('motion stillness raises threshold for low-confidence jitter', () {
    final e = GpsEngine();
    e.process(sample(28, 77, 0, accuracy: 10));
    final r = e.process(GpsSample(
      position: LatLng(28, 77.00002),
      timestamp: DateTime.fromMillisecondsSinceEpoch(1000),
      accuracyM: 10,
      speedMps: 1,
      motionAccelerationMps2: 0.05,
    ));
    expect(r.decision, GpsSampleDecision.acceptedStationary);
    expect(e.distanceM, 0);
  });
}
