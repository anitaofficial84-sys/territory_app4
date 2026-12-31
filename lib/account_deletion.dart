import 'workout_store.dart';
import 'activity_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync.dart';
import 'account_deletion_guard.dart';
import 'recording_draft.dart';
import 'sync_status.dart';

enum DeleteAccountResult { deleted, cancelled, failed }

class _DeletionCancelled implements Exception {
  const _DeletionCancelled();
}

/// Deletes cloud data and the Firebase account, then clears this account's
/// local activity and workout files.
Future<DeleteAccountResult> deleteAccountFlow(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are not signed in.')),
      );
    }
    return DeleteAccountResult.failed;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete account?'),
      content: const Text(
        'This permanently deletes your Territory account and clears its data '
        'stored on this device (activities, goals, plan data). It cannot be undone.\n\n'
        'If you have a Pro subscription, cancel it separately in Google Play.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    ),
  );
  if (confirmed != true) return DeleteAccountResult.cancelled;
  if (!context.mounted) return DeleteAccountResult.cancelled;

  final lastSignIn = user.metadata.lastSignInTime;
  final needsFreshLogin = lastSignIn == null ||
      DateTime.now().difference(lastSignIn) > const Duration(minutes: 4);
  if (needsFreshLogin) {
    try {
      final ok = await _reauthenticate(context, user);
      if (!ok) return DeleteAccountResult.cancelled;
    } on FirebaseAuthException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(e))));
      }
      return DeleteAccountResult.failed;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not re-authenticate. Nothing was deleted.')),
        );
      }
      return DeleteAccountResult.failed;
    }
  }

  var cloudCleanupCompleted = false;
  try {
    await deleteCloudThenAuth(
      deleteCloudData: () async {
        await CloudSync.deleteAll(keepSyncPaused: true);
        cloudCleanupCompleted = true;
      },
      deleteAuthAccount: () async {
        try {
          await user.delete();
        } on FirebaseAuthException catch (e) {
          if (e.code != 'requires-recent-login') rethrow;
          if (!context.mounted) throw const _DeletionCancelled();
          final ok = await _reauthenticate(context, user);
          if (!ok) throw const _DeletionCancelled();
          await user.delete();
        }
      },
    );
  } on CloudDeletionFailure {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not safely delete cloud data. Your account and local data were kept. Try again.',
          ),
        ),
      );
    }
    return DeleteAccountResult.failed;
  } on _DeletionCancelled {
    if (cloudCleanupCompleted && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Account deletion was cancelled after cloud cleanup. Your local data remains on this device.',
          ),
        ),
      );
    }
    return DeleteAccountResult.cancelled;
  } on FirebaseAuthException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_message(e, cloudCleanupCompleted: cloudCleanupCompleted))),
      );
    }
    return DeleteAccountResult.failed;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cloudCleanupCompleted
                ? 'Cloud cleanup completed, but account deletion failed. Your local data remains on this device.'
                : 'Could not delete the account. Nothing was deleted.',
          ),
        ),
      );
    }
    return DeleteAccountResult.failed;
  } finally {
    CloudSync.releaseDeletionLock(user.uid);
  }

  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
  final prefs = await SharedPreferences.getInstance();
  await _clearDeletedAccountPreferences(prefs, user.uid);
  await ActivityStore.clear(ownerId: user.uid);
  await WorkoutStore.clear(ownerId: user.uid);
  await RecordingDraft.clear(ownerId: user.uid);
  SyncTracker.reset();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Account deleted.')));
  }
  return DeleteAccountResult.deleted;
}

Future<bool> _reauthenticate(BuildContext context, User user) async {
  final providerIds = user.providerData.map((p) => p.providerId).toList();
  if (providerIds.contains('password')) {
    final email = user.email;
    if (email == null) return false;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (password == null || password.isEmpty) return false;
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    return true;
  }
  await user.reauthenticateWithProvider(GoogleAuthProvider());
  return true;
}

String _message(FirebaseAuthException e, {bool cloudCleanupCompleted = false}) {
  switch (e.code) {
    case 'wrong-password':
    case 'invalid-credential':
      return cloudCleanupCompleted
          ? 'Account deletion failed after cloud cleanup. Your local data remains on this device.'
          : 'Wrong password. Nothing was deleted.';
    case 'network-request-failed':
      return cloudCleanupCompleted
          ? 'Account deletion failed after cloud cleanup. Your local data remains on this device.'
          : 'No internet connection. Try again.';
    case 'user-mismatch':
      return 'Please sign in with the same account to delete it.';
    default:
      return cloudCleanupCompleted
          ? 'Could not delete the account (${e.code}). Cloud cleanup completed; local data remains.'
          : 'Could not delete the account (${e.code}). Nothing was deleted.';
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Confirm your password'),
        content: TextField(
          controller: _controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_controller.text),
            child: const Text('Continue'),
          ),
        ],
      );
}

Future<void> _clearDeletedAccountPreferences(
  SharedPreferences prefs,
  String deletedUid,
) async {
  final progressPrefix =
      'territory_progress_snapshot_v1_${Uri.encodeComponent(deletedUid)}_';
  final deletedWorkoutPendingKey =
      'workout_pending_deletes_v1_${Uri.encodeComponent(deletedUid)}';
  final preserved = <String, Object>{};

  for (final key in prefs.getKeys()) {
    final keepProgress = key.startsWith('territory_progress_snapshot_v1_') &&
        !key.startsWith(progressPrefix);
    final keepWorkoutDeletes =
        key.startsWith('workout_pending_deletes_v1_') &&
            key != deletedWorkoutPendingKey;
    if (keepProgress || keepWorkoutDeletes) {
      final value = prefs.get(key);
      if (value != null) preserved[key] = value;
    }
  }

  await prefs.clear();
  for (final entry in preserved.entries) {
    final value = entry.value;
    if (value is String) {
      await prefs.setString(entry.key, value);
    } else if (value is int) {
      await prefs.setInt(entry.key, value);
    } else if (value is double) {
      await prefs.setDouble(entry.key, value);
    } else if (value is bool) {
      await prefs.setBool(entry.key, value);
    } else if (value is List<String>) {
      await prefs.setStringList(entry.key, value);
    }
  }
}
