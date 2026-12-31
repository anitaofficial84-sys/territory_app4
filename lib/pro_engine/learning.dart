import 'dart:math';

/// Closed learning loop (simple + explainable).
/// Feedback on a recommendation nudges how much load THIS user tolerates.
enum CoachFeedback { tooHard, justRight, tooEasy, skipped }

class LearningState {
  /// Multiplies the load-ratio thresholds. <1 = more cautious, >1 = more aggressive.
  double loadTolerance;
  int tooHardCount, tooEasyCount, totalFeedback;

  LearningState({
    this.loadTolerance = 1.0,
    this.tooHardCount = 0,
    this.tooEasyCount = 0,
    this.totalFeedback = 0,
  });

  void record(CoachFeedback f) {
    totalFeedback++;
    switch (f) {
      case CoachFeedback.tooHard:
        tooHardCount++;
        loadTolerance -= 0.03; // back off faster than we push
        break;
      case CoachFeedback.tooEasy:
        tooEasyCount++;
        loadTolerance += 0.015;
        break;
      case CoachFeedback.justRight:
      case CoachFeedback.skipped:
        break;
    }
    loadTolerance = min(1.15, max(0.85, loadTolerance)); // safety bounds
  }

  Map<String, dynamic> toJson() => {
        'loadTolerance': loadTolerance,
        'tooHardCount': tooHardCount,
        'tooEasyCount': tooEasyCount,
        'totalFeedback': totalFeedback,
      };

  factory LearningState.fromJson(Map<String, dynamic> j) {
    final rawTol = (j['loadTolerance'] as num?)?.toDouble() ?? 1.0;
    final tol = rawTol.isFinite ? min(1.15, max(0.85, rawTol)) : 1.0;
    return LearningState(
      loadTolerance: tol,
      tooHardCount: max(0, (j['tooHardCount'] as num?)?.toInt() ?? 0),
      tooEasyCount: max(0, (j['tooEasyCount'] as num?)?.toInt() ?? 0),
      totalFeedback: max(0, (j['totalFeedback'] as num?)?.toInt() ?? 0),
    );
  }
}
