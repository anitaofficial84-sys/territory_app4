import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';

GpsSample s(double lat, double lng, int sec, {double accuracy = 5, double? speed}) => GpsSample(position: LatLng(lat, lng), timestamp: DateTime.fromMillisecondsSinceEpoch(sec * 1000), accuracyM: accuracy, speedMps: speed);

void main() {
  test('rejects unrealistic GPS jump', () {
    final e = GpsEngine(); e.process(s(28, 77, 0)); final r = e.process(s(28.01, 77, 1));
    expect(r.decision, GpsSampleDecision.rejectedSpeed); expect(e.distanceM, 0);
  });
  test('rejects poor accuracy', () {
    final r = GpsEngine().process(s(28, 77, 0, accuracy: 80));
    expect(r.decision, GpsSampleDecision.rejectedInvalid);
  });
  test('auto pauses after sustained stationary period', () {
    final e = GpsEngine(); e.process(s(28, 77, 0)); e.process(s(28, 77.00001, 5, speed: .2)); final r = e.process(s(28, 77.00001, 13, speed: .2));
    expect(r.decision, GpsSampleDecision.acceptedStationary); expect(e.isAutoPaused, isTrue);
  });
  test('resumes after meaningful movement', () {
    final e = GpsEngine(); e.process(s(28, 77, 0)); e.process(s(28, 77.00001, 5, speed: .2)); e.process(s(28, 77.00001, 13, speed: .2)); e.process(s(28, 77.00002, 14, speed: 2));
    expect(e.isAutoPaused, isFalse); expect(e.isMoving, isTrue);
  });
  test('does not bridge signal-loss gap', () {
    final e = GpsEngine(); e.process(s(28, 77, 0)); final r = e.process(s(28, 77.001, 30, speed: 2));
    expect(r.decision, GpsSampleDecision.ignoredSignalGap); expect(e.distanceM, 0);
  });
  test('moving time counts accepted moving intervals', () {
    final e = GpsEngine(); e.process(s(28, 77, 0)); e.process(s(28, 77.00001, 5, speed: 2)); e.process(s(28, 77.00002, 10, speed: 2));
    expect(e.movingSeconds, 10);
  });
}
