import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_activity.dart';

class DailyActivityStore {
  static const key = 'territory_daily_activity_v1';

  Future<List<DailyActivity>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((item) => DailyActivity.fromJson(
                Map<String, dynamic>.from(item as Map),
              ))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAll(Iterable<DailyActivity> items) async {
    final prefs = await SharedPreferences.getInstance();
    final sorted = items.toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    await prefs.setString(
      key,
      jsonEncode(sorted.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> upsert(DailyActivity item) async {
    final items = await load();
    final index = items.indexWhere((existing) =>
        existing.date.year == item.date.year &&
        existing.date.month == item.date.month &&
        existing.date.day == item.date.day);

    if (index == -1) {
      items.add(item);
    } else {
      items[index] = item;
    }

    await saveAll(items);
  }

  Future<DailyActivity?> forDate(DateTime date) async {
    final day = DateTime(date.year, date.month, date.day);
    final items = await load();

    for (final item in items) {
      if (item.date == day) return item;
    }
    return null;
  }

  Future<List<DailyActivity>> range(DateTime start, DateTime end) async {
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);

    final items = await load();
    return items
        .where((item) => !item.date.isBefore(first) && !item.date.isAfter(last))
        .toList();
  }
}
