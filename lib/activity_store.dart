import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity_model.dart';

/// Finished activities are stored in a folder per signed-in account. On
/// upgrade, the old unscoped folder is moved to the last synced owner.
class ActivityStore {
  ActivityStore._();

  static const _legacyKey = 'territory_activities_v2';
  static const _backupName = '_legacy_backup.txt';
  static const _scopeMigrationKey = 'territory_activity_scope_migrated_v1';
  static const _lastOwnerKey = 'territory_sync_uid';

  static Directory? _testDir;
  static Future<void>? _migration;
  static Future<void>? _scopeMigration;

  @visibleForTesting
  static String Function() ownerProvider = _defaultOwner;

  static String _defaultOwner() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  static String _owner(String? ownerId) {
    final value = ownerId ?? ownerProvider();
    return value.isEmpty ? 'local' : value;
  }

  @visibleForTesting
  static void useDirectoryForTest(Directory? dir) {
    _testDir = dir;
    _migration = null;
    _scopeMigration = null;
  }

  @visibleForTesting
  static void resetForTest() {
    _testDir = null;
    _migration = null;
    _scopeMigration = null;
    ownerProvider = _defaultOwner;
  }

  static Future<Directory> _root() async {
    final dir = _testDir ??
        Directory('${(await getApplicationSupportDirectory()).path}/activities');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> _ensureScopedRoot(
    Directory root, {
    required String fallbackOwner,
  }) async {
    if (_testDir != null) return;
    final pending = _scopeMigration ??= _moveUnscopedFiles(
      root,
      fallbackOwner: fallbackOwner,
    );
    try {
      await pending;
    } catch (_) {
      _scopeMigration = null;
      rethrow;
    }
  }

  static Future<void> _moveUnscopedFiles(
    Directory root, {
    required String fallbackOwner,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_scopeMigrationKey) == true) return;
    final previousOwner = prefs.getString(_lastOwnerKey);
    final owner = previousOwner == null || previousOwner.isEmpty
        ? fallbackOwner
        : previousOwner;
    final target = Directory('${root.path}/${Uri.encodeComponent(owner)}');
    await target.create(recursive: true);
    final conflicts = Directory('${root.path}/_unscoped_migration_backup');

    await for (final entry in root.list()) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      final destination = File('${target.path}/$name');
      if (!await destination.exists()) {
        await entry.rename(destination.path);
      } else {
        await conflicts.create(recursive: true);
        var backup = File('${conflicts.path}/$name');
        var suffix = 1;
        while (await backup.exists()) {
          backup = File('${conflicts.path}/$name.$suffix');
          suffix++;
        }
        await entry.rename(backup.path);
      }
    }
    final saved = await prefs.setBool(_scopeMigrationKey, true);
    if (!saved) throw StateError('Could not save activity storage migration state.');
  }

  static Future<Directory> _dir({String? ownerId}) async {
    if (_testDir != null) {
      if (ownerId == null || ownerId == ownerProvider()) return _testDir!;
      final scoped = Directory(
        '${_testDir!.path}/${Uri.encodeComponent(_owner(ownerId))}',
      );
      if (!await scoped.exists()) await scoped.create(recursive: true);
      return scoped;
    }
    final root = await _root();
    final owner = _owner(ownerId);
    await _ensureScopedRoot(root, fallbackOwner: owner);
    final dir = Directory('${root.path}/${Uri.encodeComponent(owner)}');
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
      } catch (_) {}
    }
    return out;
  }

  static Future<void> _ensureMigrated({String? ownerId}) {
    final capturedOwner = _owner(ownerId);
    return _migration ??= _migrate(ownerId: capturedOwner);
  }

  static Future<void> _migrate({String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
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
      final migrationOwner = prefs.getString(_lastOwnerKey) ?? capturedOwner;
      final dir = await _dir(ownerId: _testDir == null ? migrationOwner : null);
      await File('${dir.path}/$_backupName').writeAsString(raw, flush: true);
      for (final a in legacy) {
        await _write(dir, a);
      }
      final onDisk = (await _readDisk(dir)).map((a) => a.id).toSet();
      if (legacy.every((a) => onDisk.contains(a.id))) {
        await prefs.remove(_legacyKey);
      } else {
        _migration = null;
      }
    } catch (_) {
      _migration = null;
    }
  }

  static Future<List<Activity>> loadAll({String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    await _ensureMigrated(ownerId: capturedOwner);
    final byId = <String, Activity>{};
    try {
      for (final a in await _readDisk(await _dir(ownerId: capturedOwner))) {
        byId[a.id] = a;
      }
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_legacyKey);
      final legacyOwner = prefs.getString(_lastOwnerKey);
      if (raw != null && (legacyOwner == null || legacyOwner == capturedOwner)) {
        for (final a in decodeActivities(raw)) {
          byId.putIfAbsent(a.id, () => a);
        }
      }
    } catch (_) {}
    return byId.values.toList()..sort((x, y) => x.started.compareTo(y.started));
  }

  static Future<bool> contains(String id, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    await _ensureMigrated(ownerId: capturedOwner);
    try {
      final dir = await _dir(ownerId: capturedOwner);
      if (await File('${dir.path}/${_fileName(id)}').exists()) return true;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_legacyKey) == null) return false;
    return (await loadAll(ownerId: capturedOwner)).any((a) => a.id == id);
  }

  static Future<void> add(Activity a, {String? ownerId}) async {
    final capturedOwner = _owner(ownerId);
    await _ensureMigrated(ownerId: capturedOwner);
    final dir = await _dir(ownerId: capturedOwner);
    if (await File('${dir.path}/${_fileName(a.id)}').exists()) return;
    await _write(dir, a);
  }

  static Future<void> saveAll(
    Iterable<Activity> items, {
    String? ownerId,
  }) async {
    final capturedOwner = _owner(ownerId);
    await _ensureMigrated(ownerId: capturedOwner);
    final dir = await _dir(ownerId: capturedOwner);
    for (final a in items) {
      await _write(dir, a);
    }
  }

  /// Replaces this owner's history without touching another owner's files.
  static Future<void> replaceAll(
    List<Activity> items, {
    String? ownerId,
  }) async {
    final capturedOwner = _owner(ownerId);
    await _ensureMigrated(ownerId: capturedOwner);
    final dir = await _dir(ownerId: capturedOwner);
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
    if (ownerId == null && _testDir != null) {
      try {
        await (await SharedPreferences.getInstance()).remove(_legacyKey);
      } catch (_) {}
    }
  }

  /// Clears one owner's history when [ownerId] is supplied; otherwise clears
  /// all local activity folders for the legacy account-deletion path.
  static Future<void> clear({String? ownerId}) async {
    final capturedOwner = ownerId == null ? null : _owner(ownerId);
    try {
      if (capturedOwner != null) {
        final dir = await _dir(ownerId: capturedOwner);
        if (await dir.exists()) await dir.delete(recursive: true);
      } else {
        final root = await _root();
        if (await root.exists()) await root.delete(recursive: true);
      }
    } catch (_) {}
    if (ownerId == null) {
      try {
        await (await SharedPreferences.getInstance()).remove(_legacyKey);
      } catch (_) {}
      _migration = null;
      _scopeMigration = null;
    }
  }
}
