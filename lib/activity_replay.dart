import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show Distance, LengthUnit;
import 'activity_model.dart';

/// One point of the replay: cumulative distance, elapsed time and smoothed pace.
class ReplaySample {
  const ReplaySample({
    required this.distanceM,
    required this.elapsedS,
    required this.lat,
    required this.lng,
    this.paceMinPerKm,
  });

  final double distanceM;
  final double elapsedS;
  final double lat;
  final double lng;
  final double? paceMinPerKm;
}

/// Route and pace series used by the animated replay. Built from the saved
/// activity points, so it works offline and needs no map tiles.
class ReplayData {
  const ReplayData(this.samples);

  final List<ReplaySample> samples;

  double get totalDistanceM => samples.isEmpty ? 0 : samples.last.distanceM;
  bool get isUsable => samples.length >= 2 && totalDistanceM >= 50;
  bool get hasPace => samples.any((s) => s.paceMinPerKm != null);

  int _segmentFor(double d) {
    var lo = 0;
    var hi = samples.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (samples[mid].distanceM <= d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  double _fraction(int i, double d) {
    final span = samples[i + 1].distanceM - samples[i].distanceM;
    if (span <= 0) return 0;
    return ((d - samples[i].distanceM) / span).clamp(0.0, 1.0).toDouble();
  }

  /// Position at a distance along the route. dx = longitude, dy = latitude.
  Offset positionAt(double d) {
    if (samples.isEmpty) return Offset.zero;
    if (samples.length == 1 || d <= 0) return Offset(samples.first.lng, samples.first.lat);
    if (d >= totalDistanceM) return Offset(samples.last.lng, samples.last.lat);
    final i = _segmentFor(d);
    final f = _fraction(i, d);
    final a = samples[i];
    final b = samples[i + 1];
    return Offset(a.lng + (b.lng - a.lng) * f, a.lat + (b.lat - a.lat) * f);
  }

  double? paceAt(double d) {
    if (samples.isEmpty) return null;
    if (samples.length == 1 || d <= 0) return samples.first.paceMinPerKm;
    if (d >= totalDistanceM) return samples.last.paceMinPerKm;
    final i = _segmentFor(d);
    final a = samples[i].paceMinPerKm;
    final b = samples[i + 1].paceMinPerKm;
    if (a == null || b == null) return a ?? b;
    return a + (b - a) * _fraction(i, d);
  }

  double elapsedAt(double d) {
    if (samples.isEmpty) return 0;
    if (samples.length == 1 || d <= 0) return samples.first.elapsedS;
    if (d >= totalDistanceM) return samples.last.elapsedS;
    final i = _segmentFor(d);
    final f = _fraction(i, d);
    return samples[i].elapsedS + (samples[i + 1].elapsedS - samples[i].elapsedS) * f;
  }
}

/// Builds the replay series. Pace is smoothed over a time and distance window, standing
/// still is ignored, and gaps are filled with the last known pace.
ReplayData buildReplayData(
  List<ActivityPoint> points, {
  int maxSamples = 150,
  double windowSeconds = 45,
  double minWindowMeters = 100,
}) {
  if (points.length < 2) return const ReplayData([]);
  const dist = Distance();
  final n = points.length;
  final d = List<double>.filled(n, 0);
  final t = List<double>.filled(n, 0);
  for (var i = 1; i < n; i++) {
    d[i] = d[i - 1] + dist.as(LengthUnit.Meter, points[i - 1].latLng, points[i].latLng);
    final dt = points[i].time.difference(points[0].time).inMilliseconds / 1000.0;
    t[i] = math.max(t[i - 1], dt);
  }

  double? paceOver(int a, int b) {
    final dd = d[b] - d[a];
    final dt = t[b] - t[a];
    if (dd >= 15 && dt > 0 && dd / dt >= 0.4) {
      final p = (dt / 60) / (dd / 1000);
      if (p <= 25) return math.max(p, 1.5);
    }
    return null;
  }

  final pace = List<double?>.filled(n, null);
  var j = 0;
  for (var i = 1; i < n; i++) {
    // Shrink the window only while it still spans the minimum time AND distance, so GPS noise on a short
    // stretch cannot swing the pace. Until the window is full there is no pace (the start is back-filled below).
    while (j < i - 1 && t[i] - t[j + 1] >= windowSeconds && d[i] - d[j + 1] >= minWindowMeters) {
      j++;
    }
    if (t[i] - t[j] >= windowSeconds && d[i] - d[j] >= minWindowMeters) pace[i] = paceOver(j, i);
  }
  if (pace.every((p) => p == null)) {
    // Short activity: the window never filled, so fall back to a 30 s window.
    j = 0;
    for (var i = 1; i < n; i++) {
      while (j < i - 1 && t[i] - t[j] > 30) {
        j++;
      }
      pace[i] = paceOver(j, i);
    }
  }

  final step = math.max(1, (n / maxSamples).ceil());
  final idx = <int>[for (var i = 0; i < n; i += step) i];
  if (idx.last != n - 1) idx.add(n - 1);

  final filled = <double?>[for (final i in idx) pace[i]];
  double? firstValid;
  for (final v in filled) {
    if (v != null) {
      firstValid = v;
      break;
    }
  }
  if (firstValid != null) {
    var carry = firstValid;
    for (var k = 0; k < filled.length; k++) {
      final v = filled[k];
      if (v == null) {
        filled[k] = carry;
      } else {
        carry = v;
      }
    }
  }

  return ReplayData([
    for (var k = 0; k < idx.length; k++)
      ReplaySample(
        distanceM: d[idx[k]],
        elapsedS: t[idx[k]],
        lat: points[idx[k]].lat,
        lng: points[idx[k]].lng,
        paceMinPerKm: filled[k],
      ),
  ]);
}

String formatReplayPace(double? p) {
  if (p == null || p <= 0) return '--:--';
  final total = (p * 60).round();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

String formatReplayTime(double seconds) {
  final s = seconds.round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = sec.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

const Color _lime = Color(0xFFEF7A4C); // route accent (orange on light)
const Color _cyan = Color(0xFF2B8FB8);
const Color _limeGlow = Color(0x44EF7A4C);
const Color _limeFill = Color(0x40EF7A4C);
const Color _limeFillEnd = Color(0x00EF7A4C);
const Color _faint = Color(0x22000000);
const Color _labelColor = Color(0x991D2328);

/// Animated route + pace chart for the activity detail screen.
class ActivityReplayCard extends StatefulWidget {
  const ActivityReplayCard({super.key, required this.activity});

  final Activity activity;

  @override
  State<ActivityReplayCard> createState() => _ActivityReplayCardState();
}

class _ActivityReplayCardState extends State<ActivityReplayCard> with SingleTickerProviderStateMixin {
  late final ReplayData _data = buildReplayData(widget.activity.points);
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 8));
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && _data.isUsable) {
      _started = true;
      if (MediaQuery.of(context).disableAnimations) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (_c.isAnimating) {
      _c.stop();
    } else if (_c.value >= 1) {
      _c.forward(from: 0);
    } else {
      _c.forward();
    }
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54, fontSize: 11)),
          Text(value, style: const TextStyle(color: Color(0xFF1D2328), fontSize: 16, fontWeight: FontWeight.w800)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (!_data.isUsable) {
      return const Card(
        color: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Not enough route data for a replay.', style: TextStyle(color: Colors.black54)),
        ),
      );
    }
    final total = _data.totalDistanceM;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Replay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                IconButton(
                  tooltip: _c.isAnimating ? 'Pause' : (_c.value >= 1 ? 'Replay' : 'Play'),
                  icon: Icon(_c.isAnimating ? Icons.pause : (_c.value >= 1 ? Icons.replay : Icons.play_arrow)),
                  onPressed: _togglePlay,
                ),
              ],
            ),
            AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final target = _c.value * total;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 160,
                        width: double.infinity,
                        child: CustomPaint(painter: _RoutePainter(_data, _c.value)),
                      ),
                      if (_data.hasPace) ...[
                        const SizedBox(height: 8),
                        const Text('Pace (min/km)', style: TextStyle(color: Colors.black54, fontSize: 11)),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 120,
                          width: double.infinity,
                          child: CustomPaint(painter: _PacePainter(_data, _c.value)),
                        ),
                      ],
                      Slider(
                        value: _c.value,
                        onChanged: (v) {
                          _c.stop();
                          _c.value = v;
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _stat('Distance', '${(target / 1000).toStringAsFixed(2)} km'),
                          _stat('Pace', '${formatReplayPace(_data.paceAt(target))} /km'),
                          _stat('Time', formatReplayTime(_data.elapsedAt(target))),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.data, this.progress);

  final ReplayData data;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final s = data.samples;
    if (s.length < 2) return;
    var minLat = s.first.lat;
    var maxLat = s.first.lat;
    var minLng = s.first.lng;
    var maxLng = s.first.lng;
    for (final x in s) {
      minLat = math.min(minLat, x.lat);
      maxLat = math.max(maxLat, x.lat);
      minLng = math.min(minLng, x.lng);
      maxLng = math.max(maxLng, x.lng);
    }
    final k = math.cos(((minLat + maxLat) / 2) * math.pi / 180);
    final spanX = math.max((maxLng - minLng) * k, 1e-9);
    final spanY = math.max(maxLat - minLat, 1e-9);
    const pad = 16.0;
    final scale = math.min((size.width - 2 * pad) / spanX, (size.height - 2 * pad) / spanY);
    final offX = (size.width - spanX * scale) / 2;
    final offY = (size.height - spanY * scale) / 2;
    Offset map(double lat, double lng) => Offset(offX + (lng - minLng) * k * scale, offY + (maxLat - lat) * scale);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final full = Path();
    for (var i = 0; i < s.length; i++) {
      final p = map(s[i].lat, s[i].lng);
      if (i == 0) {
        full.moveTo(p.dx, p.dy);
      } else {
        full.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
      full,
      line
        ..color = _faint
        ..strokeWidth = 3,
    );

    final target = progress * data.totalDistanceM;
    final done = Path();
    var first = true;
    for (final x in s) {
      if (x.distanceM > target) break;
      final p = map(x.lat, x.lng);
      if (first) {
        done.moveTo(p.dx, p.dy);
        first = false;
      } else {
        done.lineTo(p.dx, p.dy);
      }
    }
    final pos = data.positionAt(target);
    final end = map(pos.dy, pos.dx);
    if (first) {
      done.moveTo(end.dx, end.dy);
    } else {
      done.lineTo(end.dx, end.dy);
    }
    canvas.drawPath(
      done,
      line
        ..color = _lime
        ..strokeWidth = 4.5,
    );

    final start = map(s.first.lat, s.first.lng);
    canvas.drawCircle(start, 4, Paint()..color = _cyan);
    canvas.drawCircle(end, 11, Paint()..color = _limeGlow);
    canvas.drawCircle(end, 5.5, Paint()..color = _lime);
  }

  @override
  bool shouldRepaint(covariant _RoutePainter old) => old.progress != progress || old.data != data;
}

class _PacePainter extends CustomPainter {
  _PacePainter(this.data, this.progress);

  final ReplayData data;
  final double progress;

  void _drawLabel(Canvas canvas, String text, double y) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: const TextStyle(color: _labelColor, fontSize: 10)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(0, y - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = data.samples;
    final paces = <double>[
      for (final x in s)
        if (x.paceMinPerKm != null) x.paceMinPerKm!,
    ];
    if (paces.length < 2) return;
    final sorted = [...paces]..sort();
    var lo = sorted[(sorted.length * 0.05).floor()];
    var hi = sorted[math.min(sorted.length - 1, (sorted.length * 0.95).floor())];
    if (hi - lo < 0.5) {
      final mid = (hi + lo) / 2;
      lo = mid - 0.25;
      hi = mid + 0.25;
    }
    const padL = 34.0;
    const padR = 6.0;
    const padT = 6.0;
    const padB = 6.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    final total = data.totalDistanceM;
    final bottom = size.height - padB;
    Offset pt(double d, double pace) {
      final yn = (pace.clamp(lo, hi).toDouble() - lo) / (hi - lo);
      return Offset(padL + (d / total) * w, padT + yn * h);
    }

    final grid = Paint()
      ..color = _faint
      ..strokeWidth = 1;
    for (var g = 0; g < 3; g++) {
      final y = padT + h * g / 2;
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), grid);
      _drawLabel(canvas, formatReplayPace(lo + (hi - lo) * g / 2), y);
    }

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final full = Path();
    var firstFull = true;
    for (final x in s) {
      final p = x.paceMinPerKm;
      if (p == null) continue;
      final o = pt(x.distanceM, p);
      if (firstFull) {
        full.moveTo(o.dx, o.dy);
        firstFull = false;
      } else {
        full.lineTo(o.dx, o.dy);
      }
    }
    canvas.drawPath(
      full,
      line
        ..color = _faint
        ..strokeWidth = 2,
    );

    final target = progress * total;
    final pts = <Offset>[];
    for (final x in s) {
      if (x.distanceM > target) break;
      final p = x.paceMinPerKm;
      if (p != null) pts.add(pt(x.distanceM, p));
    }
    final endPace = data.paceAt(target);
    if (endPace != null) pts.add(pt(target, endPace));
    if (pts.isEmpty) return;

    final done = Path()..moveTo(pts.first.dx, pts.first.dy);
    final fill = Path()
      ..moveTo(pts.first.dx, bottom)
      ..lineTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      done.lineTo(pts[i].dx, pts[i].dy);
      fill.lineTo(pts[i].dx, pts[i].dy);
    }
    fill
      ..lineTo(pts.last.dx, bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..shader = ui.Gradient.linear(const Offset(0, padT), Offset(0, bottom), [_limeFill, _limeFillEnd]),
    );
    canvas.drawPath(
      done,
      line
        ..color = _lime
        ..strokeWidth = 3,
    );

    final cursorX = pts.last.dx;
    canvas.drawLine(Offset(cursorX, padT), Offset(cursorX, bottom), Paint()..color = _faint);
    canvas.drawCircle(pts.last, 9, Paint()..color = _limeGlow);
    canvas.drawCircle(pts.last, 4.5, Paint()..color = _lime);
  }

  @override
  bool shouldRepaint(covariant _PacePainter old) => old.progress != progress || old.data != data;
}
