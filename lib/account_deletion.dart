import 'workout_store.dart';
import 'activity_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync.dart';

enum DeleteAccountResult { deleted, cancelled, failed }

/// Asks for confirmation, deletes the Firebase account (re-authenticating if
/// Firebase requires a recent login), then clears all data stored on this
/// device. Local data is only cleared after the account is really deleted.
Future<DeleteAccountResult> deleteAccountFlow(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    messenger.showSnackBar(const SnackBar(content: Text('You are not signed in.')));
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
  try {
    await CloudSync.deleteAll().timeout(const Duration(seconds: 10), onTimeout: () {});
  } catch (_) {}
  try {
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') rethrow;
      if (!context.mounted) return DeleteAccountResult.cancelled;
      final ok = await _reauthenticate(context, user);
      if (!ok) return DeleteAccountResult.cancelled;
      await user.delete();
    }
  } on FirebaseAuthException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(_message(e))));
    return DeleteAccountResult.failed;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not delete the account. Nothing was deleted.')),
    );
    return DeleteAccountResult.failed;
  }
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await ActivityStore.clear();
  await WorkoutStore.clear();
  messenger.showSnackBar(const SnackBar(content: Text('Account deleted.')));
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
