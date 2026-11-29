import 'package:latlong2/latlong.dart';

import 'activity_model.dart';
import 'daily_activity.dart';

class BestEffort {
  final double distanceKm;
  final int seconds;
  final DateTime date;

  const BestEffort({
    required this.distanceKm,
    required this.seconds,
    required this.date,
  });

  double get paceMinPerKm => distanceKm <= 0 ? 0 : seconds / 60 / distanceKm;
}

class WeeklyPace {
  final DateTime weekStart;
  final double distanceKm;
  final int movingSeconds;
  final int activities;

  const WeeklyPace({
    required this.weekStart,
    required this.distanceKm,
    required this.movingSeconds,
    required this.activities,
  });

  double get paceMinPerKm =>
      distanceKm <= 0 ? 0 : movingSeconds / 60 / distanceKm;
}

class StatsFormat {
  StatsFormat._();

  static String duration(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
  }

  static String pace(double minPerKm) {
    if (minPerKm <= 0 || !minPerKm.isFinite) return '--:--';
    var m = minPerKm.floor();
    var s = ((minPerKm - m) * 60).round();
    if (s == 60) {
      m += 1;
      s = 0;
    }
    return '$m:${s.toString().padLeft(2, '0')} /km';
  }
}

class AdvancedStats {
  AdvancedStats._();

  static const List<double> effortDistancesKm = <double>[1, 5, 10];

  /// Fastest continuous [km] inside one activity (sliding window over the GPS
  /// track). Windows implying more than 12 m/s are treated as GPS errors.
  static BestEffort? bestEffort(Activity a, double km) {
    final pts = a.points;
    if (pts.length < 2 || km <= 0) return null;
    const dist = Distance();
    final cum = List<double>.filled(pts.length, 0);
    for (var i = 1; i < pts.length; i++) {
      cum[i] = cum[i - 1] +
          dist.as(LengthUnit.Meter, pts[i - 1].latLng, pts[i].latLng);
    }
    final target = km * 1000;
    if (cum.last < target) return null;

    double? best;
    var end = 0;
    for (var start = 0; start < pts.length - 1; start++) {
      if (end <= start) end = start + 1;
      while (end < pts.length && cum[end] - cum[start] < target) {
        end++;
      }
      if (end >= pts.length) break;
      final meters = cum[end] - cum[start];
      final ms = pts[end].time.difference(pts[start].time).inMilliseconds;
      if (ms <= 0 || meters <= 0) continue;
      final seconds = ms / 1000 * (target / meters);
      if (target / seconds > 12) continue;
      if (best == null || seconds < best) best = seconds;
    }
    if (best == null) return null;
    return BestEffort(distanceKm: km, seconds: best.round(), date: a.started);
  }

  static Map<double, BestEffort> bestEfforts(List<Activity> activities) {
    final out = <double, BestEffort>{};
    for (final km in effortDistancesKm) {
      for (final a in activities) {
        final e = bestEffort(a, km);
        if (e == null) continue;
        final current = out[km];
        if (current == null || e.seconds < current.seconds) out[km] = e;
      }
    }
    return out;
  }

  static Activity? longest(List<Activity> activities) {
    Activity? best;
    for (final a in activities) {
      if (best == null || a.distanceKm > best.distanceKm) best = a;
    }
    return best;
  }

  static DateTime weekStartOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  /// Per-week distance and pace for the last [weeks] weeks (weeks with
  /// activity only), oldest first.
  static List<WeeklyPace> weeklyPace(
    List<Activity> activities, {
    DateTime? now,
    int weeks = 8,
  }) {
    final current = weekStartOf(now ?? DateTime.now());
    final cutoff =
        DateTime(current.year, current.month, current.day - 7 * (weeks - 1));
    final km = <DateTime, double>{};
    final sec = <DateTime, int>{};
    final count = <DateTime, int>{};
    for (final a in activities) {
      final ws = weekStartOf(a.started);
      if (ws.isBefore(cutoff) || ws.isAfter(current)) continue;
      km[ws] = (km[ws] ?? 0) + a.distanceKm;
      sec[ws] = (sec[ws] ?? 0) + a.movingSeconds;
      count[ws] = (count[ws] ?? 0) + 1;
    }
    final keys = km.keys.toList()..sort();
    return <WeeklyPace>[
      for (final k in keys)
        WeeklyPace(
          weekStart: k,
          distanceKm: km[k]!,
          movingSeconds: sec[k]!,
          activities: count[k]!,
        ),
    ];
  }

  static int _ageDays(DateTime today, DateTime day) =>
      DateTime.utc(today.year, today.month, today.day)
          .difference(DateTime.utc(day.year, day.month, day.day))
          .inDays;

  static String weeklySummary({
    required List<DailyActivity> history,
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    var km = 0.0;
    var minutes = 0;
    var days = 0;
    var steps = 0;
    var sessions = 0;
    var previousKm = 0.0;
    for (final d in history) {
      final age = _ageDays(today, d.date);
      if (age >= 0 && age < 7) {
        km += d.distanceKm;
        minutes += d.activeMinutes;
        steps += d.steps;
        sessions += d.sessions;
        if (d.hasActivity) days++;
      } else if (age >= 7 && age < 14) {
        previousKm += d.distanceKm;
      }
    }
    final b = StringBuffer('My week on Territory\n');
    b.writeln('Distance: ${km.toStringAsFixed(1)} km');
    b.writeln('Active time: $minutes min');
    b.writeln('Active days: $days/7');
    b.writeln('Sessions: $sessions');
    if (steps > 0) b.writeln('Steps: $steps');
    if (previousKm > 0) {
      final change = (km - previousKm) / previousKm * 100;
      b.writeln(
          'vs previous week: ${change >= 0 ? '+' : ''}${change.toStringAsFixed(0)}% distance');
    }
    return b.toString().trimRight();
  }
}
