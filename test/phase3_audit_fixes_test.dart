import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/activity_store.dart';
import 'package:territory_app/pro_engine/engine.dart';
import 'package:territory_app/pro_engine/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ActivityStore pendingDeletes tracks and clears tombstones', () async {
    SharedPreferences.setMockInitialValues({});
    await ActivityStore.addPendingDelete('act_1');
    await ActivityStore.addPendingDelete('act_2');
    expect(await ActivityStore.pendingDeletes(), {'act_1', 'act_2'});

    await ActivityStore.clearPendingDelete('act_1');
    expect(await ActivityStore.pendingDeletes(), {'act_2'});

    await ActivityStore.clear();
    expect(await ActivityStore.pendingDeletes(), isEmpty);
  });

  test('DataQuality.assess counts unique days rather than duplicate workouts', () {
    final today = DateTime(2026, 3, 15);
    final workouts = [
      WorkoutRecord(date: DateTime(2026, 3, 14, 7), type: 'run', durationMin: 30),
      WorkoutRecord(date: DateTime(2026, 3, 14, 18), type: 'run', durationMin: 20),
      WorkoutRecord(date: DateTime(2026, 3, 10, 8), type: 'run', durationMin: 40),
    ];

    final quality = DataQuality.assess(workouts, today);
    expect(quality.sessions28, 2);
    expect(quality.daysSinceLast, 1);
  });
}
