import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/custom_goals.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/pro_engine/adapter.dart';
import 'package:territory_app/pro_engine/engine.dart';
import 'package:territory_app/pro_engine/insights.dart';
import 'package:territory_app/pro_engine/learning.dart';
import 'package:territory_app/pro_engine/models.dart';

void main() {
  final today = DateTime(2026, 11, 28);

  List<WorkoutRecord> steady({int fromDay = 1}) => [
        for (var i = fromDay; i < fromDay + 28; i += 2)
          WorkoutRecord(
              date: today.subtract(Duration(days: i)),
              type: 'run',
              durationMin: 30,
              rpe: 5),
      ];
  List<DailyRecovery> normalRec() => [
        for (var i = 1; i <= 28; i++)
          DailyRecovery(
              date: today.subtract(Duration(days: i)),
              sleepHours: 7.5 + (i % 3) * 0.2,
              restingHr: 60 + (i % 2).toDouble()),
      ];
  List<DailyRecovery> goodToday() => [
        ...normalRec(),
        DailyRecovery(date: today, sleepHours: 7.6, restingHr: 60, soreness: 1)
      ];
  List<DailyRecovery> badToday() => [
        ...normalRec(),
        DailyRecovery(date: today, sleepHours: 4.5, restingHr: 72, soreness: 4)
      ];

  const met = GoalSnapshot(
      label: 'Active days', unit: 'days', progress: 4, target: 4);
  const onTrack = GoalSnapshot(
      label: 'Active days', unit: 'days', progress: 3, target: 4);
  const behind = GoalSnapshot(
      label: 'Active days', unit: 'days', progress: 1, target: 4);

  test('goal status thresholds', () {
    expect(met.status, GoalStatus.met);
    expect(onTrack.status, GoalStatus.onTrack);
    expect(behind.status, GoalStatus.behind);
    const zero =
        GoalSnapshot(label: 'Steps', unit: 'steps', progress: 5, target: 0);
    expect(zero.status, GoalStatus.behind);
  });

  test('goal reached -> push is held back to maintain', () {
    final base = PerformanceCoach(steady(), goodToday(), LearningState())
        .decide(today);
    expect(base.mode, DailyMode.push);
    final d = PerformanceCoach(steady(), goodToday(), LearningState())
        .decide(today, goal: met);
    expect(d.mode, DailyMode.maintain);
    expect(d.reasons.any((r) => r.contains('no need to push harder')), true);
  });

  test('goal on track does not change the mode', () {
    final d = PerformanceCoach(steady(), goodToday(), LearningState())
        .decide(today, goal: onTrack);
    expect(d.mode, DailyMode.push);
    expect(d.reasons.any((r) => r.contains('Goal on track')), true);
  });

  test('goal behind never overrides recovery', () {
    final d = PerformanceCoach(steady(), badToday(), LearningState())
        .decide(today, goal: behind);
    expect(d.mode, DailyMode.recover);
    expect(d.reasons.any((r) => r.contains('recovery and load come first')),
        true);
  });

  test('goal behind keeps push but the plan stays within +10%', () {
    final w = steady();
    final d = PerformanceCoach(w, goodToday(), LearningState())
        .decide(today, goal: behind);
    expect(d.mode, DailyMode.push);
    final s = AdaptivePlan.next(w, d, today);
    expect(s.durationMin <= 30 * 1.1, true);
  });

  test('new user: not enough data, low confidence, maintain', () {
    final d = PerformanceCoach([], [], LearningState()).decide(today);
    expect(d.hasEnoughData, false);
    expect(d.mode, DailyMode.maintain);
    expect(d.confidence < 0.5, true);
  });

  test('few sessions: confidence capped and the user is told', () {
    final w = [
      for (final i in [20, 10, 3])
        WorkoutRecord(
            date: today.subtract(Duration(days: i)),
            type: 'run',
            durationMin: 30,
            rpe: 5),
    ];
    final d = PerformanceCoach(w, [], LearningState()).decide(today);
    expect(d.hasEnoughData, true);
    expect(d.confidence <= 0.5, true);
    expect(d.reasons.any((r) => r.contains('Only 3 recorded days')), true);
  });

  test('after a long break the coach eases in instead of pushing', () {
    final d = PerformanceCoach(steady(fromDay: 13), normalRec(), LearningState())
        .decide(today);
    expect(d.mode, DailyMode.maintain);
    expect(d.reasons.any((r) => r.contains('away for 13 days')), true);
  });

  test('DataQuality ignores future-dated records', () {
    final w = [
      WorkoutRecord(
          date: today.add(const Duration(days: 3)),
          type: 'run',
          durationMin: 30),
      WorkoutRecord(
          date: today.subtract(const Duration(days: 2)),
          type: 'run',
          durationMin: 30),
    ];
    final q = DataQuality.assess(w, today);
    expect(q.sessions28, 1);
    expect(q.daysSinceLast, 2);
  });

  test('goalFrom builds a snapshot from real daily history', () {
    final goal = CustomGoal.create(GoalMetric.activeDays, 4)!;
    final history = [
      for (var i = 0; i < 3; i++)
        DailyActivity(
            date: today.subtract(Duration(days: i)),
            steps: 5000,
            distanceKm: 3,
            activeSeconds: 1800,
            activeCalories: 150,
            sessions: 1),
    ];
    final snap = ProEngineAdapter.goalFrom(goal, history, today)!;
    expect(snap.progress, 3);
    expect(snap.status, GoalStatus.onTrack);
    expect(ProEngineAdapter.goalFrom(null, history, today), isNull);
  });
}
