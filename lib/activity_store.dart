import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_model.dart';

/// Keeps finished activities as one small JSON file each, instead of one big
/// string in shared_preferences. Saving an activity now writes only that
/// activity, and a damaged file loses only that activity.
///
/// The first time it runs it moves the old shared_preferences history over,
/// keeps a raw backup copy of it, and only then removes the old key.
class ActivityStore {
  ActivityStore._();

  static const _legacyKey = 'territory_activities_v2';
  static const _backupName = '_legacy_backup.txt';

  static Directory? _testDir;
  static Future<void>? _migration;

  @visibleForTesting
  static void useDirectoryForTest(Directory? dir) {
    _testDir = dir;
    _migration = null;
  }

  static Future<Directory> _dir() async {
    final dir = _testDir ??
        Directory('${(await getApplicationSupportDirectory()).path}/activities');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _fileName(String id) => '${Uri.encodeComponent(id)}.json';

  static Future<void> _write(Directory dir, Activity a) async {
    final target = File('${dir.path}/${_fileName(a.id)}');
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(a.toJson()), flush: true);
    await tmp.rename(target.path);
  }

  static Future<List<Activity>> _readDisk(Directory dir) async {
    final out = <Activity>[];
    await for (final e in dir.list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      try {
        final j = jsonDecode(await e.readAsString()) as Map;
        out.add(Activity.fromJson(Map<String, dynamic>.from(j)));
      } catch (_) {
        // A damaged file loses only that one activity.
      }
    }
    return out;
  }

  static Future<void> _ensureMigrated() => _migration ??= _migrate();

  static Future<void> _migrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_legacyKey);
      if (raw == null) return;
      List<Activity> legacy;
      try {
        legacy = decodeActivities(raw);
      } catch (_) {
        legacy = <Activity>[];
      }
      final dir = await _dir();
      await File('${dir.path}/$_backupName').writeAsString(raw, flush: true);
      for (final a in legacy) {
        await _write(dir, a);
      }
      final onDisk = (await _readDisk(dir)).map((a) => a.id).toSet();
      if (legacy.every((a) => onDisk.contains(a.id))) {
        await prefs.remove(_legacyKey);
      } else {
        _migration = null; // try again next time; the old key is still there
      }
    } catch (_) {
      _migration = null;
    }
  }

  /// All saved activities, oldest first.
  static Future<List<Activity>> loadAll() async {
    await _ensureMigrated();
    final byId = <String, Activity>{};
    try {
      for (final a in await _readDisk(await _dir())) {
        byId[a.id] = a;
      }
    } catch (_) {}
    try {
      // Only present if moving the old history did not finish.
      final raw = (await SharedPreferences.getInstance()).getString(_legacyKey);
      if (raw != null) {
        for (final a in decodeActivities(raw)) {
          byId.putIfAbsent(a.id, () => a);
        }
      }
    } catch (_) {}
    return byId.values.toList()..sort((x, y) => x.started.compareTo(y.started));
  }

  static Future<bool> contains(String id) async {
    await _ensureMigrated();
    try {
      final dir = await _dir();
      if (await File('${dir.path}/${_fileName(id)}').exists()) return true;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_legacyKey) == null) return false;
    return (await loadAll()).any((a) => a.id == id);
  }

  /// Saves one activity. An activity that is already saved is left alone.
  static Future<void> add(Activity a) async {
    await _ensureMigrated();
    final dir = await _dir();
    if (await File('${dir.path}/${_fileName(a.id)}').exists()) return;
    await _write(dir, a);
  }

  /// Adds or updates these activities and keeps every other saved activity.
  static Future<void> saveAll(Iterable<Activity> items) async {
    await _ensureMigrated();
    final dir = await _dir();
    for (final a in items) {
      await _write(dir, a);
    }
  }

  /// Makes the saved history exactly [items]. Used when a different account
  /// signs in, so the previous account's activities do not stay on the phone.
  static Future<void> replaceAll(List<Activity> items) async {
    await _ensureMigrated();
    final dir = await _dir();
    final keep = items.map((a) => _fileName(a.id)).toSet();
    for (final a in items) {
      await _write(dir, a);
    }
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name == _backupName || (name.endsWith('.json') && !keep.contains(name))) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
    try {
      await (await SharedPreferences.getInstance()).remove(_legacyKey);
    } catch (_) {}
  }

  static const _pendingDeletesKey = 'territory_activity_pending_deletes_v1';

  /// Deletes one activity from local storage if present.
  static Future<void> delete(String id) async {
    await _ensureMigrated();
    try {
      final dir = await _dir();
      final f = File('${dir.path}/${_fileName(id)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<Set<String>> pendingDeletes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_pendingDeletesKey) ?? const <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> addPendingDelete(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = (prefs.getStringList(_pendingDeletesKey) ?? const <String>[]).toSet()..add(id);
      await prefs.setStringList(_pendingDeletesKey, next.toList());
    } catch (_) {}
  }

  static Future<void> clearPendingDelete(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = (prefs.getStringList(_pendingDeletesKey) ?? const <String>[]).toSet()..remove(id);
      if (next.isEmpty) {
        await prefs.remove(_pendingDeletesKey);
      } else {
        await prefs.setStringList(_pendingDeletesKey, next.toList());
      }
    } catch (_) {}
  }

  /// Removes all saved activities, including the migration backup.
  static Future<void> clear() async {
    try {
      final dir = await _dir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_legacyKey);
      await prefs.remove(_pendingDeletesKey);
    } catch (_) {}
    _migration = null;
  }
}
