import 'package:flutter/material.dart';

import 'exercise_catalog.dart';

/// Plays a looping stick-figure animation of an exercise.
class AnimatedExerciseFigure extends StatefulWidget {
  const AnimatedExerciseFigure({
    super.key,
    required this.exercise,
    this.animate = true,
  });

  final Exercise exercise;
  final bool animate;

  @override
  State<AnimatedExerciseFigure> createState() => _AnimatedExerciseFigureState();
}

class _AnimatedExerciseFigureState extends State<AnimatedExerciseFigure>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant AnimatedExerciseFigure oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id ||
        oldWidget.animate != widget.animate) {
      _sync();
    }
  }

  void _sync() {
    _c.duration = Duration(milliseconds: widget.exercise.cycleMs ~/ 2);
    if (widget.animate) {
      _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        final pose = Pose.lerp(widget.exercise.poseA, widget.exercise.poseB, t);
        return SizedBox.expand(
          child: CustomPaint(
            painter: _FigurePainter(pose, scheme.primary, scheme.outlineVariant),
          ),
        );
      },
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.pose, this.color, this.ground);

  final Pose pose;
  final Color color;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final dx = (size.width - s) / 2;
    final dy = (size.height - s) / 2;
    Offset p(Offset o) => Offset(dx + o.dx * s, dy + o.dy * s);

    final groundPaint = Paint()
      ..color = ground
      ..strokeWidth = s * 0.012
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      p(const Offset(0.04, 0.94)),
      p(const Offset(0.96, 0.94)),
      groundPaint,
    );

    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = s * w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final near = stroke(color, 0.04);
    final far = stroke(color.withAlpha(110), 0.04);
    final torso = stroke(color, 0.065);

    void chain(Paint paint, List<Offset> pts) {
      final path = Path()..moveTo(p(pts.first).dx, p(pts.first).dy);
      for (final pt in pts.skip(1)) {
        final q = p(pt);
        path.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(path, paint);
    }

    chain(far, [pose.neck, pose.elbowB, pose.handB]);
    chain(far, [pose.hip, pose.kneeB, pose.footB]);
    chain(torso, [pose.hip, pose.neck]);
    chain(near, [pose.neck, pose.head]);
    chain(near, [pose.neck, pose.elbowA, pose.handA]);
    chain(near, [pose.hip, pose.kneeA, pose.footA]);
    canvas.drawCircle(
      p(pose.head),
      s * 0.06,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _FigurePainter old) =>
      old.pose != pose || old.color != color || old.ground != ground;
}
