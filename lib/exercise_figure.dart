import 'package:flutter/material.dart';

import 'exercise_catalog.dart';

Pose _poseAt(List<Pose> frames, double t) {
  final n = frames.length;
  final x = t * n;
  var i = x.floor();
  if (i >= n) i = n - 1;
  final u = Curves.easeInOutCubic.transform(x - i);
  return Pose.lerp(frames[i], frames[(i + 1) % n], u);
}

/// Plays a looping animation of an exercise. Working muscles are highlighted.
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
    _c.duration = Duration(milliseconds: widget.exercise.cycleMs);
    if (widget.animate) {
      _c.repeat();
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
        final pose = _poseAt(widget.exercise.frames, _c.value);
        return SizedBox.expand(
          child: CustomPaint(
            painter: _FigurePainter(
              pose: pose,
              base: scheme.primary,
              accent: scheme.tertiary,
              surface: scheme.surface,
              ground: scheme.outlineVariant,
              backdrop: scheme.primaryContainer,
              muscles: widget.exercise.muscles,
            ),
          ),
        );
      },
    );
  }
}

class _Seg {
  const _Seg(this.a, this.b, this.w, this.part, {this.far = false});
  final Offset a;
  final Offset b;
  final double w;
  final Muscle? part;
  final bool far;
}

class _FigurePainter extends CustomPainter {
  _FigurePainter({
    required this.pose,
    required this.base,
    required this.accent,
    required this.surface,
    required this.ground,
    required this.backdrop,
    required this.muscles,
  });

  final Pose pose;
  final Color base;
  final Color accent;
  final Color surface;
  final Color ground;
  final Color backdrop;
  final Set<Muscle> muscles;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final dx = (size.width - s) / 2;
    final dy = (size.height - s) / 2;
    Offset p(Offset o) => Offset(dx + o.dx * s, dy + o.dy * s);

    // Soft backdrop circle and ground shadow.
    canvas.drawCircle(
      p(const Offset(0.5, 0.5)),
      s * 0.48,
      Paint()..color = backdrop.withAlpha(90),
    );
    final joints = pose.joints;
    var mx = 0.0;
    for (final j in joints) {
      mx += j.dx;
    }
    mx /= joints.length;
    final shadowC = p(Offset(mx, 0.945));
    canvas.drawOval(
      Rect.fromCenter(center: shadowC, width: s * 0.5, height: s * 0.035),
      Paint()..color = const Color(0x22000000),
    );
    canvas.drawLine(
      p(const Offset(0.04, 0.94)),
      p(const Offset(0.96, 0.94)),
      Paint()
        ..color = ground
        ..strokeWidth = s * 0.012
        ..strokeCap = StrokeCap.round,
    );

    Color tone(Muscle? part, bool far) {
      final working = part != null && muscles.contains(part);
      final c = working ? accent : base;
      return far ? Color.lerp(c, surface, 0.5)! : c;
    }

    final segs = <_Seg>[
      _Seg(pose.neck, pose.elbowB, 0.05, Muscle.arms, far: true),
      _Seg(pose.elbowB, pose.handB, 0.042, Muscle.arms, far: true),
      _Seg(pose.hip, pose.kneeB, 0.07, Muscle.legs, far: true),
      _Seg(pose.kneeB, pose.footB, 0.055, Muscle.legs, far: true),
      _Seg(pose.hip, pose.neck, 0.085, Muscle.core),
      _Seg(pose.neck, pose.head, 0.04, null),
      _Seg(pose.neck, pose.elbowA, 0.05, Muscle.arms),
      _Seg(pose.elbowA, pose.handA, 0.042, Muscle.arms),
      _Seg(pose.hip, pose.kneeA, 0.07, Muscle.legs),
      _Seg(pose.kneeA, pose.footA, 0.055, Muscle.legs),
    ];
    for (final sg in segs) {
      canvas.drawLine(
        p(sg.a),
        p(sg.b),
        Paint()
          ..color = tone(sg.part, sg.far)
          ..strokeWidth = s * sg.w
          ..strokeCap = StrokeCap.round,
      );
    }

    void dot(Offset o, Muscle part, bool far) {
      canvas.drawCircle(p(o), s * 0.03, Paint()..color = tone(part, far));
    }

    dot(pose.handB, Muscle.arms, true);
    dot(pose.footB, Muscle.legs, true);
    dot(pose.handA, Muscle.arms, false);
    dot(pose.footA, Muscle.legs, false);

    canvas.drawCircle(p(pose.head), s * 0.06, Paint()..color = base);
  }

  @override
  bool shouldRepaint(covariant _FigurePainter old) =>
      old.pose != pose ||
      old.base != base ||
      old.accent != accent ||
      old.muscles != muscles;
}
