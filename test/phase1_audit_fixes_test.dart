import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/gps_engine.dart';
import 'package:territory_app/gps_smoother.dart';
import 'package:territory_app/sync_status.dart';
import 'package:territory_app/workout_player/session_controller.dart';
import 'package:territory_app/workout_player/session_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GpsEngine handles sub-millisecond elapsed time without NaN/Infinity', () {
    final engine = GpsEngine();
    final t0 = DateTime(2026, 1, 1, 10, 0, 0);
    engine.process(GpsSample(
      position: const LatLng(28.6139, 77.2090),
      accuracyM: 5,
      timestamp: t0,
    ));

    // 500 microseconds later at the exact same position (0m / 0ms used to yield NaN)
    final r = engine.process(GpsSample(
      position: const LatLng(28.6139, 77.2090),
      accuracyM: 5,
      timestamp: t0.add(const Duration(microseconds: 500)),
    ));

    expect(engine.distanceM.isFinite, isTrue);
    expect(r.distanceM.isFinite, isTrue);
    expect(r.decision, isNot(GpsSampleDecision.rejectedSpeed));
  });

  test('GpsSmoother ignores non-finite inputs and non-positive accuracy', () {
    final smoother = GpsSmoother();
    final t0 = DateTime(2026, 1, 1, 10, 0, 0);

    final first = smoother.update(28.6139, 77.2090, 0.0, t0);
    expect(first.$1.isFinite, isTrue);
    expect(first.$2.isFinite, isTrue);

    final bad = smoother.update(double.nan, double.infinity, double.nan, t0);
    expect(bad.$1, closeTo(28.6139, 1e-6));
    expect(bad.$2, closeTo(77.2090, 1e-6));

    final next = smoother.update(28.6140, 77.2091, 4.0, t0.add(const Duration(seconds: 1)));
    expect(next.$1.isFinite, isTrue);
    expect(next.$2.isFinite, isTrue);
  });

  test('WorkoutSessionController ignores notifyListeners after dispose', () async {
    final controller = WorkoutSessionController();
    controller.startSession([
      const SessionExercise(
        exerciseId: 'ex1',
        displayName: 'Push-up',
        plannedSets: 1,
        targetReps: 10,
        restBetweenSets: Duration(seconds: 30),
        restBetweenExercises: Duration(seconds: 30),
      ),
    ]);

    controller.dispose();
    expect(controller.isDisposed, isTrue);
    expect(() => controller.notifyListeners(), returnsNormally);
    await expectLater(controller.safeExitFromError(), completes);
  });

  test('SyncTracker.reset clears cached states and lastError', () async {
    SharedPreferences.setMockInitialValues({});
    await SyncTracker.markFailed('act_1', 'network error');
    expect(SyncTracker.stateOf('act_1'), SyncState.needsAttention);
    expect(SyncTracker.lastError, isNotNull);

    SyncTracker.reset();
    expect(SyncTracker.stateOf('act_1'), isNull);
    expect(SyncTracker.lastError, isNull);
    expect(SyncTracker.hasUnsynced, isFalse);
  });
}
