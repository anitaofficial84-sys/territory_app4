import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class RestingHrSample {
  final DateTime date;
  final double bpm;
  const RestingHrSample({required this.date, required this.bpm});
}

/// Optional capability of a health data source (Health Connect implements it).
abstract interface class RestingHeartRateSource {
  Future<bool> hasRestingHrPermission();
  Future<bool> requestRestingHrPermission();
  Future<List<RestingHrSample>> fetchRestingHr(DateTime start, DateTime end);
}

/// Local store of daily resting heart rate (last 60 days only).
class RestingHrStore {
  RestingHrStore._();

  static const String _key = 'territory_resting_hr_v1';

  static bool isPlausible(double bpm) => bpm.isFinite && bpm > 25 && bpm < 220;

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Map<String, double> _decode(String? raw) {
    if (raw == null) return <String, double>{};
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) {
        return {
          for (final e in j.entries)
            if (e.value is num) e.key: (e.value as num).toDouble(),
        };
      }
    } catch (_) {
      // corrupt value: start fresh
    }
    return <String, double>{};
  }

  static Future<void> merge(List<RestingHrSample> samples) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _decode(prefs.getString(_key));
    for (final s in samples) {
      if (!isPlausible(s.bpm)) continue;
      map[_dayKey(s.date)] = s.bpm;
    }
    while (map.length > 60) {
      final oldest = (map.keys.toList()..sort()).first;
      map.remove(oldest);
    }
    await prefs.setString(_key, jsonEncode(map));
  }

  static Future<List<DailyRecovery>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <DailyRecovery>[];
    for (final e in _decode(prefs.getString(_key)).entries) {
      final d = DateTime.tryParse(e.key);
      if (d == null || !isPlausible(e.value)) continue;
      out.add(DailyRecovery(date: dayOnly(d), restingHr: e.value));
    }
    return out;
  }
}

class RestingHrSync {
  RestingHrSync._();

  /// Best effort: never throws, so it can never break the main health sync.
  /// Asks for the extra permission only when [askPermission] is true.
  static Future<void> run(Object source,
      {bool askPermission = false, DateTime? now}) async {
    if (source is! RestingHeartRateSource) return;
    try {
      var ok = await source.hasRestingHrPermission();
      if (!ok && askPermission) ok = await source.requestRestingHrPermission();
      if (!ok) return;
      final n = now ?? DateTime.now();
      final end = DateTime(n.year, n.month, n.day);
      final start = end.subtract(const Duration(days: 27));
      await RestingHrStore.merge(await source.fetchRestingHr(start, end));
    } catch (_) {
      // ignore
    }
  }
}
