import 'package:flutter/material.dart';

import 'activity_model.dart';
import 'advanced_stats.dart';
import 'daily_activity.dart';
import 'territory_pro_intelligence.dart';

class TerritoryProIntelligenceScreen extends StatelessWidget {
  const TerritoryProIntelligenceScreen({
    super.key,
    required this.history,
    required this.activities,
  });

  final List<DailyActivity> history;
  final List<Activity> activities;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const engine = TerritoryProIntelligence();
    final p = engine.performanceScore(history: history, now: now);
    final load = engine.trainingLoad(activities: activities, now: now);
    final prs = engine.personalRecords(activities: activities, now: now);
    final review = engine.weeklyReview(history: history, activities: activities, now: now);

    return Scaffold(
      appBar: AppBar(title: const Text('Performance Intelligence')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card('Territory Performance Score', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.score.toString() + '/100', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text('Consistency ' + p.consistency.toString() + ' • Trend ' + p.trend.toString() + ' • Activity ' + p.activity.toString()),
            const SizedBox(height: 8),
            Text('7d ' + p.snapshot7d.trend + ' • 30d ' + p.snapshot30d.trend + ' • 90d ' + p.snapshot90d.trend, style: const TextStyle(color: Colors.grey)),
          ])),
          const SizedBox(height: 12),
          _card('Training Load Intelligence', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(load.current7d.toStringAsFixed(0) + ' load units', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
            Text('Recent 28d weekly baseline: ' + load.previous28dWeeklyAverage.toStringAsFixed(0), style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 8),
            Text(load.status == 'high'
                ? 'High relative load — keep the next session controlled.'
                : load.status == 'elevated'
                    ? 'Load is elevated versus your recent baseline.'
                    : 'Load is within your recent baseline range.'),
          ])),
          const SizedBox(height: 12),
          _card('PR Intelligence', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (prs.isEmpty) const Text('No new 1/5/10 km record detected in current history.'),
            for (final pr in prs) ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(pr.distanceKm.toStringAsFixed(0) + ' km'),
              subtitle: Text(StatsFormat.pace(pr.paceMinPerKm) + ' • ' + _date(pr.date)),
              trailing: pr.isRecent ? const Chip(label: Text('NEW')) : null,
            ),
          ])),
          const SizedBox(height: 12),
          _card('AI Weekly Review', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(review.headline, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final insight in review.insights) Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('• ' + insight),
            ),
            const Divider(),
            Text('Next focus: ' + review.nextFocus, style: const TextStyle(fontWeight: FontWeight.w700)),
          ])),
        ],
      ),
    );
  }

  Widget _card(String title, Widget child) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        child,
      ]),
    ),
  );

  String _date(DateTime d) =>
      d.day.toString().padLeft(2, '0') + '/' +
      d.month.toString().padLeft(2, '0') + '/' +
      d.year.toString();
}
