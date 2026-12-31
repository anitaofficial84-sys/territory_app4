import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strength_models.dart';

/// Saves each workout as its own JSON file, in a folder per signed-in
/// account, so one account never sees another account's workouts on a shared
/// phone. Workouts stay on this phone for now (no cloud backup yet).
class WorkoutStore {
  WorkoutStore._();

  static Directory? _testDir;

  @visibleForTesting
  static String Function() ownerProvider = _defaultOwner;

  static String _defaultOwner() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  @visibleForTesting
  static void useDirectoryForTest(Directory? dir) => _testDir = dir;

  @visibleForTesting
  static void resetForTest() {
    _testDir = null;
    ownerProvider = _defaultOwner;
  }

  static Future<Directory> _root() async =>
      _testDir ??
      Directory('\${(await getApplicationSupportDirectory()).path}/workouts');

  static Future<Directory> _dir({String? ownerId}) async {
    final root = await _root();
    final owner = ownerId ?? ownerProvider();
    final dir = _testDir != null && ownerId == null
        ? root
        : Directory('\${root.path}/\${Uri.encodeComponent(owner.isEmpty ? 'local' : owner)}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _fileName(String id) => '\${Uri.encodeComponent(id)}.json';

  static Future<List<Workout>> loadAll() async {
    final out = <Workout>[];
    try {
      final dir = await _dir();
      await for (final e in dir.list()) {
        if (e is! File || !e.path.endsWith('.json')) continue;
        try {
          final j = jsonDecode(await e.readAsString()) as Map;
          out.add(Workout.fromJson(Map<String, dynamic>.from(j)));
        } catch (_) {}
      }
    } catch (_) {}
    out.sort((a, b) => a.started.compareTo(b.started));
    return out;
  }

  static Future<void> save(Workout w) async {
    final dir = await _dir();
    final target = File('\${dir.path}/\${_fileName(w.id)}');
    final tmp = File('\${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(w.toJson()), flush: true);
    await tmp.rename(target.path);
  }

  static Future<void> delete(String id) async {
    try {
      final f = File('\${(await _dir()).path}/\${_fileName(id)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static String _pendingKeyFor(String owner) =>
      'workout_pending_deletes_v1_\${Uri.encodeComponent(owner)}';

  static String get _pendingKey => _pendingKeyFor(ownerProvider());

  static Future<Set<String>> pendingDeletes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_pendingKey) ?? <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> addPendingDelete(String id) async {
    final ids = (await pendingDeletes())..add(id);
    await _writePending(ids);
  }

  static Future<void> clearPendingDelete(String id) async {
    final ids = (await pendingDeletes())..remove(id);
    await _writePending(ids);
  }

  static Future<void> _writePending(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_pendingKey, ids.toList());
    } catch (_) {}
  }

  /// Removes one account's workouts and pending-delete markers. Omitting the
  /// owner preserves the previous behavior of clearing every local account.
  static Future<void> clear({String? ownerId}) async {
    try {
      final root = await _root();
      final target = ownerId == null
          ? root
          : Directory('\${root.path}/\${Uri.encodeComponent(ownerId)}');
      if (await target.exists()) await target.delete(recursive: true);
    } catch (_) {}
    if (ownerId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_pendingKeyFor(ownerId));
      } catch (_) {}
    }
  }
}
