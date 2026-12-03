import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';

/// Backs activities up to Firestore under users/{uid}/activities so history
/// survives uninstall, reinstall and a new phone. Local storage stays the
/// source the UI reads; everything here is best effort and never throws.
class CloudSync {
  static const _activitiesKey = 'territory_activities_v2';
  static const _ownerKey = 'territory_sync_uid';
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

  /// Uploads one finished activity. Safe to call without awaiting; Firestore
  /// queues the write and sends it once the phone is online.
  static Future<void> pushActivity(Activity a) async {
    try {
      final col = _col();
      if (col == null) return;
      await col.doc(_docId(a.id)).set(_toDoc(a));
    } catch (_) {}
  }

  /// Merges cloud and local history for the signed-in user and uploads
  /// anything the cloud does not have yet. If another account was last used
  /// on this phone, its local history is not mixed into this account.
  static Future<void> sync() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final col = _col();
      if (user == null || col == null) return;
      final snap = await col.get();
      final cloud = <String, Activity>{};
      for (final d in snap.docs) {
        try {
          final a = Activity.fromJson(Map<String, dynamic>.from(d.data()));
          cloud[a.id] = a;
        } catch (_) {}
      }
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_ownerKey);
      final local = (owner != null && owner != user.uid)
          ? <Activity>[]
          : decodeActivities(prefs.getString(_activitiesKey));
      final merged = <String, Activity>{...cloud};
      for (final a in local) {
        merged[a.id] = a;
        if (!cloud.containsKey(a.id)) unawaited(pushActivity(a));
      }
      final list = merged.values.toList()
        ..sort((x, y) => x.started.compareTo(y.started));
      await prefs.setString(_activitiesKey, encodeActivities(list));
      await prefs.setString(_ownerKey, user.uid);
    } catch (_) {}
  }

  /// Removes the signed-in user's cloud activities. Must run before the
  /// Firebase account itself is deleted.
  static Future<void> deleteAll() async {
    try {
      final col = _col();
      if (col == null) return;
      final snap = await col.get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    } catch (_) {}
  }
}
