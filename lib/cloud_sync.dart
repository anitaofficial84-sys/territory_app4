import 'workout_sync.dart';
import 'activity_store.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'sync_status.dart';
import 'progress_merge.dart';

/// Backs activities up to Firestore under users/{uid}/activities so history
/// survives uninstall, reinstall and a new phone. Local storage stays the
/// source the UI reads; everything here is best effort and never throws.
class CloudSync {
  static const _ownerKey = 'territory_sync_uid';
  static const _cellsKey = 'territory_hex_cells';
  static const _coinsKey = 'territory_coins';
  static const _xpKey = 'territory_king_xp';
  static const _carryKey = 'territory_coin_carry_m';
  static const _progressOwnerKey = 'territory_progress_owner_uid_v1';
  static const _progressSnapshotPrefix = 'territory_progress_snapshot_v1_';
  // Firestore documents are limited to 1 MB, so very long routes are thinned
  // in the cloud copy only. The copy on the phone keeps every point.
  static const _maxPoints = 6000;

  static CollectionReference<Map<String, dynamic>> _colFor(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('activities');

  static String _docId(String id) => id.replaceAll('/', '_');

  static List<ActivityPoint> _thin(List<ActivityPoint> pts) {
    if (pts.length <= _maxPoints) return pts;
    final step = (pts.length - 1) / (_maxPoints - 1);
    final out = <ActivityPoint>[];
    for (var i = 0; i < _maxPoints; i++) {
      out.add(pts[math.min(pts.length - 1, (i * step).round())]);
    }
    return out;
  }

  static Map<String, dynamic> _toDoc(Activity a) {
    final json = a.toJson();
    json['points'] = _thin(a.points).map((p) => p.toJson()).toList();
    json['synced_at'] = FieldValue.serverTimestamp();
    return json;
  }

  /// Uploads one finished activity and records its backup state. Safe to call
  /// without awaiting: Firestore queues the write while the phone is offline,
  /// so the state stays "waiting" until the server confirms it.
  static Future<void> pushActivity(Activity a, {String? ownerId}) async {
    final uid = ownerId ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null ||
        _deletingUid == uid ||
        FirebaseAuth.instance.currentUser?.uid != uid) return;
    try {
      final col = _colFor(uid);
      await SyncTracker.markPending(a.id);
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      await col.doc(_docId(a.id)).set(_toDoc(a));
      if (FirebaseAuth.instance.currentUser?.uid == uid) {
        await SyncTracker.markSynced(a.id);
      }
    } catch (e) {
      if (FirebaseAuth.instance.currentUser?.uid == uid) {
        await SyncTracker.markFailed(a.id, e);
      }
    }
  }

  static Future<void>? _syncFuture;
  static String? _deletingUid;
  static Future<void>? _progressFuture;

  /// Merges cloud and local history for the signed-in user and uploads
  /// anything the cloud does not have yet. If another account was last used
  /// on this phone, its local history is not mixed into this account.
  static Future<void> sync() {
    if (_deletingUid != null) return Future<void>.value();
    return _syncFuture ??= _syncImpl().whenComplete(() {
      _syncFuture = null;
    });
  }

  static Future<void> _syncImpl() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final col = _colFor(user.uid);
      final snap = await col.get(const GetOptions(source: Source.server));
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
      final cloud = <String, Activity>{};
      for (final d in snap.docs) {
        try {
          final a = Activity.fromJson(Map<String, dynamic>.from(d.data()));
          cloud[a.id] = a;
        } catch (_) {}
      }
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final progressOwner = prefs.getString(_progressOwnerKey) ?? owner;
      if (progressOwner != null && progressOwner != user.uid) {
        final savedPrevious = await _saveProgressSnapshot(
          prefs,
          progressOwner,
          _LocalProgress.fromPrefs(prefs),
        );
        if (!savedPrevious) return;
      }
      final localProgress = progressOwner == user.uid
          ? _LocalProgress.fromPrefs(prefs)
          : progressOwner == null
              ? (_loadProgressSnapshot(prefs, user.uid) ??
                  _LocalProgress.fromPrefs(prefs))
              : _loadProgressSnapshot(prefs, user.uid);

      // Do not overwrite the active local progress until the target account's
      // server read/transaction has succeeded.
      if (!await _syncProgress(
        prefs,
        expectedUid: user.uid,
        localProgress: localProgress,
      )) return;
      if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
          _deletingUid == user.uid) return;

      // Local history is now account-scoped, so keep this account's unsynced
      // records even when switching back from another signed-in account.
      final local = await ActivityStore.loadAll(ownerId: user.uid);
      if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
          _deletingUid == user.uid) return;
      final merged = <String, Activity>{...cloud};
      for (final a in local) {
        merged[a.id] = a;
      }
      final list = merged.values.toList()
        ..sort((x, y) => x.started.compareTo(y.started));
      if (FirebaseAuth.instance.currentUser?.uid != user.uid ||
          _deletingUid == user.uid) return;
      await ActivityStore.replaceAll(list, ownerId: user.uid);
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
      await prefs.setString(_ownerKey, user.uid);
      unawaited(SyncTracker.markManySynced(cloud.keys));
      for (final a in local) {
        if (!cloud.containsKey(a.id)) {
          await pushActivity(a, ownerId: user.uid);
          if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;
        }
      }
      if (_deletingUid != user.uid &&
          FirebaseAuth.instance.currentUser?.uid == user.uid) {
        unawaited(WorkoutSync.sync());
      }
      SyncTracker.clearError();
    } catch (e) {
      SyncTracker.recordError(e);
    }
  }

  /// Removes the signed-in user's cloud activities. Must run before the
  /// Firebase account itself is deleted.
  static Future<void> deleteAll({bool keepSyncPaused = false}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('A signed-in account is required for cloud deletion.');
    }
    if (_deletingUid != null && _deletingUid != uid) {
      throw StateError('Another account deletion is already in progress.');
    }
    _deletingUid = uid;
    var completed = false;
    try {
      final running = _syncFuture;
      if (running != null) await running;
      final progressWrite = _progressFuture;
      if (progressWrite != null) await progressWrite;
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('The signed-in account changed during cloud deletion.');
      }
      final col = _colFor(uid);
      final progress = _progressDocFor(uid);
      await WorkoutSync.deleteAll(ownerId: uid, keepSyncPaused: true);
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('The signed-in account changed during cloud deletion.');
      }
      await progress.delete();
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('The signed-in account changed during cloud deletion.');
      }
      final snap = await col.get(const GetOptions(source: Source.server));
      for (var offset = 0; offset < snap.docs.length; offset += 450) {
        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          throw StateError('The signed-in account changed during cloud deletion.');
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
      if (!completed || !keepSyncPaused) releaseDeletionLock(uid);
    }
  }

  /// Releases the sync pause after Firebase account deletion succeeds or
  /// the caller aborts the account-deletion flow.
  static void releaseDeletionLock(String ownerId) {
    if (_deletingUid == ownerId) {
      _deletingUid = null;
      WorkoutSync.releaseDeletionLock(ownerId);
    }
  }

  static DocumentReference<Map<String, dynamic>> _progressDocFor(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('state')
          .doc('progress');

  /// Merges territory progress (claimed cells, coins, XP, coin carry
  /// distance) with the cloud copy. Cells are a union; the counters only ever
  /// grow, so the larger value wins. The cloud copy is only read from the
  /// server, and nothing is written when that read fails, so an offline
  /// reinstall can never overwrite real progress with an empty one.
  static Future<bool> _syncProgress(
    SharedPreferences prefs, {
    required String expectedUid,
    required _LocalProgress? localProgress,
  }) async {
    try {
      if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return false;
      final doc = _progressDocFor(expectedUid);
      final localCells = localProgress?.cells ?? <String>{};
      final localCoins = localProgress?.coins ?? 0;
      final localXp = localProgress?.xp ?? 0;
      final localCarry = localProgress?.carryMeters ?? 0.0;

      // A transaction prevents two devices from losing each other's progress
      // when both read and update the same progress document concurrently.
      final merged = await FirebaseFirestore.instance.runTransaction(
        (transaction) async {
          final snap = await transaction.get(doc);
          final data = snap.data() ?? <String, dynamic>{};
          final cloudCells =
              (data['cells'] as List?)?.map((e) => e.toString()).toSet() ??
                  <String>{};
          final result = mergeProgress(
            cloudCells: cloudCells,
            cloudCoins: (data['coins'] as num?)?.toInt() ?? 0,
            cloudXp: (data['xp'] as num?)?.toInt() ?? 0,
            cloudCarryMeters: (data['carry_m'] as num?)?.toDouble() ?? 0.0,
            localCells: localCells,
            localCoins: localCoins,
            localXp: localXp,
            localCarryMeters: localCarry,
            includeLocal: localProgress != null,
          );
          final changed = result.cells.length != cloudCells.length ||
              result.coins != ((data['coins'] as num?)?.toInt() ?? 0) ||
              result.xp != ((data['xp'] as num?)?.toInt() ?? 0) ||
              result.carryMeters !=
                  ((data['carry_m'] as num?)?.toDouble() ?? 0.0);
          if (changed) {
            transaction.set(doc, {
              'cells': result.cells.toList(),
              'coins': result.coins,
              'xp': result.xp,
              'carry_m': result.carryMeters,
              'updated_at': FieldValue.serverTimestamp(),
            });
          }
          return result;
        },
      );

      if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return false;
      final previous = _LocalProgress.fromPrefs(prefs);
      final previousOwner = prefs.getString(_progressOwnerKey);
      final cellsSaved = await prefs.setStringList(_cellsKey, merged.cells.toList());
      if (!cellsSaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      final coinsSaved = await prefs.setInt(_coinsKey, merged.coins);
      if (!coinsSaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      final xpSaved = await prefs.setInt(_xpKey, merged.xp);
      if (!xpSaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      final carrySaved = await prefs.setDouble(_carryKey, merged.carryMeters);
      if (!carrySaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      final ownerSaved = await prefs.setString(_progressOwnerKey, expectedUid);
      if (!ownerSaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      final snapshotSaved = await _saveProgressSnapshot(
        prefs,
        expectedUid,
        _LocalProgress(
          cells: merged.cells,
          coins: merged.coins,
          xp: merged.xp,
          carryMeters: merged.carryMeters,
        ),
      );
      if (!snapshotSaved || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        await _restoreProgressPrefs(prefs, previous, previousOwner);
        return false;
      }
      return true;
    } catch (e) {
      SyncTracker.recordError(e);
      return false;
    }
  }

  /// Uploads progress after an activity is finished. Safe to call without
  /// awaiting.
  static Future<void> pushProgress() {
    if (_deletingUid != null) return Future<void>.value();
    return _progressFuture ??= _pushProgressImpl().whenComplete(() {
      _progressFuture = null;
    });
  }

  static Future<void> _pushProgressImpl() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || _deletingUid == uid) return;
      final prefs = await SharedPreferences.getInstance();
      if (FirebaseAuth.instance.currentUser?.uid != uid ||
          _deletingUid == uid) return;
      final progressOwner =
          prefs.getString(_progressOwnerKey) ?? prefs.getString(_ownerKey);
      if (progressOwner != null && progressOwner != uid) {
        final archived = await _saveProgressSnapshot(
          prefs,
          progressOwner,
          _LocalProgress.fromPrefs(prefs),
        );
        if (!archived) return;
      }
      final local = progressOwner == uid
          ? _LocalProgress.fromPrefs(prefs)
          : progressOwner == null
              ? (_loadProgressSnapshot(prefs, uid) ??
                  _LocalProgress.fromPrefs(prefs))
              : _loadProgressSnapshot(prefs, uid);
      await _syncProgress(
        prefs,
        expectedUid: uid,
        localProgress: local,
      );
    } catch (_) {}
  }
}

class _LocalProgress {
  const _LocalProgress({
    required this.cells,
    required this.coins,
    required this.xp,
    required this.carryMeters,
  });

  final Set<String> cells;
  final int coins;
  final int xp;
  final double carryMeters;

  factory _LocalProgress.fromPrefs(SharedPreferences prefs) => _LocalProgress(
        cells: (prefs.getStringList('territory_hex_cells') ?? <String>[]).toSet(),
        coins: prefs.getInt('territory_coins') ?? 0,
        xp: prefs.getInt('territory_king_xp') ?? 0,
        carryMeters: prefs.getDouble('territory_coin_carry_m') ?? 0.0,
      );
}

String _progressSnapshotKey(String uid, String field) =>
    'territory_progress_snapshot_v1_${Uri.encodeComponent(uid)}_$field';

_LocalProgress? _loadProgressSnapshot(SharedPreferences prefs, String uid) {
  final marker = _progressSnapshotKey(uid, 'saved');
  if (prefs.getBool(marker) != true) return null;
  return _LocalProgress(
    cells: (prefs.getStringList(_progressSnapshotKey(uid, 'cells')) ?? <String>[]).toSet(),
    coins: prefs.getInt(_progressSnapshotKey(uid, 'coins')) ?? 0,
    xp: prefs.getInt(_progressSnapshotKey(uid, 'xp')) ?? 0,
    carryMeters: prefs.getDouble(_progressSnapshotKey(uid, 'carry')) ?? 0.0,
  );
}

Future<bool> _saveProgressSnapshot(
  SharedPreferences prefs,
  String uid,
  _LocalProgress progress,
) async {
  final marker = _progressSnapshotKey(uid, 'saved');
  await prefs.setBool(marker, false);
  final cells = await prefs.setStringList(
    _progressSnapshotKey(uid, 'cells'),
    progress.cells.toList(),
  );
  final coins = await prefs.setInt(_progressSnapshotKey(uid, 'coins'), progress.coins);
  final xp = await prefs.setInt(_progressSnapshotKey(uid, 'xp'), progress.xp);
  final carry = await prefs.setDouble(_progressSnapshotKey(uid, 'carry'), progress.carryMeters);
  if (!cells || !coins || !xp || !carry) return false;
  return prefs.setBool(marker, true);
}

Future<void> _restoreProgressPrefs(
  SharedPreferences prefs,
  _LocalProgress progress,
  String? owner,
) async {
  await prefs.setStringList('territory_hex_cells', progress.cells.toList());
  await prefs.setInt('territory_coins', progress.coins);
  await prefs.setInt('territory_king_xp', progress.xp);
  await prefs.setDouble('territory_coin_carry_m', progress.carryMeters);
  if (owner == null) {
    await prefs.remove('territory_progress_owner_uid_v1');
  } else {
    await prefs.setString('territory_progress_owner_uid_v1', owner);
  }
}
