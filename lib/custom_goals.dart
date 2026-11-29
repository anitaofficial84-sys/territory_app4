import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_activity.dart';

enum GoalMetric { distanceKm, activeMinutes, activeDays, steps }

/// A user-defined target over the last [windowDays] days (Pro).
class CustomGoal {
  final GoalMetric metric;
  final double target;
  final int days;

  const CustomGoal._(this.metric, this.target, this.days);

  static const int windowDays = 7;

  static double maxTarget(GoalMetric m) => switch (m) {
        GoalMetric.distanceKm => 500,
        GoalMetric.activeMinutes => 5000,
        GoalMetric.activeDays => 7,
        GoalMetric.steps => 500000,
      };

  static String label(GoalMetric m) => switch (m) {
        GoalMetric.distanceKm => 'Distance',
        GoalMetric.activeMinutes => 'Active minutes',
        GoalMetric.activeDays => 'Active days',
        GoalMetric.steps => 'Steps',
      };

  static String unitOf(GoalMetric m) => switch (m) {
        GoalMetric.distanceKm => 'km',
        GoalMetric.activeMinutes => 'min',
        GoalMetric.activeDays => 'days',
        GoalMetric.steps => 'steps',
      };

  /// Returns null when the target is not a sensible positive number.
  static CustomGoal? create(GoalMetric metric, double target) {
    if (!target.isFinite || target <= 0 || target > maxTarget(metric)) {
      return null;
    }
    return CustomGoal._(metric, target, windowDays);
  }

  String get unit => unitOf(metric);

  double progress(List<DailyActivity> history, DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    var total = 0.0;
    for (final d in history) {
      final age =
          today.difference(DateTime.utc(d.date.year, d.date.month, d.date.day)).inDays;
      if (age < 0 || age >= days) continue;
      switch (metric) {
        case GoalMetric.distanceKm:
          total += d.distanceKm;
        case GoalMetric.activeMinutes:
          total += d.activeMinutes;
        case GoalMetric.activeDays:
          if (d.hasActivity) total += 1;
        case GoalMetric.steps:
          total += d.steps;
      }
    }
    return total;
  }

  double completion(List<DailyActivity> history, DateTime now) {
    final v = progress(history, now) / target;
    return v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
  }

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'metric': metric.name, 'target': target};

  static CustomGoal? fromJson(Map<String, dynamic> j) {
    final name = j['metric'];
    final t = (j['target'] as num?)?.toDouble();
    if (name is! String || t == null) return null;
    for (final m in GoalMetric.values) {
      if (m.name == name) return create(m, t);
    }
    return null;
  }
}

class CustomGoalStore {
  CustomGoalStore._();

  static const String _key = 'territory_custom_goal_v1';

  static Future<CustomGoal?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return CustomGoal.fromJson(decoded);
    } catch (_) {}
    return null;
  }

  static Future<void> save(CustomGoal goal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(goal.toJson()));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
