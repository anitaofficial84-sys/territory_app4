import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Soft light tokens shared with the pastel dashboard look.
class Soft {
  static const bg = Color(0xFFF8F9FA);
  static const ink = Color(0xFF14191F);
  static const sky = Color(0xFFCFE6F1);
  static const skyDeep = Color(0xFF2B8FB8);
  static const lime = Color(0xFFCADB8B);
  static const orange = Color(0xFFF26B3A);
  static const pill = Color(0xFF1E2226);
}

/// 270-degree gauge ring (like the Wellness Score gauge in the reference).
class SoftRing extends StatelessWidget {
  const SoftRing({
    super.key,
    required this.value,
    required this.size,
    this.stroke = 14,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(value.clamp(0.0, 1.0).toDouble(), stroke),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke);

  final double value;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..color = Soft.sky;
    final prog = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..color = Soft.skyDeep;
    canvas.drawArc(rect, start, sweep, false, track);
    if (value > 0) {
      canvas.drawArc(rect, start, sweep * value, false, prog);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.stroke != stroke;
}

class PillNavItem {
  const PillNavItem(this.icon, this.activeIcon, this.label,
      {this.primary = false});

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool primary;
}

/// Floating white pill bottom bar; active tab = light-blue circle,
/// primary (record) action = orange circle.
class PillNavBar extends StatelessWidget {
  const PillNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<PillNavItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Soft.bg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE2EAF0)),
              borderRadius: BorderRadius.circular(34),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A14191F),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < items.length; i++) _item(i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int i) {
    final item = items[i];
    final selected = i == selectedIndex;
    final Color bg = item.primary
        ? Soft.orange
        : (selected ? Soft.sky : Colors.transparent);
    final Color fg = item.primary
        ? Colors.white
        : (selected ? Soft.ink : const Color(0xFF6B7280));
    return Semantics(
      button: true,
      label: item.label,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 48,
          height: 48,
          decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
          child: Icon(selected ? item.activeIcon : item.icon,
              color: fg, size: 24),
        ),
      ),
    );
  }
}
