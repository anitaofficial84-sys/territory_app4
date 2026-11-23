import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_activity.dart';
import 'security/data_integrity.dart';

class DailyActivityStore {
  static const key = 'territory_daily_activity_v1';
  static const _maxStoredDays = 3660;

  DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  Future<List<DailyActivity>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];

      final valid = <DailyActivity>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final activity = DailyActivity.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (DataIntegrity.isValidDailyActivity(activity)) {
            valid.add(activity.copyWith(date: _day(activity.date)));
          }
        } catch (_) {
          // Corrupt or untrusted persisted records are ignored.
        }
      }

      valid.sort((a, b) => a.date.compareTo(b.date));
      return valid.length <= _maxStoredDays
          ? valid
          : valid.sublist(valid.length - _maxStoredDays);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAll(Iterable<DailyActivity> items) async {
    final prefs = await SharedPreferences.getInstance();
    final deduped = <DateTime, DailyActivity>{};

    for (final item in items) {
      if (!DataIntegrity.isValidDailyActivity(item)) continue;
      final normalized = item.copyWith(date: _day(item.date));
      deduped[normalized.date] = normalized;
    }

    final sorted = deduped.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final bounded = sorted.length <= _maxStoredDays
        ? sorted
        : sorted.sublist(sorted.length - _maxStoredDays);

    await prefs.setString(
      key,
      jsonEncode(bounded.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> upsert(DailyActivity item) async {
    if (!DataIntegrity.isValidDailyActivity(item)) {
      throw ArgumentError('Invalid daily activity payload');
    }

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
      if (_day(item.date) == day) return item;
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
