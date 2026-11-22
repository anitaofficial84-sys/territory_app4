import 'daily_activity.dart';

/// Source-independent wearable/band contract.
///
/// Real Health Connect / watch SDK integration can implement this interface
/// later without changing Territory's data models or decision engine.
abstract interface class WearableDataSource {
  Future<WearableDailySample?> readDailySample(DateTime date);
}

class WearableDailySample {
  final DateTime date;
  final int steps;
  final double distanceKm;
  final int activeSeconds;
  final double activeCalories;
  final int heartRateSamples;
  final double? restingHeartRate;
  final double? spo2Percent;

  const WearableDailySample({
    required this.date,
    required this.steps,
    required this.distanceKm,
    required this.activeSeconds,
    required this.activeCalories,
    this.heartRateSamples = 0,
    this.restingHeartRate,
    this.spo2Percent,
  });

  DailyActivity toDailyActivity() => DailyActivity(
        date: DateTime(date.year, date.month, date.day),
        steps: steps,
        distanceKm: distanceKm,
        activeSeconds: activeSeconds,
        activeCalories: activeCalories,
        sessions: 0,
      );

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'steps': steps,
        'distance_km': distanceKm,
        'active_seconds': activeSeconds,
        'active_calories': activeCalories,
        'heart_rate_samples': heartRateSamples,
        'resting_heart_rate': restingHeartRate,
        'spo2_percent': spo2Percent,
      };
}

/// Safe no-device implementation used by the app until a wearable provider
/// is connected.
class NoopWearableDataSource implements WearableDataSource {
  const NoopWearableDataSource();

  @override
  Future<WearableDailySample?> readDailySample(DateTime date) async => null;
}
