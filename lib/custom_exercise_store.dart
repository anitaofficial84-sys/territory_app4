import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'exercise.dart';
import 'exercise_lookup.dart';
import 'strength_models.dart';

/// Stores custom exercises in a per-user JSON file on this device.
///
/// File layout: <application-support>/<encoded-user-id>/custom_exercises.json
class CustomExerciseStore {
  CustomExerciseStore({
    required this.userId,
    Future<Directory> Function()? storageDirectoryProvider,
  }) : _storageDirectoryProvider = storageDirectoryProvider;

  final String userId;
  final Future<Directory> Function()? _storageDirectoryProvider;

  static Directory? _testDirectory;
  static int _lastGeneratedTimestamp = 0;
  static int _nextTempFileId = 0;
  static int? _testBackupTimestamp;
  static final Map<String, Future<void>> _userQueues = {};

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
    _nextTempFileId = 0;
    _testBackupTimestamp = null;
    _userQueues.clear();
  }

  Future<T> _withUserQueue<T>(Future<T> Function() operation) async {
    final previous = _userQueues[userId] ?? Future<void>.value();
    final gate = Completer<void>();
    final queued = gate.future;
    _userQueues[userId] = queued;
    await previous;
    try {
      return await operation();
    } finally {
      gate.complete();
      if (identical(_userQueues[userId], queued)) {
        _userQueues.remove(userId);
      }
    }
  }

  Future<Directory> _directory() async {
    final provider = _storageDirectoryProvider;
    final root = provider != null
        ? await provider()
        : (_testDirectory ?? await getApplicationSupportDirectory());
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

  Future<File> _createExclusiveTempFile(File target) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      _nextTempFileId++;
      final candidate = File(
        '${target.path}.tmp.${DateTime.now().microsecondsSinceEpoch}.$_nextTempFileId',
      );
      try {
        await candidate.create(exclusive: true);
        return candidate;
      } on FileSystemException {
        if (await candidate.exists()) continue;
        rethrow;
      }
    }
    throw StateError('Could not allocate a unique temporary file for ${target.path}');
  }

  /// Replaces this user's custom exercise collection atomically.
  Future<void> save(List<Exercise> exercises) =>
      _withUserQueue(() => _saveUnlocked(exercises));

  Future<void> _saveUnlocked(List<Exercise> exercises) async {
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
    final temp = await _createExclusiveTempFile(file);
    try {
      await temp.writeAsString(jsonEncode(payload), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // Preserve the original write/rename exception.
      }
      rethrow;
    }
  }

  /// Adds an exercise only when its stable ID is not already present.
  Future<void> add(Exercise exercise) => _withUserQueue(() async {
        final existing = await load();
        if (existing.any((item) => item.id == exercise.id)) {
          throw ArgumentError('Exercise ID already exists: ${exercise.id}');
        }
        await _saveUnlocked(<Exercise>[...existing, exercise]);
      });

  /// Replaces an existing custom exercise while retaining its stable ID.
  Future<void> update(Exercise exercise) => _withUserQueue(() async {
        if (!exercise.isCustom) {
          throw ArgumentError('Only custom exercises can be updated.');
        }
        final existing = await load();
        final index = existing.indexWhere((item) => item.id == exercise.id);
        if (index < 0) {
          throw ArgumentError('Custom exercise does not exist: ${exercise.id}');
        }
        final updated = List<Exercise>.of(existing);
        updated[index] = exercise;
        await _saveUnlocked(updated);
      });

  /// Removes the matching ID; removing an unknown ID is a no-op.
  Future<void> remove(String exerciseId) => _withUserQueue(() async {
        final existing = await load();
        if (!existing.any((item) => item.id == exerciseId)) return;
        await _saveUnlocked(
          existing.where((item) => item.id != exerciseId).toList(),
        );
      });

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

/// Returns a validation message when a custom name conflicts with the
/// built-in catalogue or another custom exercise; otherwise returns null.
String? validateCustomExerciseName(
  String name,
  List<Exercise> customExercises, {
  String? excludeId,
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'Enter an exercise name.';
  if (findExerciseByQuery(trimmed) != null) {
    return 'This name matches a built-in exercise or alias.';
  }
  final normalized = normalizeExerciseName(trimmed);
  final duplicate = customExercises.any(
    (exercise) =>
        exercise.id != excludeId &&
        normalizeExerciseName(exercise.name) == normalized,
  );
  if (duplicate) return 'An exercise with this name already exists.';
  return null;
}
