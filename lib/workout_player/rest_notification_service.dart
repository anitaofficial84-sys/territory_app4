import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'session_controller.dart';

/// Platform boundary kept separate so scheduling order can be unit-tested.
abstract class RestNotificationDriver {
  Future<void> schedule(DateTime deadline);
  Future<void> cancel();
}

/// Serialises updates so an older asynchronous schedule cannot survive a
/// newer pause, skip, replacement or session exit.
class RestNotificationService implements RestNotificationScheduler {
  RestNotificationService({required RestNotificationDriver driver})
      : _driver = driver;

  static final RestNotificationService instance = RestNotificationService(
    driver: FlutterLocalRestNotificationDriver(),
  );

  static const int notificationId = 4202;

  final RestNotificationDriver _driver;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;

  @override
  Future<void> scheduleRestNotification(DateTime deadline) {
    final generation = ++_generation;
    return _enqueue(() async {
      if (generation != _generation) return;
      await _driver.schedule(deadline);
    });
  }

  @override
  Future<void> cancelRestNotification() {
    ++_generation;
    return _enqueue(_driver.cancel);
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _tail.then((_) => operation());
    // Keep the queue usable after a platform error; the caller still receives
    // the original error and the controller degrades without blocking a set.
    _tail = result.catchError((Object _) {});
    return result;
  }
}

/// Android implementation. No exact-alarm special access is requested.
/// Inexact alarms can be delayed by Doze or manufacturer battery policies.
class FlutterLocalRestNotificationDriver implements RestNotificationDriver {
  FlutterLocalRestNotificationDriver({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _initialization;

  Future<void> _ensureInitialized() async {
    final pending = _initialization ??= _initialize();
    try {
      await pending;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    tz_data.initializeTimeZones();
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(localTimezone));
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }

  Future<bool> _notificationsAllowed() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    if (await android.areNotificationsEnabled() != true) {
      await android.requestNotificationsPermission();
    }
    return await android.areNotificationsEnabled() == true;
  }

  @override
  Future<void> schedule(DateTime deadline) async {
    await _ensureInitialized();
    if (!await _notificationsAllowed()) return;
    final scheduledDate = tz.TZDateTime.from(deadline, tz.local);
    if (!scheduledDate.isAfter(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      RestNotificationService.notificationId,
      'Rest complete',
      'Your next set is ready.',
      scheduledDate,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'territory_workout_rest',
          'Workout rest timer',
          channelDescription: 'Alerts when a workout rest interval ends.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel() async {
    await _ensureInitialized();
    await _plugin.cancel(RestNotificationService.notificationId);
  }
}
