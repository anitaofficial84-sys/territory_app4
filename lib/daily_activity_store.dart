import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_activity.dart';

class DailyActivityStore {
  static const key = 'territory_daily_activity_v1';

  DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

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
    final normalized = item.copyWith(date: _day(item.date));
    final index = items.indexWhere(
      (existing) => _day(existing.date) == normalized.date,
    );

    if (index == -1) {
      items.add(normalized);
    } else {
      items[index] = normalized;
    }

    await saveAll(items);
  }

  Future<DailyActivity?> forDate(DateTime date) async {
    final day = _day(date);
    final items = await load();

    for (final item in items) {
      if (_day(item.date) == day) {
        return item;
      }
    }
    return null;
  }

  Future<List<DailyActivity>> range(DateTime start, DateTime end) async {
    final first = _day(start);
    final last = _day(end);
    if (last.isBefore(first)) return [];

    final items = await load();
    return items
        .where((item) {
          final day = _day(item.date);
          return !day.isBefore(first) && !day.isAfter(last);
        })
        .toList();
  }
}
