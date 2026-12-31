import 'activity_model.dart';

class DailyActivity {
  final DateTime date;
  final int steps;
  final double distanceKm;
  final int activeSeconds;
  final double activeCalories;
  final int sessions;

  const DailyActivity({
    required this.date,
    required this.steps,
    required this.distanceKm,
    required this.activeSeconds,
    required this.activeCalories,
    required this.sessions,
  });

  int get activeMinutes => activeSeconds ~/ 60;

  bool get hasActivity =>
      steps > 0 || distanceKm > 0 || activeSeconds > 0 || sessions > 0;

  DailyActivity copyWith({
    DateTime? date,
    int? steps,
    double? distanceKm,
    int? activeSeconds,
    double? activeCalories,
    int? sessions,
  }) {
    return DailyActivity(
      date: date ?? this.date,
      steps: steps ?? this.steps,
      distanceKm: distanceKm ?? this.distanceKm,
      activeSeconds: activeSeconds ?? this.activeSeconds,
      activeCalories: activeCalories ?? this.activeCalories,
      sessions: sessions ?? this.sessions,
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'steps': steps,
        'distance_km': distanceKm,
        'active_seconds': activeSeconds,
        'active_calories': activeCalories,
        'sessions': sessions,
      };

  factory DailyActivity.fromJson(Map<String, dynamic> json) {
    return DailyActivity(
      date: DateTime.parse(json['date'] as String),
      steps: (json['steps'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0,
      activeSeconds: (json['active_seconds'] as num?)?.toInt() ?? 0,
      activeCalories: (json['active_calories'] as num?)?.toDouble() ?? 0,
      sessions: (json['sessions'] as num?)?.toInt() ?? 0,
    );
  }

  static DailyActivity fromActivities(
    DateTime date,
    Iterable<Activity> activities, {
    int steps = 0,
    double activeCalories = 0,
  }) {
    final day = DateTime(date.year, date.month, date.day);
    final matching = activities.where((a) {
      final d = DateTime(a.started.year, a.started.month, a.started.day);
      return a.isMeaningful && d == day;
    }).toList();

    return DailyActivity(
      date: day,
      steps: steps,
      distanceKm: matching.fold(0, (sum, a) => sum + a.distanceKm),
      activeSeconds:
          matching.fold(0, (sum, a) => sum + a.movingSeconds),
      activeCalories: activeCalories,
      sessions: matching.length,
    );
  }
}
