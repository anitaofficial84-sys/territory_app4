import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/activity_replay.dart';

const double _mPerDegLat = 111195.0;

ActivityPoint _pt(double metersNorth, int seconds) => ActivityPoint(
      lat: 28.0 + metersNorth / _mPerDegLat,
      lng: 77.0,
      time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      accuracy: 5,
      altitude: 0,
    );

void main() {
  test('steady 3 m/s run gives about 5:33 pace and full distance', () {
    final pts = [for (var s = 0; s <= 120; s++) _pt(s * 3.0, s)];
    final d = buildReplayData(pts);
    expect(d.isUsable, isTrue);
    expect(d.hasPace, isTrue);
    expect(d.totalDistanceM, closeTo(360, 6));
    final pace = d.paceAt(200)!;
    expect(pace, closeTo(5.55, 0.25));
    final end = d.positionAt(d.totalDistanceM);
    expect(end.dy, closeTo(28.0 + 360 / _mPerDegLat, 0.0001));
    expect(d.elapsedAt(d.totalDistanceM), closeTo(120, 1));
  });

  test('too short or standing still is not usable', () {
    expect(buildReplayData([_pt(0, 0), _pt(10, 5)]).isUsable, isFalse);
    expect(buildReplayData([for (var s = 0; s <= 60; s++) _pt(0, s)]).isUsable, isFalse);
    expect(buildReplayData(const []).isUsable, isFalse);
  });

  test('standing at the start does not leave gaps in the pace series', () {
    final pts = [
      for (var s = 0; s < 40; s++) _pt(0, s),
      for (var s = 40; s <= 140; s++) _pt((s - 40) * 2.5, s),
    ];
    final d = buildReplayData(pts);
    expect(d.isUsable, isTrue);
    expect(d.samples.every((x) => x.paceMinPerKm != null), isTrue);
  });


  test('pace stays steady when GPS noise perturbs the track', () {
    // 2.2 m/s with a stop-start track: it holds for 3 s and then jumps ahead.
    final pts = [for (var s = 0; s <= 600; s++) _pt(((s ~/ 4) * 4) * 2.2, s)];
    final d = buildReplayData(pts);
    expect(d.isUsable, isTrue);
    final paces = [for (final x in d.samples) if (x.paceMinPerKm != null) x.paceMinPerKm!];
    // 2.2 m/s is 7:35 per km; with the long window no sample may leave 6:48-8:24 (about 12 percent).
    expect(paces.every((p) => p > 6.8 && p < 8.4), isTrue, reason: paces.toString());
  });

  test('pace formatting', () {
    expect(formatReplayPace(5.5), '5:30');
    expect(formatReplayPace(null), '--:--');
    expect(formatReplayTime(125), '02:05');
    expect(formatReplayTime(3725), '1:02:05');
  });
}
