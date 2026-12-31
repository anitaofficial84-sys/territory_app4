import '../activity_model.dart';
import '../daily_activity.dart';

class DataIntegrity {
  const DataIntegrity._();

  static const maxDailySteps = 200000;
  static const maxDailyDistanceKm = 500.0;
  static const maxDailyActiveSeconds = 86400;
  static const maxDailyCalories = 20000.0;
  static const maxDailySessions = 100;
  static const maxFutureSkew = Duration(hours: 24);

  static bool isValidDailyActivity(DailyActivity value, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (value.date.isAfter(reference.add(maxFutureSkew))) return false;
    if (value.steps < 0 || value.steps > maxDailySteps) return false;
    if (!value.distanceKm.isFinite ||
        value.distanceKm < 0 ||
        value.distanceKm > maxDailyDistanceKm) return false;
    if (value.activeSeconds < 0 ||
        value.activeSeconds > maxDailyActiveSeconds) return false;
    if (!value.activeCalories.isFinite ||
        value.activeCalories < 0 ||
        value.activeCalories > maxDailyCalories) return false;
    if (value.sessions < 0 || value.sessions > maxDailySessions) return false;
    return true;
  }

  static bool isValidActivity(Activity activity, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (activity.started.isAfter(reference.add(const Duration(minutes: 5)))) {
      return false;
    }
    if (activity.ended.isBefore(activity.started)) return false;
    if (activity.ended.isAfter(reference.add(const Duration(minutes: 5)))) {
      return false;
    }
    if (!activity.distanceKm.isFinite ||
        activity.distanceKm < 0 ||
        activity.distanceKm > maxDailyDistanceKm) return false;
    if (activity.elapsedSeconds < 0 ||
        activity.elapsedSeconds > maxDailyActiveSeconds) return false;
    if (activity.movingSeconds < 0 ||
        activity.movingSeconds > activity.elapsedSeconds) return false;
    if (!activity.elevationGainM.isFinite ||
        activity.elevationGainM < 0 ||
        activity.elevationGainM > 10000) return false;
    if (!activity.maxSpeedKmh.isFinite ||
        activity.maxSpeedKmh < 0 ||
        activity.maxSpeedKmh > 200) return false;
    if (activity.points.length > 10000) return false;

    DateTime? previous;
    for (final point in activity.points) {
      if (!isValidActivityPoint(point, now: reference)) return false;
      if (point.time.isBefore(activity.started.subtract(const Duration(minutes: 5))) ||
          point.time.isAfter(activity.ended.add(const Duration(minutes: 5)))) {
        return false;
      }
      if (previous != null && point.time.isBefore(previous)) return false;
      previous = point.time;
    }
    return true;
  }

  static bool isValidActivityPoint(ActivityPoint point, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (!point.lat.isFinite || point.lat < -90 || point.lat > 90) return false;
    if (!point.lng.isFinite || point.lng < -180 || point.lng > 180) return false;
    if (point.time.isBefore(DateTime(2000)) ||
        point.time.isAfter(reference.add(const Duration(minutes: 5)))) {
      return false;
    }
    return true;
  }
}
