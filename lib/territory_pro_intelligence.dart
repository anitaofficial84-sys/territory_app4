import 'advanced_stats.dart';
import 'activity_model.dart';
import 'daily_activity.dart';
import 'performance_engine.dart';
import 'performance_snapshot.dart';

class TerritoryTrainingLoad {
  final double current7d;
  final double previous28dWeeklyAverage;
  final double ratio;
  final String status;
  const TerritoryTrainingLoad({required this.current7d, required this.previous28dWeeklyAverage, required this.ratio, required this.status});
  bool get warning => status == 'high';
}

class TerritoryPr {
  final double distanceKm;
  final int seconds;
  final DateTime date;
  final bool isRecent;
  const TerritoryPr({required this.distanceKm, required this.seconds, required this.date, required this.isRecent});
  double get paceMinPerKm => distanceKm <= 0 ? 0 : seconds / 60 / distanceKm;
}

class TerritoryPerformanceScore {
  final int score;
  final int consistency;
  final int trend;
  final int activity;
  final PerformanceSnapshot snapshot7d;
  final PerformanceSnapshot snapshot30d;
  final PerformanceSnapshot snapshot90d;
  const TerritoryPerformanceScore({required this.score, required this.consistency, required this.trend, required this.activity, required this.snapshot7d, required this.snapshot30d, required this.snapshot90d});
}

class TerritoryWeeklyReview {
  final DateTime weekStart;
  final DateTime weekEnd;
  final TerritoryPerformanceScore performance;
  final TerritoryTrainingLoad load;
  final List<TerritoryPr> newPrs;
  final String headline;
  final List<String> insights;
  final String nextFocus;
  const TerritoryWeeklyReview({required this.weekStart, required this.weekEnd, required this.performance, required this.load, required this.newPrs, required this.headline, required this.insights, required this.nextFocus});
  String toText() {
    final b = StringBuffer('Territory Pro — Weekly Review\n\n');
    b.writeln(headline);
    b.writeln('Performance score: ${performance.score}/100');
    b.writeln('7d load: ${load.current7d.toStringAsFixed(0)} (baseline ${load.previous28dWeeklyAverage.toStringAsFixed(0)})');
    for (final item in insights) b.writeln('• $item');
    if (newPrs.isNotEmpty) {
      b.writeln('New PRs:');
      for (final pr in newPrs) b.writeln('• ${pr.distanceKm.toStringAsFixed(0)} km — ${StatsFormat.pace(pr.paceMinPerKm)}');
    }
    b.writeln('Next focus: $nextFocus');
    return b.toString().trim();
  }
}

class TerritoryProIntelligence {
  const TerritoryProIntelligence();

  TerritoryPerformanceScore performanceScore({required List<DailyActivity> history, required DateTime now}) {
    const engine = PerformanceEngine();
    final s7 = engine.calculate(history: history, periodEnd: now, periodDays: 7);
    final s30 = engine.calculate(history: history, periodEnd: now, periodDays: 30);
    final s90 = engine.calculate(history: history, periodEnd: now, periodDays: 90);
    final consistency = ((s7.consistencyScore * .45) + (s30.consistencyScore * .35) + (s90.consistencyScore * .20)).round();
    final trendRaw = ((s7.stepChangePercent * .2) + (s7.distanceChangePercent * .5) + (s7.activeMinutesChangePercent * .3)).clamp(-100, 100);
    final trend = (50 + trendRaw / 2).round().clamp(0, 100).toInt();
    final activity = (((s7.activeDays / 7 * 100 * .45) + (s30.activeDays / 30 * 100 * .35) + (s90.activeDays / 90 * 100 * .20)).round()).clamp(0, 100);
    final score = ((consistency * .45) + (trend * .25) + (activity * .30)).round().clamp(0, 100).toInt();
    return TerritoryPerformanceScore(score: score, consistency: consistency.clamp(0, 100).toInt(), trend: trend, activity: activity.toInt(), snapshot7d: s7, snapshot30d: s30, snapshot90d: s90);
  }

  TerritoryTrainingLoad trainingLoad({required List<Activity> activities, required DateTime now}) {
    final end = DateTime(now.year, now.month, now.day);
    final start7 = DateTime(end.year, end.month, end.day - 6);
    final start35 = DateTime(end.year, end.month, end.day - 34);
    double loadOf(Activity a) => a.distanceKm * 10 + a.movingSeconds / 60;
    var current = 0.0;
    final previousWeeks = <double>[0, 0, 0, 0];
    for (final a in activities) {
      final d = DateTime(a.started.year, a.started.month, a.started.day);
      if (d.isBefore(start35) || d.isAfter(end)) continue;
      final load = loadOf(a);
      if (!d.isBefore(start7)) {
        current += load;
      } else {
        final daysAgo = end.difference(d).inDays;
        final bucket = ((daysAgo - 7) ~/ 7).clamp(0, 3);
        previousWeeks[bucket] += load;
      }
    }
    final baseline = previousWeeks.reduce((a, b) => a + b) / 4;
    final ratio = baseline <= 0 ? (current > 0 ? 2.0 : 1.0) : current / baseline;
    final status = ratio >= 1.5 ? 'high' : ratio >= 1.2 ? 'elevated' : 'normal';
    return TerritoryTrainingLoad(current7d: current, previous28dWeeklyAverage: baseline, ratio: ratio, status: status);
  }

  List<TerritoryPr> personalRecords({required List<Activity> activities, required DateTime now}) {
    final best = <double, BestEffort>{};
    final previous = <double, BestEffort>{};
    for (final a in activities) {
      for (final km in AdvancedStats.effortDistancesKm) {
        final effort = AdvancedStats.bestEffort(a, km);
        if (effort == null) continue;
        final oldBest = best[km];
        if (oldBest == null || effort.seconds < oldBest.seconds) best[km] = effort;
        if (effort.date.isBefore(now.subtract(const Duration(days: 7)))) {
          final old = previous[km];
          if (old == null || effort.seconds < old.seconds) previous[km] = effort;
        }
      }
    }
    final out = <TerritoryPr>[];
    for (final entry in best.entries) {
      final old = previous[entry.key];
      final recent = entry.value.date.isAfter(DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7)));
      if (old == null || entry.value.seconds < old.seconds) {
        out.add(TerritoryPr(distanceKm: entry.key, seconds: entry.value.seconds, date: entry.value.date, isRecent: recent));
      }
    }
    out.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return out;
  }

  TerritoryWeeklyReview weeklyReview({required List<DailyActivity> history, required List<Activity> activities, required DateTime now}) {
    final end = DateTime(now.year, now.month, now.day);
    final performance = performanceScore(history: history, now: now);
    final load = trainingLoad(activities: activities, now: now);
    final prs = personalRecords(activities: activities, now: now);
    final insights = <String>[
      '${performance.snapshot7d.activeDays}/7 active days this week.',
      '${performance.snapshot7d.totalDistanceKm.toStringAsFixed(1)} km recorded.',
      '${performance.snapshot7d.totalActiveMinutes} active minutes recorded.',
    ];
    if (performance.snapshot7d.distanceChangePercent >= 5) {
      insights.add('Distance is up ${performance.snapshot7d.distanceChangePercent.toStringAsFixed(0)}% vs the previous period.');
    } else if (performance.snapshot7d.distanceChangePercent <= -5) {
      insights.add('Distance is down ${performance.snapshot7d.distanceChangePercent.abs().toStringAsFixed(0)}% vs the previous period.');
    }
    insights.add(load.status == 'high' ? 'Training load is substantially above your recent baseline.' : load.status == 'elevated' ? 'Training load is above your recent baseline.' : 'Training load is within your recent baseline range.');
    final headline = prs.any((p) => p.isRecent) ? 'New performance records were detected this week.' : performance.score >= 70 ? 'Your current trend is strong and consistent.' : 'This week is an opportunity to build consistency.';
    final nextFocus = load.status == 'high' ? 'Keep the next sessions controlled and prioritize consistency over adding more volume.' : performance.snapshot7d.activeDays < 3 ? 'Aim for more consistent active days next week.' : 'Maintain consistency and build gradually from your current baseline.';
    return TerritoryWeeklyReview(weekStart: DateTime(end.year, end.month, end.day - 6), weekEnd: end, performance: performance, load: load, newPrs: prs.where((p) => p.isRecent).toList(), headline: headline, insights: insights, nextFocus: nextFocus);
  }
}
