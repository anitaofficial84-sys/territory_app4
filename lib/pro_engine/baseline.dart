import 'dart:math';

import 'models.dart';

/// Personal baseline: the user's own normal (median + robust spread).
class PersonalBaseline {
  final double median;
  final double spread;
  final int samples;
  const PersonalBaseline(this.median, this.spread, this.samples);

  bool get reliable => samples >= 7;

  /// How many spreads away from normal. Positive = above baseline.
  double z(double value) => spread == 0 ? 0 : (value - median) / spread;

  static PersonalBaseline? from(List<double> values) {
    final s = values.where((v) => v.isFinite).toList()..sort();
    if (s.isEmpty) return null;
    final med = _median(s);
    final dev = s.map((v) => (v - med).abs()).toList()..sort();
    final mad = _median(dev) * 1.4826;
    final floor = max(med.abs() * 0.03, 0.1);
    return PersonalBaseline(med, max(mad, floor), s.length);
  }

  static double _median(List<double> sorted) {
    final n = sorted.length;
    return n.isOdd ? sorted[n ~/ 2] : (sorted[n ~/ 2 - 1] + sorted[n ~/ 2]) / 2;
  }
}

class BaselineEngine {
  final List<DailyRecovery> history;
  BaselineEngine(this.history);

  List<double> _window(double? Function(DailyRecovery) pick, DateTime today,
      {int days = 28}) {
    final t = dayOnly(today);
    final from = DateTime(t.year, t.month, t.day - days);
    final out = <double>[];
    for (final r in history) {
      final d = dayOnly(r.date);
      if (d.isBefore(from) || !d.isBefore(t)) continue;
      final v = pick(r);
      if (v != null) out.add(v);
    }
    return out;
  }

  PersonalBaseline? sleep(DateTime today) =>
      PersonalBaseline.from(_window((r) => r.sleepHours, today));
  PersonalBaseline? restingHr(DateTime today) =>
      PersonalBaseline.from(_window((r) => r.restingHr, today));
}
