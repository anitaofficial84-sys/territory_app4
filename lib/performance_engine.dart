import 'daily_activity.dart';
import 'performance_snapshot.dart';

/// Pure calculation layer for Territory performance tracking.
///
/// No Firebase, UI, Health Connect, or external AI dependency lives here.
/// This keeps the performance layer deterministic and testable.
class PerformanceEngine {
  const PerformanceEngine();

  PerformanceSnapshot calculate({
    required List<DailyActivity> history,
    required DateTime periodEnd,
    int periodDays = 7,
  }) {
    if (periodDays <= 0) {
      throw ArgumentError.value(
        periodDays,
        'periodDays',
        'Must be greater than zero.',
      );
    }

    final end = DateTime(periodEnd.year, periodEnd.month, periodEnd.day);
    // Calendar arithmetic (not Duration) so DST changes cannot shift the window.
    final start = DateTime(end.year, end.month, end.day - (periodDays - 1));
    final current = _range(history, start, end);

    final previousEnd = DateTime(start.year, start.month, start.day - 1);
    final previousStart = DateTime(
      previousEnd.year,
      previousEnd.month,
      previousEnd.day - (periodDays - 1),
    );
    final previous = _range(history, previousStart, previousEnd);

    final activeDays = current.where((d) => d.hasActivity).length;
    final totals = _totals(current);
    final previousTotals = _totals(previous);

    final avgSteps =
        activeDays == 0 ? 0.0 : totals.steps / activeDays;
    final avgDistance =
        activeDays == 0 ? 0.0 : totals.distanceKm / activeDays;
    final avgMinutes =
        activeDays == 0 ? 0.0 : totals.activeMinutes / activeDays;

    final consistencyScore =
        (activeDays / periodDays * 100).clamp(0, 100).toDouble();

    final stepChange = _percentChange(totals.steps, previousTotals.steps);
    final distanceChange =
        _percentChange(totals.distanceKm, previousTotals.distanceKm);
    final minutesChange =
        _percentChange(totals.activeMinutes, previousTotals.activeMinutes);

    return PerformanceSnapshot(
      periodStart: start,
      periodEnd: end,
      activeDays: activeDays,
      totalSteps: totals.steps,
      totalDistanceKm: totals.distanceKm,
      totalActiveMinutes: totals.activeMinutes,
      totalActiveCalories: totals.calories,
      averageStepsPerActiveDay: avgSteps,
      averageDistanceKmPerActiveDay: avgDistance,
      averageActiveMinutesPerActiveDay: avgMinutes,
      stepChangePercent: stepChange,
      distanceChangePercent: distanceChange,
      activeMinutesChangePercent: minutesChange,
      consistencyScore: consistencyScore,
      trend: _trend(stepChange, distanceChange, minutesChange),
    );
  }

  List<DailyActivity> _range(
    List<DailyActivity> history,
    DateTime start,
    DateTime end,
  ) {
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    final byDay = <DateTime, DailyActivity>{};

    // DailyActivity is a per-day aggregate. If legacy data contains duplicate
    // dates, keep the last supplied snapshot instead of double-counting it.
    for (final item in history) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      if (!day.isBefore(startDay) && !day.isAfter(endDay)) {
        byDay[day] = item;
      }
    }
    return byDay.values.toList();
  }

  _Totals _totals(List<DailyActivity> days) {
    return days.fold(
      const _Totals(),
      (sum, day) => _Totals(
        steps: sum.steps + day.steps,
        distanceKm: sum.distanceKm + day.distanceKm,
        activeMinutes: sum.activeMinutes + day.activeMinutes,
        calories: sum.calories + day.activeCalories,
      ),
    );
  }

  double _percentChange(num current, num previous) {
    if (previous == 0) {
      return current == 0 ? 0 : 100;
    }
    return ((current - previous) / previous) * 100;
  }

  String _trend(double steps, double distance, double minutes) {
    final average = (steps + distance + minutes) / 3;
    if (average >= 5) return 'improving';
    if (average <= -5) return 'declining';
    return 'stable';
  }
}

class _Totals {
  final int steps;
  final double distanceKm;
  final int activeMinutes;
  final double calories;

  const _Totals({
    this.steps = 0,
    this.distanceKm = 0,
    this.activeMinutes = 0,
    this.calories = 0,
  });
}
