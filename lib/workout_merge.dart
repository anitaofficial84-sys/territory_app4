import 'strength_models.dart';

class WorkoutMergeResult {
  const WorkoutMergeResult({
    required this.merged,
    required this.toUpload,
    required this.toSaveLocal,
    required this.removeLocalIds,
    required this.inSync,
  });

  /// The workouts every device should end up with, oldest first.
  final List<Workout> merged;

  /// Local workouts the cloud is missing or has an older copy of.
  final List<Workout> toUpload;

  /// Cloud workouts this phone is missing or has an older copy of.
  final List<Workout> toSaveLocal;

  /// Local workouts that were deleted elsewhere.
  final Set<String> removeLocalIds;

  /// Ids where phone and cloud already agree (or the phone just caught up).
  final Set<String> inSync;
}

/// Combines the phone's workouts with the cloud's. The newer copy of a
/// workout wins, and an id in [deletedIds] is gone everywhere, never revived.
WorkoutMergeResult mergeWorkouts({
  required Iterable<Workout> local,
  required Iterable<Workout> cloud,
  required Set<String> deletedIds,
}) {
  final cloudById = {
    for (final c in cloud)
      if (!deletedIds.contains(c.id)) c.id: c,
  };
  final localById = {for (final l in local) l.id: l};
  final merged = <String, Workout>{};
  final toUpload = <Workout>[];
  final toSaveLocal = <Workout>[];
  final remove = <String>{};
  final inSync = <String>{};

  for (final l in localById.values) {
    if (deletedIds.contains(l.id)) {
      remove.add(l.id);
      continue;
    }
    final c = cloudById[l.id];
    if (c == null || l.updatedAt.isAfter(c.updatedAt)) {
      merged[l.id] = l;
      toUpload.add(l);
    } else if (c.updatedAt.isAfter(l.updatedAt)) {
      merged[l.id] = c;
      toSaveLocal.add(c);
      inSync.add(c.id);
    } else {
      merged[l.id] = l;
      inSync.add(l.id);
    }
  }
  for (final c in cloudById.values) {
    if (localById.containsKey(c.id)) continue;
    merged[c.id] = c;
    toSaveLocal.add(c);
    inSync.add(c.id);
  }
  final list = merged.values.toList()
    ..sort((a, b) => a.started.compareTo(b.started));
  return WorkoutMergeResult(
    merged: list,
    toUpload: toUpload,
    toSaveLocal: toSaveLocal,
    removeLocalIds: remove,
    inSync: inSync,
  );
}
