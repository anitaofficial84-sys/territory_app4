import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/pro_engine/adapter.dart';
import 'package:territory_app/pro_engine/engine.dart';
import 'package:territory_app/pro_engine/insights.dart';
import 'package:territory_app/pro_engine/learning.dart';
import 'package:territory_app/pro_engine/models.dart';

void main() {
  final today = DateTime(2026, 11, 28);

  List<WorkoutRecord> steady() => [
        for (var i = 1; i <= 28; i += 2)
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

  test('new user -> maintain, low confidence', () {
    final d = PerformanceCoach([], [], LearningState()).decide(today);
    expect(d.mode, DailyMode.maintain);
    expect(d.confidence < 0.5, true);
  });

  test('steady training + good recovery -> push', () {
    final rec = [
      ...normalRec(),
      DailyRecovery(date: today, sleepHours: 7.6, restingHr: 60, soreness: 1)
    ];
    final d = PerformanceCoach(steady(), rec, LearningState()).decide(today);
    expect(d.mode, DailyMode.push);
  });

  test('bad sleep + high HR + sore -> recover', () {
    final rec = [
      ...normalRec(),
      DailyRecovery(date: today, sleepHours: 4.5, restingHr: 72, soreness: 4)
    ];
    final d = PerformanceCoach(steady(), rec, LearningState()).decide(today);
    expect(d.mode, DailyMode.recover);
  });

  test('sudden load spike -> not push', () {
    final w = [
      ...steady(),
      for (var i = 0; i < 6; i++)
        WorkoutRecord(
            date: today.subtract(Duration(days: i)),
            type: 'run',
            durationMin: 90,
            rpe: 8),
    ];
    final d = PerformanceCoach(w, normalRec(), LearningState()).decide(today);
    expect(d.mode != DailyMode.push, true);
  });

  test('feedback stays inside safety bounds', () {
    final l = LearningState();
    for (var i = 0; i < 50; i++) {
      l.record(CoachFeedback.tooHard);
    }
    expect(l.loadTolerance, 0.85);
    for (var i = 0; i < 200; i++) {
      l.record(CoachFeedback.tooEasy);
    }
    expect(l.loadTolerance, 1.15);
  });

  test('plateau: flat identical sessions flagged', () {
    final w = [
      for (var i = 0; i < 40; i += 2)
        WorkoutRecord(
            date: today.subtract(Duration(days: i)),
            type: 'run',
            durationMin: 30,
            rpe: 5),
    ];
    expect(PlateauDetector.detect(w, today).plateau, true);
  });

  test('new PR detected this week', () {
    final w = [
      WorkoutRecord(
          date: today.subtract(const Duration(days: 20)),
          type: 'run',
          durationMin: 30,
          distanceKm: 4),
      WorkoutRecord(
          date: today.subtract(const Duration(days: 2)),
          type: 'run',
          durationMin: 40,
          distanceKm: 6),
    ];
    expect(
        PRIntelligence.find(w, today)
            .any((p) => p.isNew && p.label == 'Longest run'),
        true);
  });

  test('adaptive plan never jumps more than 10%', () {
    final w = steady();
    final d = PerformanceCoach(w, normalRec(), LearningState()).decide(today);
    final s = AdaptivePlan.next(w, d, today);
    expect(s.durationMin <= 30 * 1.1, true);
  });

  test('soreness check-in is merged into recovery records', () {
    final rec = ProEngineAdapter.withSoreness(
        [], {ProEngineAdapter.dayKey(today): 5});
    expect(rec.length, 1);
    expect(rec.first.soreness, 5);
  });

  test('high soreness alone downgrades push to maintain', () {
    final rec = ProEngineAdapter.withSoreness(
        normalRec(), {ProEngineAdapter.dayKey(today): 5});
    final d = PerformanceCoach(steady(), rec, LearningState()).decide(today);
    expect(d.mode, DailyMode.maintain);
  });
}
