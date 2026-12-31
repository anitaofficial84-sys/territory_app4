import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'strength_models.dart';
import 'sync_status.dart';
import 'workout_merge.dart';
import 'workout_store.dart';

/// Backs workouts up to Firestore under users/{uid}/workouts, so they survive
/// uninstall, reinstall and a new phone. The phone stays the source the UI
/// reads. Everything here is best effort and never throws.
///
/// A deleted workout leaves a small marker ("deleted": true) in the cloud
/// instead of vanishing, so another phone cannot upload it again.
class WorkoutSync {
  WorkoutSync._();

  static CollectionReference<Map<String, dynamic>>? _col() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('workouts');
  }

  static String _docId(String id) => Uri.encodeComponent(id);

  /// Id used with [SyncTracker], kept apart from activity ids.
  static String trackerId(String id) => 'workout:$id';

  /// Uploads one saved workout. Safe to call without awaiting: Firestore
  /// queues the write while offline, so the state stays "waiting" until the
  /// server confirms it.
  static Future<void> pushWorkout(Workout w) async {
    final key = trackerId(w.id);
    try {
      final col = _col();
      if (col == null) return;
      await SyncTracker.markPending(key);
      col.doc(_docId(w.id)).set({
        ...w.toJson(),
        'synced_at': FieldValue.serverTimestamp(),
      }).then(
        (_) => SyncTracker.markSynced(key),
        onError: (Object e) => SyncTracker.markFailed(key, e),
      );
    } catch (e) {
      unawaited(SyncTracker.markFailed(key, e));
    }
  }

  /// Records that a workout was deleted on this phone. The id is remembered
  /// locally until the cloud confirms, so a sync never revives it.
  static Future<void> pushDelete(String id) async {
    final key = trackerId(id);
    try {
      await WorkoutStore.addPendingDelete(id);
      final col = _col();
      if (col == null) return;
      await SyncTracker.markPending(key);
      col.doc(_docId(id)).set({
        'id': id,
        'deleted': true,
        'deleted_at': FieldValue.serverTimestamp(),
      }).then(
        (_) async {
          await WorkoutStore.clearPendingDelete(id);
          await SyncTracker.markSynced(key);
        },
        onError: (Object e) => SyncTracker.markFailed(key, e),
      );
    } catch (e) {
      unawaited(SyncTracker.markFailed(key, e));
    }
  }

  /// Merges phone and cloud. Returns true when workouts on this phone
  /// changed, so the screen can reload. Reads the cloud from the server only,
  /// so being offline changes nothing instead of acting on stale data.
  static Future<bool> sync() async {
    try {
      final col = _col();
      if (col == null) return false;
      final snap = await col.get(const GetOptions(source: Source.server));
      final cloud = <Workout>[];
      final cloudDeleted = <String>{};
      for (final d in snap.docs) {
        final data = d.data();
        try {
          if (data['deleted'] == true) {
            cloudDeleted.add((data['id'] as String?) ?? Uri.decodeComponent(d.id));
          } else {
            cloud.add(Workout.fromJson(Map<String, dynamic>.from(data)));
          }
        } catch (_) {}
      }
      final pending = await WorkoutStore.pendingDeletes();
      final local = await WorkoutStore.loadAll();
      final r = mergeWorkouts(
        local: local,
        cloud: cloud,
        deletedIds: {...cloudDeleted, ...pending},
      );
      var changed = false;
      for (final w in r.toSaveLocal) {
        await WorkoutStore.save(w);
        changed = true;
      }
      for (final id in r.removeLocalIds) {
        await WorkoutStore.delete(id);
        changed = true;
      }
      for (final w in r.toUpload) {
        unawaited(pushWorkout(w));
      }
      for (final id in pending) {
        if (cloudDeleted.contains(id)) {
          await WorkoutStore.clearPendingDelete(id);
        } else {
          unawaited(pushDelete(id));
        }
      }
      unawaited(SyncTracker.markManySynced(r.inSync.map(trackerId)));
      return changed;
    } catch (e) {
      SyncTracker.recordError(e);
      return false;
    }
  }

  /// Removes this account's cloud workouts. Must run before the Firebase
  /// account itself is deleted.
  static Future<void> deleteAll() async {
    final col = _col();
    if (col == null) {
      throw StateError('A signed-in account is required for workout deletion.');
    }
    final snap = await col.get(const GetOptions(source: Source.server));
    for (var offset = 0; offset < snap.docs.length; offset += 450) {
      final batch = FirebaseFirestore.instance.batch();
      final end = offset + 450 < snap.docs.length
          ? offset + 450
          : snap.docs.length;
      for (final doc in snap.docs.sublist(offset, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }
}
