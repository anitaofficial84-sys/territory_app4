import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'strength_models.dart';
import 'sync_status.dart';
import 'workout_merge.dart';
import 'workout_store.dart';

/// Account-bound cloud backup for workouts.
class WorkoutSync {
  WorkoutSync._();

  static String? _deletingUid;
  static Future<bool>? _syncFuture;
  static final Set<Future<void>> _pendingWrites = <Future<void>>{};

  static CollectionReference<Map<String, dynamic>> _colFor(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('workouts');

  static CollectionReference<Map<String, dynamic>>? _col() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null ? null : _colFor(uid);
  }

  static String _docId(String id) => Uri.encodeComponent(id);
  static String trackerId(String id) => 'workout:$id';

  static bool _isCurrentOwner(String uid) =>
      FirebaseAuth.instance.currentUser?.uid == uid;

  static Future<void> pushWorkout(Workout w, {String? ownerId}) async {
    final uid = ownerId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !_isCurrentOwner(uid) || _deletingUid == uid) return;
    final key = trackerId(w.id);
    try {
      await SyncTracker.markPending(key);
      if (!_isCurrentOwner(uid) || _deletingUid == uid) return;
      final write = _colFor(uid).doc(_docId(w.id)).set({
        ...w.toJson(),
        'synced_at': FieldValue.serverTimestamp(),
      });
      _pendingWrites.add(write);
      try {
        await write;
      } finally {
        _pendingWrites.remove(write);
      }
      if (_isCurrentOwner(uid)) await SyncTracker.markSynced(key);
    } catch (e) {
      if (_isCurrentOwner(uid)) await SyncTracker.markFailed(key, e);
    }
  }

  static Future<void> pushDelete(String id, {String? ownerId}) async {
    final uid = ownerId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || !_isCurrentOwner(uid) || _deletingUid == uid) return;
    final key = trackerId(id);
    try {
      await WorkoutStore.addPendingDelete(id, ownerId: uid);
      if (!_isCurrentOwner(uid) || _deletingUid == uid) return;
      await SyncTracker.markPending(key);
      final write = _colFor(uid).doc(_docId(id)).set({
        'id': id,
        'deleted': true,
        'deleted_at': FieldValue.serverTimestamp(),
      });
      _pendingWrites.add(write);
      try {
        await write;
      } finally {
        _pendingWrites.remove(write);
      }
      if (_isCurrentOwner(uid)) {
        await WorkoutStore.clearPendingDelete(id, ownerId: uid);
        await SyncTracker.markSynced(key);
      }
    } catch (e) {
      if (_isCurrentOwner(uid)) await SyncTracker.markFailed(key, e);
    }
  }

  static Future<bool> sync() {
    if (_deletingUid != null) return Future<bool>.value(false);
    return _syncFuture ??= _syncImpl().whenComplete(() {
      _syncFuture = null;
    });
  }

  static Future<bool> _syncImpl() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _deletingUid != null) return false;
    try {
      final snap = await _colFor(uid).get(const GetOptions(source: Source.server));
      if (!_isCurrentOwner(uid) || _deletingUid == uid) return false;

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

      final pending = await WorkoutStore.pendingDeletes(ownerId: uid);
      final local = await WorkoutStore.loadAll(ownerId: uid);
      if (!_isCurrentOwner(uid) || _deletingUid == uid) return false;
      final r = mergeWorkouts(
        local: local,
        cloud: cloud,
        deletedIds: {...cloudDeleted, ...pending},
      );
      var changed = false;
      for (final w in r.toSaveLocal) {
        if (!_isCurrentOwner(uid) || _deletingUid == uid) return changed;
        await WorkoutStore.save(w, ownerId: uid);
        changed = true;
      }
      for (final id in r.removeLocalIds) {
        if (!_isCurrentOwner(uid) || _deletingUid == uid) return changed;
        await WorkoutStore.delete(id, ownerId: uid);
        changed = true;
      }
      for (final w in r.toUpload) {
        if (!_isCurrentOwner(uid) || _deletingUid == uid) return changed;
        await pushWorkout(w, ownerId: uid);
      }
      for (final id in pending) {
        if (!_isCurrentOwner(uid) || _deletingUid == uid) return changed;
        if (cloudDeleted.contains(id)) {
          await WorkoutStore.clearPendingDelete(id, ownerId: uid);
        } else {
          await pushDelete(id, ownerId: uid);
        }
      }
      if (_isCurrentOwner(uid)) {
        await SyncTracker.markManySynced(r.inSync.map(trackerId));
      }
      return changed;
    } catch (e) {
      if (_isCurrentOwner(uid)) SyncTracker.recordError(e);
      return false;
    }
  }

  /// Deletes cloud workouts for the captured account. The optional pause keeps
  /// this account's workout sync disabled until the parent account-deletion
  /// flow explicitly releases the lock.
  static Future<void> deleteAll({
    String? ownerId,
    bool keepSyncPaused = false,
  }) async {
    final uid = ownerId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('A signed-in account is required for workout deletion.');
    }
    if (_deletingUid != null && _deletingUid != uid) {
      throw StateError('Another account deletion is already in progress.');
    }
    _deletingUid = uid;
    var completed = false;
    try {
      final running = _syncFuture;
      if (running != null) await running;
      if (!_isCurrentOwner(uid)) {
        throw StateError('The signed-in account changed during workout deletion.');
      }
      if (_pendingWrites.isNotEmpty) await Future.wait(_pendingWrites.toList());
      final col = _colFor(uid);
      final snap = await col.get(const GetOptions(source: Source.server));
      for (var offset = 0; offset < snap.docs.length; offset += 450) {
        if (!_isCurrentOwner(uid)) {
          throw StateError('The signed-in account changed during workout deletion.');
        }
        final batch = FirebaseFirestore.instance.batch();
        final end = offset + 450 < snap.docs.length
            ? offset + 450
            : snap.docs.length;
        for (final doc in snap.docs.sublist(offset, end)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      completed = true;
    } finally {
      if (!keepSyncPaused || !completed) _deletingUid = null;
    }
  }

  static void releaseDeletionLock(String ownerId) {
    if (_deletingUid == ownerId) _deletingUid = null;
  }
}
