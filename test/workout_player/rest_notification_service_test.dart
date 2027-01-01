import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/rest_notification_service.dart';

class _FakeDriver implements RestNotificationDriver {
  final events = <String>[];
  final deadlines = <DateTime>[];
  Completer<void>? scheduleGate;

  @override
  Future<void> schedule(DateTime deadline) async {
    events.add('schedule-start');
    deadlines.add(deadline);
    if (scheduleGate != null) await scheduleGate!.future;
    events.add('schedule-end');
  }

  @override
  Future<void> cancel() async {
    events.add('cancel');
  }
}

void main() {
  group('RestNotificationService', () {
    test('a newer rest deadline replaces an older queued request', () async {
      final driver = _FakeDriver();
      final service = RestNotificationService(driver: driver);
      final first = DateTime(2027, 1, 1, 10, 1);
      final second = DateTime(2027, 1, 1, 10, 2);
      final oldRequest = service.scheduleRestNotification(first);
      final newRequest = service.scheduleRestNotification(second);
      await Future.wait([oldRequest, newRequest]);
      expect(driver.deadlines, [second]);
    });

    test('cancel invalidates a schedule that has not started', () async {
      final driver = _FakeDriver();
      final service = RestNotificationService(driver: driver);
      final scheduled = service.scheduleRestNotification(
        DateTime(2027, 1, 1, 10, 1),
      );
      final cancelled = service.cancelRestNotification();
      await Future.wait([scheduled, cancelled]);
      expect(driver.events, ['cancel']);
      expect(driver.deadlines, isEmpty);
    });

    test('cancel waits behind an in-flight schedule and removes it', () async {
      final driver = _FakeDriver()..scheduleGate = Completer<void>();
      final service = RestNotificationService(driver: driver);
      final scheduled = service.scheduleRestNotification(
        DateTime(2027, 1, 1, 10, 1),
      );
      await Future<void>.delayed(Duration.zero);
      expect(driver.events, ['schedule-start']);
      final cancelled = service.cancelRestNotification();
      driver.scheduleGate!.complete();
      await Future.wait([scheduled, cancelled]);
      expect(driver.events, ['schedule-start', 'schedule-end', 'cancel']);
    });

    test('repeated cancellation remains safe', () async {
      final driver = _FakeDriver();
      final service = RestNotificationService(driver: driver);
      await service.cancelRestNotification();
      await service.cancelRestNotification();
      expect(driver.events, ['cancel', 'cancel']);
    });
  });
}
