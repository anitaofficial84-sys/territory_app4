import 'daily_activity.dart';

/// A calculated, UI-agnostic summary of recent activity performance.
///
/// This class deliberately contains derived metrics only. Raw activity remains
/// in DailyActivity so the future recommendation/decision engine can consume
/// the same source data without coupling to the UI.
class PerformanceSnapshot {
  final DateTime periodStart;
  final DateTime periodEnd;
  final int activeDays;
  final int totalSteps;
  final double totalDistanceKm;
  final int totalActiveMinutes;
  final double totalActiveCalories;
  final double averageStepsPerActiveDay;
  final double averageDistanceKmPerActiveDay;
  final double averageActiveMinutesPerActiveDay;
  final double stepChangePercent;
  final double distanceChangePercent;
  final double activeMinutesChangePercent;
  final double consistencyScore;
  final String trend;

  const PerformanceSnapshot({
    required this.periodStart,
    required this.periodEnd,
    required this.activeDays,
    required this.totalSteps,
    required this.totalDistanceKm,
    required this.totalActiveMinutes,
    required this.totalActiveCalories,
    required this.averageStepsPerActiveDay,
    required this.averageDistanceKmPerActiveDay,
    required this.averageActiveMinutesPerActiveDay,
    required this.stepChangePercent,
    required this.distanceChangePercent,
    required this.activeMinutesChangePercent,
    required this.consistencyScore,
    required this.trend,
  });

  Map<String, dynamic> toJson() => {
        'period_start': periodStart.toIso8601String(),
        'period_end': periodEnd.toIso8601String(),
        'active_days': activeDays,
        'total_steps': totalSteps,
        'total_distance_km': totalDistanceKm,
        'total_active_minutes': totalActiveMinutes,
        'total_active_calories': totalActiveCalories,
        'average_steps_per_active_day': averageStepsPerActiveDay,
        'average_distance_km_per_active_day': averageDistanceKmPerActiveDay,
        'average_active_minutes_per_active_day':
            averageActiveMinutesPerActiveDay,
        'step_change_percent': stepChangePercent,
        'distance_change_percent': distanceChangePercent,
        'active_minutes_change_percent': activeMinutesChangePercent,
        'consistency_score': consistencyScore,
        'trend': trend,
      };

  factory PerformanceSnapshot.fromJson(Map<String, dynamic> json) {
    double d(String key) => (json[key] as num?)?.toDouble() ?? 0;
    int i(String key) => (json[key] as num?)?.toInt() ?? 0;

    return PerformanceSnapshot(
      periodStart: DateTime.parse(json['period_start'] as String),
      periodEnd: DateTime.parse(json['period_end'] as String),
      activeDays: i('active_days'),
      totalSteps: i('total_steps'),
      totalDistanceKm: d('total_distance_km'),
      totalActiveMinutes: i('total_active_minutes'),
      totalActiveCalories: d('total_active_calories'),
      averageStepsPerActiveDay: d('average_steps_per_active_day'),
      averageDistanceKmPerActiveDay:
          d('average_distance_km_per_active_day'),
      averageActiveMinutesPerActiveDay:
          d('average_active_minutes_per_active_day'),
      stepChangePercent: d('step_change_percent'),
      distanceChangePercent: d('distance_change_percent'),
      activeMinutesChangePercent: d('active_minutes_change_percent'),
      consistencyScore: d('consistency_score'),
      trend: json['trend'] as String? ?? 'stable',
    );
  }
}
