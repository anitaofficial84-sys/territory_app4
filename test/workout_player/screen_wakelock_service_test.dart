import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/workout_player/screen_wakelock_service.dart';

void main() {
  test('acquire delegates to the platform enable operation', () async {
    var calls = 0;
    final service = ScreenWakelockService(
      enable: () async { calls++; },
      disable: () async {},
    );

    await service.acquire();

    expect(calls, 1);
  });

  test('release delegates to the platform disable operation', () async {
    var calls = 0;
    final service = ScreenWakelockService(
      enable: () async {},
      disable: () async { calls++; },
    );

    await service.release();

    expect(calls, 1);
  });
}
