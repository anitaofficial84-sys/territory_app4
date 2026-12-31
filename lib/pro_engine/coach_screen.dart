import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../custom_goals.dart';
import '../daily_activity.dart';
import '../ui_kit.dart';
import '../wearable_data.dart';
import 'adapter.dart';
import 'engine.dart';
import 'insights.dart';
import 'learning.dart';
import 'models.dart';
import 'resting_hr.dart';

const String _learningKey = 'territory_coach_learning_v1';
const String _sorenessKey = 'territory_soreness_v1';

class CoachScreen extends StatefulWidget {
  const CoachScreen({
    super.key,
    required this.history,
    this.wearable = const <WearableDailySample>[],
  });

  final List<DailyActivity> history;
  final List<WearableDailySample> wearable;

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  LearningState _learning = LearningState();
  Map<String, int> _soreness = <String, int>{};
  List<DailyRecovery> _restingHr = <DailyRecovery>[];
  CustomGoal? _goal;
  bool _thanked = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final hr = await RestingHrStore.load();
    if (mounted) setState(() => _restingHr = hr);
    final goal = await CustomGoalStore.load();
    if (mounted) setState(() => _goal = goal);
    final sRaw = prefs.getString(_sorenessKey);
    if (sRaw != null) {
      try {
        final j = jsonDecode(sRaw);
        if (j is Map<String, dynamic> && mounted) {
          setState(() => _soreness = {
                for (final e in j.entries)
                  if (e.value is num) e.key: (e.value as num).toInt(),
              });
        }
      } catch (_) {
        // corrupt value: ignore
      }
    }
    final raw = prefs.getString(_learningKey);
    if (raw == null) return;
    try {
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic> && mounted) {
        setState(() => _learning = LearningState.fromJson(json));
      }
    } catch (_) {
      // corrupt value: keep defaults
    }
  }

  Future<void> _feedback(CoachFeedback f) async {
    _learning.record(f);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_learningKey, jsonEncode(_learning.toJson()));
    if (mounted) setState(() => _thanked = true);
  }

  Future<void> _setSoreness(int v) async {
    final key = ProEngineAdapter.dayKey(DateTime.now());
    final next = Map<String, int>.from(_soreness)..[key] = v;
    while (next.length > 60) {
      final oldest = (next.keys.toList()..sort()).first;
      next.remove(oldest);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sorenessKey, jsonEncode(next));
    if (mounted) setState(() => _soreness = next);
  }

  String _modeLabel(DailyMode m) => switch (m) {
        DailyMode.push => 'PUSH',
        DailyMode.maintain => 'MAINTAIN',
        DailyMode.recover => 'RECOVER',
      };

  Color _modeColor(DailyMode m) => switch (m) {
        DailyMode.push => Colors.green,
        DailyMode.maintain => Colors.orange,
        DailyMode.recover => Colors.blueGrey,
      };

  Widget _bar(String label, double v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 100, child: Text(label)),
          Expanded(
            child: LinearProgressIndicator(
              value: (v / 100).clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          SizedBox(width: 40, child: Text(v.round().toString(), textAlign: TextAlign.end)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final workouts = ProEngineAdapter.workoutsFrom(widget.history);
    final recovery = ProEngineAdapter.withSoreness(
        [...ProEngineAdapter.recoveryFrom(widget.wearable), ..._restingHr],
        _soreness);
    final goal = ProEngineAdapter.goalFrom(_goal, widget.history, now);
    final decision =
        PerformanceCoach(workouts, recovery, _learning).decide(now, goal: goal);
    final score = PerformanceScoreEngine.compute(workouts, decision, now);
    final next = AdaptivePlan.next(workouts, decision, now);
    final week = WeeklyReview.build(workouts, decision, now);
    final plateau = PlateauDetector.detect(workouts, now);

    return Scaffold(
      appBar: AppBar(title: const Text('Today\'s plan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Chip(
                      label: Text(
                          decision.hasEnoughData
                              ? _modeLabel(decision.mode)
                              : 'BUILDING BASELINE',
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w800)),
                      backgroundColor: decision.hasEnoughData
                          ? _modeColor(decision.mode)
                          : Soft.muted,
                    ),
                    const SizedBox(width: 12),
                    Text('Confidence ${(decision.confidence * 100).round()}%'),
                  ]),
                  const SizedBox(height: 8),
                  for (final r in decision.reasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('\u2022 $r'),
                    ),
                  const Divider(),
                  Text(next.title,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${next.durationMin.round()} min \u2022 ${next.intensity}'),
                  for (final r in next.reasons) Text(r),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Performance score: ${score.total.round()} / 100',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _bar('Training', score.training),
                  _bar('Recovery', score.recovery),
                  _bar('Consistency', score.consistency),
                  _bar('Progress', score.progress),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Weekly review',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('${week.sessions} sessions on ${week.activeDays} days \u2022 ${week.distanceKm.toStringAsFixed(1)} km'),
                  Text('Load vs last week: ${week.loadChangePct >= 0 ? '+' : ''}${week.loadChangePct.round()}%'),
                  for (final p in week.newPRs)
                    Text('New PR: ${p.label} ${p.value.toStringAsFixed(2)} ${p.unit}'),
                  const SizedBox(height: 6),
                  Text('Weakest area: ${week.weakArea}'),
                  Text('Next week: ${week.nextWeekFocus}'),
                  if (plateau.plateau) ...[
                    const SizedBox(height: 6),
                    const Text('Progress looks flat:',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    for (final c in plateau.possibleContributors) Text('\u2022 $c'),
                  ],
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('How does your body feel today?',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (var i = 1; i <= 5; i++)
                      ChoiceChip(
                        label: Text('$i'),
                        selected: _soreness[ProEngineAdapter.dayKey(now)] == i,
                        onSelected: (_) => _setSoreness(i),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  const Text('1 = fresh, 5 = very sore',
                      style: TextStyle(fontSize: 12, color: Soft.muted)),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('How was your last session?',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_thanked)
                    const Text('Thanks - your plan will adapt.')
                  else
                    Wrap(spacing: 8, children: [
                      OutlinedButton(
                          onPressed: () => _feedback(CoachFeedback.tooHard),
                          child: const Text('Too hard')),
                      OutlinedButton(
                          onPressed: () => _feedback(CoachFeedback.justRight),
                          child: const Text('Just right')),
                      OutlinedButton(
                          onPressed: () => _feedback(CoachFeedback.tooEasy),
                          child: const Text('Too easy')),
                    ]),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(proDisclaimerText,
                style: TextStyle(fontSize: 12, color: Soft.muted)),
          ),
        ],
      ),
    );
  }
}

const String proDisclaimerText =
    'Estimates based on your own data, not guarantees. Not medical advice - '
    'if something feels wrong, rest and consult a doctor. Effort is estimated '
    'from your speed until you log how sessions felt.';
