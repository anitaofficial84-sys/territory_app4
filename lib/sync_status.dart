import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where one activity stands with the cloud backup.
enum SyncState { pending, synced, needsAttention }

/// Remembers, per activity, whether its cloud backup finished. The state is
/// kept on the phone so it survives an app restart. An activity the tracker
/// has never heard of has no state (`null`) and shows no badge.
class SyncTracker {
  SyncTracker._();

  static const _key = 'territory_sync_state_v1';

  /// Bumped whenever a state changes, so the UI can rebuild.
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static final Map<String, SyncState> _states = <String, SyncState>{};
  static bool _loaded = false;

  /// Short description of the last failure, or null when the last attempt
  /// worked. For display only.
  static String? lastError;

  static SyncState? _parse(String? s) {
    switch (s) {
      case 'pending':
        return SyncState.pending;
      case 'synced':
        return SyncState.synced;
      case 'needs':
        return SyncState.needsAttention;
    }
    return null;
  }

  static String _name(SyncState s) {
    switch (s) {
      case SyncState.pending:
        return 'pending';
      case SyncState.synced:
        return 'synced';
      case SyncState.needsAttention:
        return 'needs';
    }
  }

  /// Reads the saved states once. A state set before this finished is kept.
  static Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        m.forEach((id, v) {
          final s = _parse(v as String?);
          if (s != null && !_states.containsKey(id)) _states[id] = s;
        });
      }
    } catch (_) {}
    _loaded = true;
    version.value++;
  }

  static SyncState? stateOf(String id) => _states[id];

  static int get pendingCount =>
      _states.values.where((s) => s == SyncState.pending).length;

  static int get attentionCount =>
      _states.values.where((s) => s == SyncState.needsAttention).length;

  /// True when something is waiting or failed, so a retry makes sense.
  static bool get hasUnsynced => pendingCount > 0 || attentionCount > 0;

  /// True when an id that starts with [prefix] is waiting or needs attention.
  static bool hasUnsyncedWithPrefix(String prefix) => _states.entries
      .any((e) => e.key.startsWith(prefix) && e.value != SyncState.synced);

  static Future<void> markPending(String id) => _set(id, SyncState.pending);

  static Future<void> markSynced(String id) async {
    lastError = null;
    await _set(id, SyncState.synced);
  }

  static Future<void> markFailed(String id, Object error) {
    lastError = error.toString();
    return _set(id, SyncState.needsAttention);
  }

  /// Marks many activities as backed up with a single write.
  static Future<void> markManySynced(Iterable<String> ids) async {
    await load();
    var changed = false;
    for (final id in ids) {
      if (_states[id] != SyncState.synced) {
        _states[id] = SyncState.synced;
        changed = true;
      }
    }
    if (!changed) return;
    version.value++;
    await _persist();
  }

  /// Notes a failure that is not tied to one activity (for example a failed
  /// full sync while offline).
  static void recordError(Object error) {
    lastError = error.toString();
    version.value++;
  }

  static void clearError() {
    if (lastError == null) return;
    lastError = null;
    version.value++;
  }

  /// Clears all cached sync states (for example on sign-out or account deletion).
  static void reset() {
    _states.clear();
    _loaded = false;
    lastError = null;
    version.value++;
  }

  static Future<void> _set(String id, SyncState s) async {
    await load();
    _states[id] = s;
    version.value++;
    await _persist();
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(_states.map((id, s) => MapEntry(id, _name(s)))),
      );
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTest() {
    _states.clear();
    _loaded = false;
    lastError = null;
    version.value = 0;
  }
}

/// Small badge for one activity: an icon and a word, never colour alone.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({super.key, required this.activityId});

  final String activityId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: SyncTracker.version,
        builder: (context, _, __) {
          final s = SyncTracker.stateOf(activityId);
          if (s == null) return const SizedBox.shrink();
          final IconData icon;
          final String label;
          switch (s) {
            case SyncState.pending:
              icon = Icons.cloud_upload_outlined;
              label = 'Waiting to back up';
            case SyncState.synced:
              icon = Icons.cloud_done_outlined;
              label = 'Backed up';
            case SyncState.needsAttention:
              icon = Icons.cloud_off_outlined;
              label = 'Needs attention';
          }
          final style = Theme.of(context).textTheme.bodySmall;
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14),
                const SizedBox(width: 4),
                Text(label, style: style),
              ],
            ),
          );
        },
      );
}
