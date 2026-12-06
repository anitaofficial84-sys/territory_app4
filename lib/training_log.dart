import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One finished training session.
class TrainingLogEntry {
  const TrainingLogEntry({
    required this.id,
    required this.sessionId,
    required this.sessionName,
    required this.doneAt,
    required this.seconds,
    required this.exercises,
  });

  final String id;
  final String sessionId;
  final String sessionName;
  final DateTime doneAt;
  final int seconds;
  final int exercises;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sid': sessionId,
        'name': sessionName,
        'at': doneAt.millisecondsSinceEpoch,
        'sec': seconds,
        'ex': exercises,
      };

  static TrainingLogEntry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    try {
      return TrainingLogEntry(
        id: raw['id'] as String,
        sessionId: raw['sid'] as String,
        sessionName: raw['name'] as String,
        doneAt: DateTime.fromMillisecondsSinceEpoch(raw['at'] as int),
        seconds: raw['sec'] as int,
        exercises: raw['ex'] as int,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Local history of finished training sessions, kept per signed-in account.
///
/// When a different account signs in, the previous account's history is
/// removed from the phone. Deleting the account clears all of it, because the
/// account deletion flow clears shared_preferences.
class TrainingLog {
  TrainingLog._();

  static const _prefix = 'training_log_v1_';
  static const _local = 'local';
  static const _maxEntries = 500;

  @visibleForTesting
  static String? Function() ownerProvider = _firebaseOwner;

  static String? _firebaseOwner() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static String _owner() => ownerProvider() ?? _local;

  static String get _key => '$_prefix${_owner()}';

  /// Removes other signed-in accounts' history. The signed-out bucket is kept,
  /// so a moment where the account is not known yet never loses anything.
  static Future<void> _pruneOthers(SharedPreferences prefs) async {
    if (_owner() == _local) return;
    for (final k in prefs.getKeys().toList()) {
      if (k.startsWith(_prefix) && k != _key && k != '$_prefix$_local') {
        await prefs.remove(k);
      }
    }
  }

  /// All saved sessions, oldest first.
  static Future<List<TrainingLogEntry>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _pruneOthers(prefs);
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      final out = <TrainingLogEntry>[];
      for (final e in jsonDecode(raw) as List) {
        final p = TrainingLogEntry.tryParse(e);
        if (p != null) out.add(p);
      }
      out.sort((a, b) => a.doneAt.compareTo(b.doneAt));
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(TrainingLogEntry entry) async {
    try {
      final all = await load();
      if (all.any((e) => e.id == entry.id)) return;
      all.add(entry);
      final kept =
          all.length > _maxEntries ? all.sublist(all.length - _maxEntries) : all;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(kept.map((e) => e.toJson()).toList()));
    } catch (_) {
      // Saving history must never break finishing a session.
    }
  }

  static int _day(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Days in a row with at least one session. A streak stays alive until the
  /// end of the day after your last session.
  static int currentStreak(List<TrainingLogEntry> entries, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final days = entries.map((e) => _day(e.doneAt)).toSet();
    var d = days.contains(today) ? today : today - 1;
    var n = 0;
    while (days.contains(d)) {
      n++;
      d--;
    }
    return n;
  }

  static int bestStreak(List<TrainingLogEntry> entries) {
    final days = entries.map((e) => _day(e.doneAt)).toSet().toList()..sort();
    var best = 0;
    var run = 0;
    int? prev;
    for (final d in days) {
      run = (prev != null && d == prev + 1) ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  /// Sessions finished since Monday of this week.
  static int thisWeekCount(List<TrainingLogEntry> entries, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final today = _day(n);
    final start = today - (n.weekday - 1);
    return entries.where((e) {
      final d = _day(e.doneAt);
      return d >= start && d <= today;
    }).length;
  }
}
