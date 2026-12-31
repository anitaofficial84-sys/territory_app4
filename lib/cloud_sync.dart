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
/// source the UI reads. Sync is best effort; account deletion is strict.
class CloudSync {
  static const _activitiesKey = 'territory_activities_v2';
  static const _ownerKey = 'territory_sync_uid';
  static const _cellsKey = 'territory_hex_cells';
  static const _coinsKey = 'territory_coins';
  static const _xpKey = 'territory_king_xp';
  static const _carryKey = 'territory_coin_carry_m';
  // Firestore documents are limited to 1 MB, so very long routes are thinned
  // in the cloud copy only. The copy on the phone keeps every point.
  static const _maxPoints = 6000;

  static CollectionReference<Map<String, dynamic>>? _col() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null ? null : _activitiesCollection(uid);
  }

  static CollectionReference<Map<String, dynamic>> _activitiesCollection(
    String uid,
  ) => FirebaseFirestore.instance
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
  static Future<void> pushActivity(Activity a) async {
    try {
      final col = _col();
      if (col == null) return;
      await SyncTracker.markPending(a.id);
      col.doc(_docId(a.id)).set(_toDoc(a)).then(
            (_) => SyncTracker.markSynced(a.id),
            onError: (Object e) => SyncTracker.markFailed(a.id, e),
          );
    } catch (e) {
      unawaited(SyncTracker.markFailed(a.id, e));
    }
  }

  static Future<void>? _syncFuture;

  /// Merges cloud and local history for the signed-in user and uploads
  /// anything the cloud does not have yet. If another account was last used
  /// on this phone, its local history is not mixed into this account.
  static Future<void> sync() => _syncFuture ??= _syncImpl().whenComplete(() {
        _syncFuture = null;
      });

  static Future<void> _syncImpl() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final col = _activitiesCollection(user.uid);
      final snap = await col.get(const GetOptions(source: Source.server));
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw StateError('Signed-in account changed during sync.');
      }
      final cloud = <String, Activity>{};
      for (final d in snap.docs) {
        try {
          final a = Activity.fromJson(Map<String, dynamic>.from(d.data()));
          cloud[a.id] = a;
        } catch (_) {}
      }
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final switched = owner != null && owner != user.uid;
      final local = switched ? <Activity>[] : await ActivityStore.loadAll();
      final merged = <String, Activity>{...cloud};
      unawaited(SyncTracker.markManySynced(cloud.keys));
      for (final a in local) {
        merged[a.id] = a;
      }
      final list = merged.values.toList()
        ..sort((x, y) => x.started.compareTo(y.started));

      // Do not replace local history or claim a new owner until the new
      // account's progress has been read and merged successfully.
      await _syncProgress(prefs, switched: switched, uid: user.uid);
      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw StateError('Signed-in account changed during sync.');
      }
      await ActivityStore.replaceAll(list);
      for (final a in local) {
        if (!cloud.containsKey(a.id)) unawaited(pushActivity(a));
      }
      unawaited(WorkoutSync.sync());
      final ownerSaved = await prefs.setString(_ownerKey, user.uid);
      if (!ownerSaved) {
        throw StateError('Could not persist the signed-in sync owner.');
      }
      SyncTracker.clearError();
    } catch (e) {
      SyncTracker.recordError(e);
    }
  }

  /// Removes the signed-in user's cloud activities. Must run before the
  /// Firebase account itself is deleted.
  static Future<void> deleteAll({String? expectedUid}) async {
    final uid = expectedUid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('No signed-in account to delete.');

    // Fail closed: the account must not be deleted unless every cloud
    // collection has been removed successfully. Retrying is safe after a
    // partial deletion because already-deleted documents are simply absent.
    await WorkoutSync.deleteAll(expectedUid: uid);
    await _progressDoc(uid).delete();
    final snap = await _activitiesCollection(uid)
        .get(const GetOptions(source: Source.server));
    for (final d in snap.docs) {
      await d.reference.delete();
    }
  }

  static DocumentReference<Map<String, dynamic>> _progressDoc(String uid) =>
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
  static Future<void> _syncProgress(
    SharedPreferences prefs, {
    required bool switched,
    required String uid,
  }) async {
    final doc = _progressDoc(uid);
    final merged = await FirebaseFirestore.instance.runTransaction(
      (transaction) async {
        final snap = await transaction.get(doc);
        final data = snap.data() ?? <String, dynamic>{};
        final result = mergeProgress(
          cloudCells: (data['cells'] as List?)?.map((e) => e.toString()) ??
              const <String>[],
          cloudCoins: (data['coins'] as num?)?.toInt() ?? 0,
          cloudXp: (data['xp'] as num?)?.toInt() ?? 0,
          cloudCarry: (data['carry_m'] as num?)?.toDouble() ?? 0.0,
          localCells: switched
              ? const <String>[]
              : (prefs.getStringList(_cellsKey) ?? const <String>[]),
          localCoins: switched ? 0 : (prefs.getInt(_coinsKey) ?? 0),
          localXp: switched ? 0 : (prefs.getInt(_xpKey) ?? 0),
          localCarry: switched ? 0.0 : (prefs.getDouble(_carryKey) ?? 0.0),
          switched: switched,
        );
        final cloudCells =
            (data['cells'] as List?)?.map((e) => e.toString()).toSet() ??
                <String>{};
        final changed = result.cells.length != cloudCells.length ||
            result.coins != ((data['coins'] as num?)?.toInt() ?? 0) ||
            result.xp != ((data['xp'] as num?)?.toInt() ?? 0) ||
            result.carry != ((data['carry_m'] as num?)?.toDouble() ?? 0.0);
        if (changed) {
          transaction.set(doc, {
            'cells': result.cells.toList(),
            'coins': result.coins,
            'xp': result.xp,
            'carry_m': result.carry,
            'updated_at': FieldValue.serverTimestamp(),
          });
        }
        return result;
      },
    );

    // A failed server read/transaction leaves both the local values and owner
    // marker untouched. A switched account never imports the previous
    // account's global local progress keys.
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Signed-in account changed during progress sync.');
    }
    final cellsSaved = await prefs.setStringList(_cellsKey, merged.cells.toList());
    final coinsSaved = await prefs.setInt(_coinsKey, merged.coins);
    final xpSaved = await prefs.setInt(_xpKey, merged.xp);
    final carrySaved = await prefs.setDouble(_carryKey, merged.carry);
    if (!cellsSaved || !coinsSaved || !xpSaved || !carrySaved) {
      throw StateError('Could not persist the merged local progress snapshot.');
    }
  }

  /// Uploads progress after an activity is finished. Safe to call without
  /// awaiting.
  static Future<void> pushProgress() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final switched = owner != null && owner != uid;
      await _syncProgress(prefs, switched: switched, uid: uid);
    } catch (_) {}
  }
}
