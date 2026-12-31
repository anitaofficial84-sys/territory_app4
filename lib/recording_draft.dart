import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'activity_model.dart';

/// Keeps a copy of each account's in-progress recording on disk, so an app
/// restart cannot lose a route and switching accounts cannot overwrite it.
class RecordingDraft {
  RecordingDraft._();

  @visibleForTesting
  static Directory? debugDir;
  @visibleForTesting
  static String? Function() uidProvider = _firebaseUid;

  static bool _active = false;
  static String? _activeUid;
  static Future<void> _chain = Future<void>.value();

  static String? _firebaseUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static String _ownerKey(String? uid) =>
      Uri.encodeComponent(uid == null || uid.isEmpty ? 'local' : uid);

  static Future<Directory> _root() async =>
      debugDir ?? await getApplicationSupportDirectory();

  static Future<File> _file(String? uid) async {
    final dir = await _root();
    return File(
      '${dir.path}${Platform.pathSeparator}recording_draft_v1_${_ownerKey(uid)}.json',
    );
  }

  static Future<File> _legacyFile() async {
    final dir = await _root();
    return File('${dir.path}${Platform.pathSeparator}recording_draft_v1.json');
  }

  static Future<void> _migrateLegacyForOwner(String? uid) async {
    final target = await _file(uid);
    if (await target.exists()) return;
    final legacy = await _legacyFile();
    if (!await legacy.exists()) return;
    try {
      final j = jsonDecode(await legacy.readAsString()) as Map<String, dynamic>;
      final owner = j['uid'] as String?;
      if (owner != uid) return;
      await legacy.rename(target.path);
    } catch (_) {
      // Keep an unreadable legacy draft for manual recovery; do not overwrite it.
    }
  }

  /// Call when a new recording starts.
  static void begin() {
    _active = true;
    _activeUid = uidProvider();
  }

  /// Writes only into the folder belonging to the account that began recording.
  static Future<void> save(Activity a) {
    final uid = uidProvider();
    _chain = _chain.then((_) async {
      if (!_active || _activeUid != uid) return;
      try {
        await _migrateLegacyForOwner(uid);
        if (!_active || _activeUid != uid || uidProvider() != uid) return;
        final f = await _file(uid);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(
          jsonEncode({'v': 1, 'uid': uid, 'activity': a.toJson()}),
          flush: true,
        );
        await tmp.rename(f.path);
      } catch (_) {}
    });
    return _chain;
  }

  /// The unfinished activity for the current account, or null.
  static Future<Activity?> load() async {
    final uid = uidProvider();
    try {
      await _chain;
      await _migrateLegacyForOwner(uid);
      if (uidProvider() != uid) return null;
      final f = await _file(uid);
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if ((j['uid'] as String?) != uid) return null;
      final a =
          Activity.fromJson(Map<String, dynamic>.from(j['activity'] as Map));
      if (uidProvider() != uid || a.points.length < 2) return null;
      return a;
    } catch (_) {
      return null;
    }
  }

  /// Clears only the selected account's draft. Supplying [ownerId] lets
  /// account deletion clean up after Firebase Auth has signed the user out.
  static Future<void> clear({String? ownerId}) {
    final uid = ownerId ?? uidProvider();
    if (_activeUid == uid) {
      _active = false;
      _activeUid = null;
    }
    _chain = _chain.then((_) async {
      try {
        final f = await _file(uid);
        if (await f.exists()) await f.delete();
        final tmp = File('${f.path}.tmp');
        if (await tmp.exists()) await tmp.delete();

        final legacy = await _legacyFile();
        if (await legacy.exists()) {
          try {
            final j = jsonDecode(await legacy.readAsString()) as Map<String, dynamic>;
            if ((j['uid'] as String?) == uid) await legacy.delete();
          } catch (_) {}
        }
      } catch (_) {}
    });
    return _chain;
  }
}
