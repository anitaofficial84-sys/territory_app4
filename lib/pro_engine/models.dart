/// Territory Pro coach - data foundation. Pure Dart, no dependencies.

class WorkoutRecord {
  final DateTime date;
  final String type;
  final double durationMin;
  final double distanceKm;
  final int? rpe; // 1-10 perceived effort, optional

  const WorkoutRecord({
    required this.date,
    required this.type,
    required this.durationMin,
    this.distanceKm = 0,
    this.rpe,
  });

  /// Session load = duration x effort. Missing RPE defaults to 5 (moderate).
  double get load => durationMin * (rpe ?? 5);
}

class DailyRecovery {
  final DateTime date;
  final double? sleepHours;
  final double? restingHr;
  final int? soreness; // 1 (fresh) - 5 (very sore)

  const DailyRecovery({
    required this.date,
    this.sleepHours,
    this.restingHr,
    this.soreness,
  });
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Every recommendation carries its reasons (explainability rule).
class Explained<T> {
  final T value;
  final List<String> reasons;
  final double confidence; // 0..1, based on how much data we have
  const Explained(this.value, this.reasons, this.confidence);
}

const String proDisclaimer =
    'Estimates based on your own data, not guarantees. '
    'Not medical advice - if something feels wrong, rest and consult a doctor.';
