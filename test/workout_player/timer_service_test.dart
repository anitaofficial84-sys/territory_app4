import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/timer_service.dart';

class _SpyController extends WorkoutSessionController {
  int tickCount = 0;

  @override
  void tick() {
    tickCount++;
  }
}

void main() {
  group('TimerService', () {
    test('T1: invokes controller.tick at the configured interval', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.start();
        async.elapse(const Duration(milliseconds: 750));

        expect(controller.tickCount, 3);
        service.dispose();
        controller.dispose();
      });
    });

    test('T2: stop prevents subsequent ticks', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.start();
        async.elapse(const Duration(milliseconds: 500));
        expect(controller.tickCount, 2);

        service.stop();
        async.elapse(const Duration(seconds: 1));

        expect(controller.tickCount, 2);
        expect(service.isRunning, isFalse);
        service.dispose();
        controller.dispose();
      });
    });

    test('T3: repeated start creates only one periodic timer', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.start();
        service.start();
        async.elapse(const Duration(milliseconds: 500));

        expect(controller.tickCount, 2);
        service.dispose();
        controller.dispose();
      });
    });

    test('T4: repeated stop is harmless', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.start();
        service.stop();
        service.stop();
        async.elapse(const Duration(seconds: 1));

        expect(controller.tickCount, 0);
        expect(service.isRunning, isFalse);
        service.dispose();
        controller.dispose();
      });
    });

    test('T5: dispose stops an active timer permanently', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.start();
        async.elapse(const Duration(milliseconds: 250));
        expect(controller.tickCount, 1);

        service.dispose();
        async.elapse(const Duration(seconds: 1));

        expect(controller.tickCount, 1);
        expect(service.isRunning, isFalse);
        controller.dispose();
      });
    });

    test('T6: start after dispose is a no-op', () {
      fakeAsync((async) {
        final controller = _SpyController();
        final service = TimerService(controller: controller);

        service.dispose();
        service.start();
        async.elapse(const Duration(seconds: 1));

        expect(controller.tickCount, 0);
        expect(service.isRunning, isFalse);
        controller.dispose();
      });
    });

    test('T7: zero tickMs is rejected by an assertion', () {
      final controller = _SpyController();

      expect(
        () => TimerService(controller: controller, tickMs: 0),
        throwsA(isA<AssertionError>()),
      );

      controller.dispose();
    });
  });
}
