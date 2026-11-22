import 'performance_snapshot.dart';

enum PathType { recovery, consistency, endurance, distance, steps }

class PathSuggestion {
  final PathType type;
  final String title;
  final String reason;
  final String action;
  final int priority;

  const PathSuggestion({
    required this.type,
    required this.title,
    required this.reason,
    required this.action,
    required this.priority,
  });

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'title': title,
        'reason': reason,
        'action': action,
        'priority': priority,
      };
}

/// Deterministic next-path selector for the free system.
///
/// It only consumes Territory's own performance data. No external AI or
/// network dependency is involved.
class PathSuggestionEngine {
  const PathSuggestionEngine();

  PathSuggestion suggest(PerformanceSnapshot performance) {
    if (performance.activeDays <= 1) {
      return const PathSuggestion(
        type: PathType.consistency,
        title: 'Build consistency',
        reason: 'Your recent activity is spread across too few active days.',
        action: 'Add short, manageable activity sessions on more days.',
        priority: 1,
      );
    }

    if (performance.consistencyScore < 50) {
      return const PathSuggestion(
        type: PathType.consistency,
        title: 'Stabilise your week',
        reason: 'Your activity is present, but the week is not yet consistent.',
        action: 'Aim for regular activity before increasing intensity.',
        priority: 1,
      );
    }

    if (performance.activeMinutesChangePercent < -15) {
      return const PathSuggestion(
        type: PathType.recovery,
        title: 'Recover and rebuild',
        reason: 'Active time is trending down compared with the previous period.',
        action: 'Keep activity easy and rebuild your routine gradually.',
        priority: 1,
      );
    }

    if (performance.distanceChangePercent > 10) {
      return const PathSuggestion(
        type: PathType.endurance,
        title: 'Build endurance',
        reason: 'Your distance is trending upward.',
        action: 'Progress duration gradually while keeping effort controlled.',
        priority: 2,
      );
    }

    if (performance.stepChangePercent > 10) {
      return const PathSuggestion(
        type: PathType.steps,
        title: 'Increase daily movement',
        reason: 'Your step volume is improving.',
        action: 'Keep the upward trend with small, sustainable increases.',
        priority: 2,
      );
    }

    return const PathSuggestion(
      type: PathType.consistency,
      title: 'Maintain momentum',
      reason: 'Your recent performance is broadly stable.',
      action: 'Keep your current routine and focus on consistency.',
      priority: 3,
    );
  }
}
