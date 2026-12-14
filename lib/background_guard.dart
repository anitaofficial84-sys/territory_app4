import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Makes sure Android lets the app keep recording while the phone is locked:
/// asks for the notification permission (needed for the foreground service
/// notification on Android 13+) and, up to three times until it is granted,
/// for an exemption from battery optimization, which is what usually kills tracking on locked phones.
class BackgroundGuard {
  static const _askedCountKey = 'territory_battery_prompt_count';
  static const _maxAsks = 3;

  static Future<void> prepare(BuildContext context) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (_) {}
    if (!context.mounted) return;
    try {
      if (await Permission.ignoreBatteryOptimizations.isGranted) return;
      final prefs = await SharedPreferences.getInstance();
      final asked = prefs.getInt(_askedCountKey) ?? 0;
      if (asked >= _maxAsks) return;
      await prefs.setInt(_askedCountKey, asked + 1);
      if (!context.mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Keep tracking with the screen off'),
          content: const Text(
            'To keep recording your route while the phone is locked, '
            'Territory needs to be excluded from battery optimization. '
            'Tap Continue and allow it on the next screen.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (go == true) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (_) {}
  }
}
