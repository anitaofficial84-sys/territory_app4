import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'strength_models.dart';

/// Saves each workout as its own JSON file, in a folder per signed-in
/// account, so one account never sees another account's workouts on a shared
/// phone. Workouts stay on this phone for now (no cloud backup yet).
class WorkoutStore {
  WorkoutStore._();

  static Directory? _testDir;

  /// Who owns the workouts being read and written. Replaced in tests.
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
      Directory('${(await getApplicationSupportDirectory()).path}/workouts');

  static Future<Directory> _dir() async {
    final root = await _root();
    final dir = Directory('${root.path}/${Uri.encodeComponent(ownerProvider())}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _fileName(String id) => '${Uri.encodeComponent(id)}.json';

  /// All workouts for the current account, oldest first. A damaged file loses
  /// only that one workout.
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

  /// Adds the workout, or replaces the one with the same id.
  static Future<void> save(Workout w) async {
    final dir = await _dir();
    final target = File('${dir.path}/${_fileName(w.id)}');
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(w.toJson()), flush: true);
    await tmp.rename(target.path);
  }

  static Future<void> delete(String id) async {
    try {
      final f = File('${(await _dir()).path}/${_fileName(id)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Removes every account's workouts from this phone (account deletion).
  static Future<void> clear() async {
    try {
      final root = await _root();
      if (await root.exists()) await root.delete(recursive: true);
    } catch (_) {}
  }
}
