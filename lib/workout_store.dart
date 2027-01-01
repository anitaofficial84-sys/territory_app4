import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strength_models.dart';

/// Stores workouts in a folder per signed-in account.
class WorkoutStore {
  WorkoutStore._();

  static Directory? _testDir;

  @visibleForTesting
  static String Function() ownerProvider = _defaultOwner;

  /// Captures the current local owner for operations that must share one account.
  static String currentOwnerId() => _owner(null);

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
      Directory('${(await getApplicationSupportDirectory()).path}/workouts');

  static String _owner(String? ownerId) {
    final owner = ownerId ?? ownerProvider();
    return owner.isEmpty ? 'local' : owner;
  }

  static Future<Directory> _dir({String? ownerId}) async {
    final root = await _root();
    final dir = _testDir != null && ownerId == null
        ? root
        : Directory('${root.path}/${Uri.encodeComponent(_owner(ownerId))}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _fileName(String id) => '${Uri.encodeComponent(id)}.json';

  static Future<List<Workout>> loadAll({String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    final out = <Workout>[];
    try {
      final dir = await _dir(ownerId: capturedOwner);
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

  static Future<void> save(Workout w, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    final dir = await _dir(ownerId: capturedOwner);
    final target = File('${dir.path}/${_fileName(w.id)}');
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(w.toJson()), flush: true);
    await tmp.rename(target.path);
  }

  static Future<void> delete(String id, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    try {
      final f = File('${(await _dir(ownerId: capturedOwner)).path}/${_fileName(id)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static String _pendingKeyFor(String owner) =>
      'workout_pending_deletes_v1_${Uri.encodeComponent(owner)}';

  static Future<Set<String>> pendingDeletes({String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_pendingKeyFor(capturedOwner)) ?? <String>[]).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> addPendingDelete(String id, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    final ids = (await pendingDeletes(ownerId: capturedOwner))..add(id);
    await _writePending(ids, ownerId: capturedOwner);
  }

  static Future<void> clearPendingDelete(String id, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    final ids = (await pendingDeletes(ownerId: capturedOwner))..remove(id);
    await _writePending(ids, ownerId: capturedOwner);
  }

  static Future<void> _writePending(Set<String> ids, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_pendingKeyFor(capturedOwner), ids.toList());
    } catch (_) {}
  }

  /// Clears one account's workouts and pending-delete markers. Without an
  /// owner, retains the legacy behavior of clearing every local account.
  static Future<void> clear({String? ownerId}) async {
    try {
      final root = await _root();
      final target = ownerId == null
          ? root
          : Directory('${root.path}/${Uri.encodeComponent(_owner(ownerId))}');
      if (await target.exists()) await target.delete(recursive: true);
    } catch (_) {}
    if (ownerId != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_pendingKeyFor(_owner(ownerId)));
      } catch (_) {}
    }
  }
}
