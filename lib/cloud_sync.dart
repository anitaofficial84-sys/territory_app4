import 'workout_sync.dart';
import 'activity_store.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'sync_status.dart';

/// Backs activities up to Firestore under users/{uid}/activities so history
/// survives uninstall, reinstall and a new phone. Local storage stays the
/// source the UI reads; everything here is best effort and never throws.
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
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('activities');
  }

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

  /// Records that an activity was deleted locally so sync never revives it.
  static Future<void> pushDelete(String id) async {
    try {
      await ActivityStore.addPendingDelete(id);
      final col = _col();
      if (col == null) return;
      await SyncTracker.markPending(id);
      col.doc(_docId(id)).set({
        'id': id,
        'deleted': true,
        'deleted_at': FieldValue.serverTimestamp(),
      }).then(
        (_) async {
          await ActivityStore.clearPendingDelete(id);
          await SyncTracker.markSynced(id);
        },
        onError: (Object e) => SyncTracker.markFailed(id, e),
      );
    } catch (e) {
      unawaited(SyncTracker.markFailed(id, e));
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
      final col = _col();
      if (user == null || col == null) return;
      final snap = await col.get(const GetOptions(source: Source.server));
      final cloud = <String, Activity>{};
      final cloudDeleted = <String>{};
      for (final d in snap.docs) {
        final data = d.data();
        try {
          if (data['deleted'] == true) {
            cloudDeleted.add((data['id'] as String?) ?? Uri.decodeComponent(d.id));
          } else {
            final a = Activity.fromJson(Map<String, dynamic>.from(data));
            cloud[a.id] = a;
          }
        } catch (_) {}
      }
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final switched = owner != null && owner != user.uid;
      final pending = switched ? <String>{} : await ActivityStore.pendingDeletes();
      final deletedIds = <String>{...cloudDeleted, ...pending};
      final local = switched ? <Activity>[] : await ActivityStore.loadAll();
      final merged = <String, Activity>{
        for (final entry in cloud.entries)
          if (!deletedIds.contains(entry.key)) entry.key: entry.value,
      };
      unawaited(SyncTracker.markManySynced(merged.keys));
      for (final a in local) {
        if (deletedIds.contains(a.id)) continue;
        merged[a.id] = a;
        if (!cloud.containsKey(a.id)) unawaited(pushActivity(a));
      }
      for (final id in pending) {
        if (cloudDeleted.contains(id)) {
          await ActivityStore.clearPendingDelete(id);
        } else {
          unawaited(pushDelete(id));
        }
      }
      final list = merged.values.toList()
        ..sort((x, y) => x.started.compareTo(y.started));
      await _syncProgress(prefs, switched: switched);
      await ActivityStore.replaceAll(list);
      unawaited(WorkoutSync.sync());
      await prefs.setString(_ownerKey, user.uid);
      SyncTracker.clearError();
    } catch (e) {
      SyncTracker.recordError(e);
    }
  }

  /// Removes the signed-in user's cloud activities. Must run before the
  /// Firebase account itself is deleted.
  static Future<void> deleteAll() async {
    try {
      await WorkoutSync.deleteAll();
      final col = _col();
      if (col == null) return;
      await _progressDoc()?.delete();
      final snap = await col.get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    } catch (_) {}
  }

  static DocumentReference<Map<String, dynamic>>? _progressDoc() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('state')
        .doc('progress');
  }

  /// Merges territory progress (claimed cells, coins, XP, coin carry
  /// distance) with the cloud copy. Cells are a union; the counters only ever
  /// grow, so the larger value wins. The cloud copy is only read from the
  /// server, and nothing is written when that read fails, so an offline
  /// reinstall can never overwrite real progress with an empty one.
  static Future<void> _syncProgress(
    SharedPreferences prefs, {
    required bool switched,
  }) async {
    try {
      final doc = _progressDoc();
      if (doc == null) return;
      final snap = await doc.get(const GetOptions(source: Source.server));
      final data = snap.data() ?? <String, dynamic>{};
      final cloudCells =
          (data['cells'] as List?)?.map((e) => e.toString()).toSet() ??
              <String>{};
      final cloudCoins = (data['coins'] as num?)?.toInt() ?? 0;
      final cloudXp = (data['xp'] as num?)?.toInt() ?? 0;
      final cloudCarry = (data['carry_m'] as num?)?.toDouble() ?? 0.0;
      final localCells = switched
          ? <String>{}
          : (prefs.getStringList(_cellsKey) ?? <String>[]).toSet();
      final localCoins = switched ? 0 : (prefs.getInt(_coinsKey) ?? 0);
      final localXp = switched ? 0 : (prefs.getInt(_xpKey) ?? 0);
      final localCarry = switched ? 0.0 : (prefs.getDouble(_carryKey) ?? 0.0);
      final cells = <String>{...cloudCells, ...localCells};
      final coins = math.max(cloudCoins, localCoins);
      final xp = math.max(cloudXp, localXp);
      final carry = math.max(cloudCarry, localCarry);
      await prefs.setStringList(_cellsKey, cells.toList());
      await prefs.setInt(_coinsKey, coins);
      await prefs.setInt(_xpKey, xp);
      await prefs.setDouble(_carryKey, carry);
      final changed = cells.length != cloudCells.length ||
          coins != cloudCoins ||
          xp != cloudXp ||
          carry != cloudCarry;
      if (changed) {
        unawaited(_writeProgress(doc, cells, coins, xp, carry));
      }
    } catch (_) {}
  }

  static Future<void> _writeProgress(
    DocumentReference<Map<String, dynamic>> doc,
    Set<String> cells,
    int coins,
    int xp,
    double carry,
  ) async {
    try {
      await doc.set({
        'cells': cells.toList(),
        'coins': coins,
        'xp': xp,
        'carry_m': carry,
        'updated_at': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  /// Uploads progress after an activity is finished. Safe to call without
  /// awaiting.
  static Future<void> pushProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _syncProgress(prefs, switched: false);
    } catch (_) {}
  }
}
