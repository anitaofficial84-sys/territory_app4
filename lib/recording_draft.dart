import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';

import 'activity_model.dart';

/// Keeps a copy of the recording in progress on disk, so a run is not lost if
/// Android kills the app or the phone restarts. The copy is rewritten every
/// few seconds while recording and removed once the activity is saved.
class RecordingDraft {
  RecordingDraft._();

  /// Tests point these at a temp folder and a fake user.
  static Directory? debugDir;
  static String? Function() uidProvider = _firebaseUid;

  static bool _active = false;
  static Future<void> _chain = Future<void>.value();

  static String? _firebaseUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static Future<File> _file() async {
    final dir = debugDir ?? await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}recording_draft_v1.json');
  }

  /// Call when a new recording starts.
  static void begin() => _active = true;

  /// Writes the draft. Writes run one after another, and a write that was
  /// queued before [clear] is dropped, so a finished run never comes back.
  static Future<void> save(Activity a) {
    final uid = uidProvider();
    _chain = _chain.then((_) async {
      if (!_active) return;
      try {
        final f = await _file();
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

  /// The unfinished activity of the signed-in user, or null.
  static Future<Activity?> load() async {
    try {
      await _chain;
      final f = await _file();
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final owner = j['uid'] as String?;
      final me = uidProvider();
      if (owner != null && me != null && owner != me) return null;
      final a =
          Activity.fromJson(Map<String, dynamic>.from(j['activity'] as Map));
      return a.points.length < 2 ? null : a;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() {
    _active = false;
    _chain = _chain.then((_) async {
      try {
        final f = await _file();
        if (await f.exists()) await f.delete();
        final tmp = File('${f.path}.tmp');
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    });
    return _chain;
  }
}
