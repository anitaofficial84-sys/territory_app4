import 'workout_store.dart';
import 'activity_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync.dart';
import 'recording_draft.dart';
import 'sync_status.dart';
import 'account_deletion_safety.dart';

enum DeleteAccountResult { deleted, cancelled, failed }

/// Asks for confirmation, ensures recent authentication if needed, deletes
/// cloud data and the Firebase account, then clears all local data.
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
        'This permanently deletes your Territory account and clears all data '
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

  // Re-authenticate proactively if the last sign-in is older than 4 minutes
  // so we don't wipe Firestore data before discovering `requires-recent-login`.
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

  try {
    await deleteAccountAfterCloudCleanup(
      deleteCloudData: () => CloudSync.deleteAll(expectedUid: user.uid),
      deleteAuthAccount: () async {
        try {
          await user.delete();
        } on FirebaseAuthException catch (e) {
          if (e.code != 'requires-recent-login') rethrow;
          if (!context.mounted) throw const AccountDeletionCancelled();
          final ok = await _reauthenticate(context, user);
          if (!ok) throw const AccountDeletionCancelled();
          await user.delete();
        }
      },
    );
  } on CloudCleanupException {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete cloud data. Your account and device data were kept. Try again.'),
        ),
      );
    }
    return DeleteAccountResult.failed;
  } on AccountDeletionCancelled {
    return DeleteAccountResult.cancelled;
  } on FirebaseAuthException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cloud data was deleted, but account deletion failed (${e.code}). Sign in again and retry.')),
      );
    }
    return DeleteAccountResult.failed;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cloud data was deleted, but account deletion did not finish. Sign in again and retry.')),
      );
    }
    return DeleteAccountResult.failed;
  }

  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await ActivityStore.clear();
  await WorkoutStore.clear();
  await RecordingDraft.clear();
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

String _message(FirebaseAuthException e) {
  switch (e.code) {
    case 'wrong-password':
    case 'invalid-credential':
      return 'Wrong password. Nothing was deleted.';
    case 'network-request-failed':
      return 'No internet connection. Try again.';
    case 'user-mismatch':
      return 'Please sign in with the same account to delete it.';
    default:
      return 'Could not delete the account (${e.code}). Nothing was deleted.';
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
