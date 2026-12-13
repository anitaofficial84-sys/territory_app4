import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'exercise.dart';

/// Stores custom exercises in a per-user JSON file on this device.
///
/// File layout: <application-support>/<encoded-user-id>/custom_exercises.json
class CustomExerciseStore {
  CustomExerciseStore({required this.userId});

  final String userId;

  static Directory? _testDirectory;
  static int _lastGeneratedTimestamp = 0;
  static int? _testBackupTimestamp;

  @visibleForTesting
  static void useDirectoryForTest(Directory? directory) {
    _testDirectory = directory;
  }

  @visibleForTesting
  static void useBackupTimestampForTest(int? timestamp) {
    _testBackupTimestamp = timestamp;
  }

  @visibleForTesting
  static void resetForTest() {
    _testDirectory = null;
    _lastGeneratedTimestamp = 0;
    _testBackupTimestamp = null;
  }

  Future<Directory> _directory() async {
    final root = _testDirectory ?? await getApplicationSupportDirectory();
    final directory =
        Directory('${root.path}/${Uri.encodeComponent(userId)}');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<File> _file() async {
    final directory = await _directory();
    return File('${directory.path}/custom_exercises.json');
  }

  /// Reads this user's exercises. Corrupt data is backed up before recovery.
  Future<List<Exercise>> load() async {
    final file = await _file();
    if (!await file.exists()) return <Exercise>[];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Custom exercise data must be a JSON object.');
      }
      final rawExercises = decoded['exercises'];
      if (rawExercises is! List) {
        throw const FormatException('Custom exercise data must contain an exercises list.');
      }
      return rawExercises.map((raw) {
        if (raw is! Map) {
          throw const FormatException('Each custom exercise must be a JSON object.');
        }
        final json = Map<String, dynamic>.from(raw);
        // Never trust the persisted flag: everything in this store is custom.
        json['isCustom'] = true;
        return Exercise.fromJson(json);
      }).toList(growable: false);
    } catch (_) {
      // Preserve damaged data before callers can save a replacement.
      await _backupCorrupt(file);
      return <Exercise>[];
    }
  }

  /// Moves a damaged file aside using a timestamp and collision-safe suffix.
  Future<File> _backupCorrupt(File file) async {
    final timestamp =
        _testBackupTimestamp ?? DateTime.now().millisecondsSinceEpoch;
    var counter = 0;
    File backup;
    do {
      final suffix = counter == 0 ? '' : '.$counter';
      backup = File('${file.path}.corrupt.$timestamp$suffix.bak');
      counter++;
      if (counter > 100) {
        throw StateError('Cannot allocate unique backup name for ${file.path}');
      }
    } while (await backup.exists());
    await file.rename(backup.path);
    return backup;
  }

  /// Replaces this user's custom exercise collection.
  Future<void> save(List<Exercise> exercises) async {
    final file = await _file();
    final payload = <String, dynamic>{
      'version': 1,
      'exercises': exercises
          .map((exercise) => <String, dynamic>{
                ...exercise.toJson(),
                'isCustom': true,
              })
          .toList(),
    };
    await file.writeAsString(jsonEncode(payload), flush: true);
  }

  /// Adds an exercise only when its stable ID is not already present.
  Future<void> add(Exercise exercise) async {
    final existing = await load();
    if (existing.any((item) => item.id == exercise.id)) {
      throw ArgumentError('Exercise ID already exists: ${exercise.id}');
    }
    await save(<Exercise>[...existing, exercise]);
  }

  /// Removes the matching ID; removing an unknown ID is a no-op.
  Future<void> remove(String exerciseId) async {
    final existing = await load();
    await save(existing.where((item) => item.id != exerciseId).toList());
  }

  /// Generates a readable, process-unique ID for a custom exercise.
  Future<String> generateId(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final timestamp =
        now > _lastGeneratedTimestamp ? now : _lastGeneratedTimestamp + 1;
    _lastGeneratedTimestamp = timestamp;

    var slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    if (slug.length > 20) slug = slug.substring(0, 20);
    if (slug.isEmpty) slug = 'exercise';
    return 'custom_${timestamp}_$slug';
  }
}
