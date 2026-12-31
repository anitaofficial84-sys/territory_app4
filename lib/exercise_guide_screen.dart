import 'package:flutter/material.dart';

import 'exercise.dart';
import 'exercise_guide.dart';
import 'exercise_labels.dart';
import 'ui_kit.dart';

const Color _kFigureBg = Color(0xFFFCF5E3);
const Color _kMuted = Color(0xFF6B7280);
const Color _kBodyBase = Color(0xFFE3EAEF);
const Color _kPrimaryTint = Color(0xE6F26B3A);
const Color _kSecondaryTint = Color(0x66F26B3A);
const Color _kBorder = Color(0xFFE2EAF0);

/// Lists every exercise that has an illustrated form guide.
class ExerciseGuideListScreen extends StatelessWidget {
  const ExerciseGuideListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(
        title: const Text('Exercise guides'),
        backgroundColor: Soft.bg,
        foregroundColor: Soft.ink,
        elevation: 0,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: kExerciseGuides.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, index) =>
            _GuideCard(guide: kExerciseGuides[index]),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.guide});

  final ExerciseGuide guide;

  @override
  Widget build(BuildContext context) {
    final muscles = guide.primary.map(muscleGroupLabel).join(', ');
    final kind = guide.motion == GuideMotion.hold ? 'Hold' : 'Reps';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ExerciseGuideDetailScreen(guide: guide),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 64,
                  height: 64,
                  color: _kFigureBg,
                  child: Image.asset(
                    guide.poseAssets.first,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guide.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Soft.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$muscles \u2022 $kind',
                      style: const TextStyle(fontSize: 13, color: _kMuted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: _kMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One exercise: animated figure, focus area, steps and common mistakes.
class ExerciseGuideDetailScreen extends StatelessWidget {
  const ExerciseGuideDetailScreen({super.key, required this.guide});

  final ExerciseGuide guide;

  @override
  Widget build(BuildContext context) {
    final caption = guide.motion == GuideMotion.hold
        ? 'Hold steady and keep breathing'
        : 'Move slowly and stay in control';
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(
        title: Text(guide.name),
        backgroundColor: Soft.bg,
        foregroundColor: Soft.ink,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          ExerciseFigure(guide: guide),
          const SizedBox(height: 8),
          Center(
            child: Text(
              caption,
              style: const TextStyle(fontSize: 13, color: _kMuted),
            ),
          ),
          const SizedBox(height: 20),
          const _SectionTitle('Focus area'),
          _FocusCard(guide: guide),
          const SizedBox(height: 20),
          const _SectionTitle('How to do it'),
          for (var i = 0; i < guide.steps.length; i++)
            _StepRow(number: i + 1, text: guide.steps[i]),
          const SizedBox(height: 20),
          const _SectionTitle('Common mistakes'),
          for (final mistake in guide.mistakes) _MistakeRow(text: mistake),
          const SizedBox(height: 20),
          _TipCard(text: guide.tip),
        ],
      ),
    );
  }
}

/// Cross-fades between the start and end pose (or gently "breathes" for a
/// hold). Respects the system reduce-motion setting.
class ExerciseFigure extends StatefulWidget {
  const ExerciseFigure({super.key, required this.guide});

  final ExerciseGuide guide;

  @override
  State<ExerciseFigure> createState() => _ExerciseFigureState();
}

class _ExerciseFigureState extends State<ExerciseFigure>
    with SingleTickerProviderStateMixin {
  static const Curve _pause = Interval(0.15, 0.85, curve: Curves.easeInOut);

  late final AnimationController _controller;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.guide.motion == GuideMotion.reps
          ? const Duration(milliseconds: 1400)
          : const Duration(milliseconds: 3200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      for (final asset in widget.guide.poseAssets) {
        precacheImage(AssetImage(asset), context, onError: (error, stack) {});
      }
    }
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _pose(String asset) {
    return Image.asset(
      asset,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) =>
          const Center(child: Icon(Icons.image_not_supported_outlined)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assets = widget.guide.poseAssets;
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(
          color: _kFigureBg,
          child: Semantics(
            image: true,
            label: '${widget.guide.name} form animation',
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final t = _pause.transform(_controller.value);
                if (assets.length < 2) {
                  return Transform.scale(
                    scale: 1 + 0.015 * t,
                    child: _pose(assets.first),
                  );
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    _pose(assets[0]),
                    Opacity(opacity: t, child: _pose(assets[1])),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: Soft.ink,
        ),
      ),
    );
  }
}

class _FocusCard extends StatelessWidget {
  const _FocusCard({required this.guide});

  final ExerciseGuide guide;

  @override
  Widget build(BuildContext context) {
    final primary = guide.primary.toSet();
    final secondary = guide.secondary.toSet();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
          MuscleMap(primary: primary, secondary: secondary),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final muscle in guide.primary)
                _MusclePill(label: muscleGroupLabel(muscle), strong: true),
              for (final muscle in guide.secondary)
                _MusclePill(label: muscleGroupLabel(muscle), strong: false),
            ],
          ),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _LegendDot(color: _kPrimaryTint, label: 'Main muscles'),
              _LegendDot(color: _kSecondaryTint, label: 'Helping muscles'),
            ],
          ),
        ],
      ),
    );
  }
}

class _MusclePill extends StatelessWidget {
  const _MusclePill({required this.label, required this.strong});

  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: strong ? const Color(0xFFFFD9C9) : const Color(0xFFFFF0E8),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Soft.ink,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: _kMuted)),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Soft.sky,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Soft.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, height: 1.4, color: Soft.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _MistakeRow extends StatelessWidget {
  const _MistakeRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFFDE4E1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.close_rounded,
              size: 18,
              color: Color(0xFFD64545),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, height: 1.4, color: Soft.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Soft.sky,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline_rounded, color: Soft.skyDeep),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 14, height: 1.4, color: Soft.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// Simple front and back body diagram that highlights the worked muscles.
class MuscleMap extends StatelessWidget {
  const MuscleMap({super.key, required this.primary, required this.secondary});

  final Set<MuscleGroup> primary;
  final Set<MuscleGroup> secondary;

  Widget _side(String label, bool back) {
    return Column(
      children: [
        SizedBox(
          width: 120,
          height: 250,
          child: CustomPaint(
            painter: _BodyPainter(
              back: back,
              primary: primary,
              secondary: secondary,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: _kMuted)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = primary.map(muscleGroupLabel).join(', ');
    return Semantics(
      label: 'Muscle map, main muscles: $names',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _side('Front', false),
          const SizedBox(width: 24),
          _side('Back', true),
        ],
      ),
    );
  }
}

class _Region {
  const _Region(this.rect, this.muscle);

  /// Fractions of the painted width and height.
  final Rect rect;
  final MuscleGroup? muscle;
}

const List<_Region> _frontRegions = <_Region>[
  _Region(Rect.fromLTRB(0.40, 0.00, 0.60, 0.11), null),
  _Region(Rect.fromLTRB(0.20, 0.14, 0.36, 0.23), MuscleGroup.shoulders),
  _Region(Rect.fromLTRB(0.64, 0.14, 0.80, 0.23), MuscleGroup.shoulders),
  _Region(Rect.fromLTRB(0.37, 0.16, 0.63, 0.29), MuscleGroup.chest),
  _Region(Rect.fromLTRB(0.14, 0.24, 0.24, 0.38), MuscleGroup.biceps),
  _Region(Rect.fromLTRB(0.76, 0.24, 0.86, 0.38), MuscleGroup.biceps),
  _Region(Rect.fromLTRB(0.10, 0.39, 0.21, 0.53), MuscleGroup.forearms),
  _Region(Rect.fromLTRB(0.79, 0.39, 0.90, 0.53), MuscleGroup.forearms),
  _Region(Rect.fromLTRB(0.39, 0.30, 0.61, 0.49), MuscleGroup.core),
  _Region(Rect.fromLTRB(0.30, 0.50, 0.49, 0.74), MuscleGroup.quads),
  _Region(Rect.fromLTRB(0.51, 0.50, 0.70, 0.74), MuscleGroup.quads),
  _Region(Rect.fromLTRB(0.32, 0.76, 0.46, 0.97), MuscleGroup.calves),
  _Region(Rect.fromLTRB(0.54, 0.76, 0.68, 0.97), MuscleGroup.calves),
];

const List<_Region> _backRegions = <_Region>[
  _Region(Rect.fromLTRB(0.40, 0.00, 0.60, 0.11), null),
  _Region(Rect.fromLTRB(0.20, 0.14, 0.36, 0.23), MuscleGroup.shoulders),
  _Region(Rect.fromLTRB(0.64, 0.14, 0.80, 0.23), MuscleGroup.shoulders),
  _Region(Rect.fromLTRB(0.37, 0.16, 0.63, 0.38), MuscleGroup.back),
  _Region(Rect.fromLTRB(0.14, 0.24, 0.24, 0.38), MuscleGroup.triceps),
  _Region(Rect.fromLTRB(0.76, 0.24, 0.86, 0.38), MuscleGroup.triceps),
  _Region(Rect.fromLTRB(0.10, 0.39, 0.21, 0.53), MuscleGroup.forearms),
  _Region(Rect.fromLTRB(0.79, 0.39, 0.90, 0.53), MuscleGroup.forearms),
  _Region(Rect.fromLTRB(0.34, 0.40, 0.66, 0.52), MuscleGroup.glutes),
  _Region(Rect.fromLTRB(0.30, 0.54, 0.49, 0.74), MuscleGroup.hamstrings),
  _Region(Rect.fromLTRB(0.51, 0.54, 0.70, 0.74), MuscleGroup.hamstrings),
  _Region(Rect.fromLTRB(0.32, 0.76, 0.46, 0.97), MuscleGroup.calves),
  _Region(Rect.fromLTRB(0.54, 0.76, 0.68, 0.97), MuscleGroup.calves),
];

class _BodyPainter extends CustomPainter {
  _BodyPainter({
    required this.back,
    required this.primary,
    required this.secondary,
  });

  final bool back;
  final Set<MuscleGroup> primary;
  final Set<MuscleGroup> secondary;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..style = PaintingStyle.fill;

    void draw(Rect f, Color color, double radius) {
      fill.color = color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(f.left * w, f.top * h, f.right * w, f.bottom * h),
          Radius.circular(radius),
        ),
        fill,
      );
    }

    draw(const Rect.fromLTRB(0.34, 0.14, 0.66, 0.52), _kBodyBase, w * 0.08);
    final everything = primary.contains(MuscleGroup.fullBody);
    for (final region in back ? _backRegions : _frontRegions) {
      final muscle = region.muscle;
      var color = _kBodyBase;
      if (muscle != null) {
        if (everything || primary.contains(muscle)) {
          color = _kPrimaryTint;
        } else if (secondary.contains(muscle)) {
          color = _kSecondaryTint;
        }
      }
      draw(region.rect, color, w * 0.06);
    }
  }

  @override
  bool shouldRepaint(covariant _BodyPainter oldDelegate) => true;
}
