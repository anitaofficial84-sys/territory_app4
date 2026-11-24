enum GpsConfidenceLevel { excellent, good, fair, poor }

class GpsConfidenceAssessment {
  final GpsConfidenceLevel level;
  final double score;
  final String reason;

  const GpsConfidenceAssessment(this.level, this.score, this.reason);

  static GpsConfidenceAssessment assess({
    required double accuracyM,
    required double reportedSpeedMps,
    required double derivedSpeedMps,
    required bool hasFreshMotion,
    required bool motionSuggestsStill,
  }) {
    if (!accuracyM.isFinite || accuracyM <= 0) {
      return const GpsConfidenceAssessment(GpsConfidenceLevel.poor, 0.0, 'invalid accuracy');
    }
    double score = accuracyM <= 5 ? 1.0 : accuracyM <= 10 ? 0.82 : accuracyM <= 20 ? 0.58 : 0.28;
    if (hasFreshMotion && motionSuggestsStill && accuracyM > 8 && derivedSpeedMps > 0.8) {
      score -= 0.22;
    }
    if (reportedSpeedMps.isFinite && derivedSpeedMps.isFinite && reportedSpeedMps >= 0 &&
        (reportedSpeedMps - derivedSpeedMps).abs() > 4) {
      score -= 0.12;
    }
    score = score.clamp(0.0, 1.0).toDouble();
    final level = score >= 0.85
        ? GpsConfidenceLevel.excellent
        : score >= 0.68
            ? GpsConfidenceLevel.good
            : score >= 0.45
                ? GpsConfidenceLevel.fair
                : GpsConfidenceLevel.poor;
    return GpsConfidenceAssessment(level, score, level.name);
  }
}
