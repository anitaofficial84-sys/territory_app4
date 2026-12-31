import 'daily_activity.dart';
import 'performance_snapshot.dart';
import 'security/data_integrity.dart';

enum ChallengeMetric { steps, distanceKm, activeMinutes, activeDays }

class Challenge {
  final String id;
  final String title;
  final String description;
  final ChallengeMetric metric;
  final double target;
  final int durationDays;

  const Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.metric,
    required this.target,
    required this.durationDays,
  });

  double progress(List<DailyActivity> history, DateTime endDate) {
    if (durationDays <= 0) return 0;

    final end = DateTime(endDate.year, endDate.month, endDate.day);
    // Calendar arithmetic (not Duration) so DST changes cannot shift the window.
    final start = DateTime(end.year, end.month, end.day - (durationDays - 1));

    // DailyActivity is a per-day aggregate: keep the last snapshot per day so
    // duplicate legacy entries are not double counted (same as PerformanceEngine).
    final byDay = <DateTime, DailyActivity>{};
    for (final d in history) {
      if (!DataIntegrity.isValidDailyActivity(d)) continue;
      final day = DateTime(d.date.year, d.date.month, d.date.day);
      if (!day.isBefore(start) && !day.isAfter(end)) {
        byDay[day] = d;
      }
    }
    final days = byDay.values;

    switch (metric) {
      case ChallengeMetric.steps:
        return days.fold<int>(0, (sum, d) => sum + d.steps).toDouble();
      case ChallengeMetric.distanceKm:
        return days.fold<double>(0, (sum, d) => sum + d.distanceKm);
      case ChallengeMetric.activeMinutes:
        return days.fold<int>(0, (sum, d) => sum + d.activeMinutes).toDouble();
      case ChallengeMetric.activeDays:
        return days.where((d) => d.hasActivity).length.toDouble();
    }
  }

  double completion(List<DailyActivity> history, DateTime endDate) {
    if (target <= 0 || durationDays <= 0) return 0;
    return (progress(history, endDate) / target).clamp(0, 1).toDouble();
  }

  bool isComplete(List<DailyActivity> history, DateTime endDate) =>
      completion(history, endDate) >= 1;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'metric': metric.name,
        'target': target,
        'duration_days': durationDays,
      };
}

class ChallengeSystem {
  const ChallengeSystem();

  List<Challenge> generate({
    required PerformanceSnapshot performance,
    int count = 3,
  }) {
    if (count <= 0) return [];

    final candidates = <Challenge>[
      Challenge(
        id: 'consistency_7d',
        title: '7-day consistency',
        description: 'Be active on at least 5 days this week.',
        metric: ChallengeMetric.activeDays,
        target: 5,
        durationDays: 7,
      ),
      Challenge(
        id: 'movement_7d',
        title: 'Movement week',
        description: 'Accumulate 30 active minutes this week.',
        metric: ChallengeMetric.activeMinutes,
        target: 30,
        durationDays: 7,
      ),
      Challenge(
        id: 'distance_7d',
        title: 'Distance builder',
        description: 'Cover 10 km across the week.',
        metric: ChallengeMetric.distanceKm,
        target: 10,
        durationDays: 7,
      ),
    ];

    if (performance.totalSteps >= 30000) {
      candidates[2] = const Challenge(
        id: 'distance_7d_plus',
        title: 'Distance builder+',
        description: 'Progress gradually at a comfortable pace.',
        metric: ChallengeMetric.distanceKm,
        target: 15,
        durationDays: 7,
      );
    }

    return candidates.take(count).toList();
  }
}
