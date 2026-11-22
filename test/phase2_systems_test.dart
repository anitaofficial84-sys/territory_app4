import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/challenge_system.dart';
import 'package:territory_app/daily_activity.dart';
import 'package:territory_app/path_suggestion_engine.dart';
import 'package:territory_app/performance_engine.dart';

void main() {
  final end = DateTime(2026, 11, 22);

  List<DailyActivity> history() => [
        DailyActivity(
          date: DateTime(2026, 11, 22),
          steps: 9000,
          distanceKm: 6,
          activeSeconds: 3600,
          activeCalories: 400,
          sessions: 1,
        ),
        DailyActivity(
          date: DateTime(2026, 11, 21),
          steps: 8500,
          distanceKm: 5,
          activeSeconds: 3000,
          activeCalories: 350,
          sessions: 1,
        ),
        DailyActivity(
          date: DateTime(2026, 11, 20),
          steps: 7000,
          distanceKm: 4,
          activeSeconds: 2400,
          activeCalories: 300,
          sessions: 1,
        ),
        DailyActivity(
          date: DateTime(2026, 11, 19),
          steps: 6500,
          distanceKm: 3,
          activeSeconds: 1800,
          activeCalories: 250,
          sessions: 1,
        ),
        DailyActivity(
          date: DateTime(2026, 11, 18),
          steps: 5000,
          distanceKm: 2,
          activeSeconds: 1200,
          activeCalories: 180,
          sessions: 1,
        ),
      ];

  test('path suggestion chooses consistency for low active days', () {
    final performance = const PerformanceEngine().calculate(
      history: [history().first],
      periodEnd: end,
    );

    final path = const PathSuggestionEngine().suggest(performance);

    expect(path.type, PathType.consistency);
  });

  test('challenge system generates usable challenges', () {
    final performance = const PerformanceEngine().calculate(
      history: history(),
      periodEnd: end,
    );

    final challenges =
        const ChallengeSystem().generate(performance: performance);

    expect(challenges.length, 3);
    expect(challenges.every((c) => c.target > 0), isTrue);
    expect(challenges.first.progress(history(), end), greaterThan(0));
  });
}
