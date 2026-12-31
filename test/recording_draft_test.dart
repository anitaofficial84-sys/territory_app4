import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/activity_model.dart';
import 'package:territory_app/recording_draft.dart';

Activity _activity(int points, {String id = 'a1'}) => Activity(
      id: id,
      sport: 'Run',
      started: DateTime.utc(2026, 12, 4, 6),
      ended: DateTime.utc(2026, 12, 4, 6, 10),
      distanceKm: 1.5,
      elapsedSeconds: 600,
      movingSeconds: 580,
      elevationGainM: 4,
      maxSpeedKmh: 14,
      newCells: 0,
      points: [
        for (var i = 0; i < points; i++)
          ActivityPoint(
            lat: 28.0 + i * 0.0001,
            lng: 77.0,
            time: DateTime.utc(2026, 12, 4, 6, 0, i),
            accuracy: 5,
            altitude: 200,
          ),
      ],
    );

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('recording_draft_test');
    RecordingDraft.debugDir = dir;
    RecordingDraft.uidProvider = () => 'user-a';
  });

  tearDown(() async {
    await RecordingDraft.clear(ownerId: 'user-a');
    await RecordingDraft.clear(ownerId: 'user-b');
    RecordingDraft.debugDir = null;
    RecordingDraft.uidProvider = () => null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('a saved draft is loaded back with its route', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(5));
    final back = await RecordingDraft.load();
    expect(back, isNotNull);
    expect(back!.distanceKm, 1.5);
    expect(back.points.length, 5);
  });

  test('clear removes the current account draft and later saves are ignored', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(5));
    await RecordingDraft.clear();
    expect(await RecordingDraft.load(), isNull);
    await RecordingDraft.save(_activity(5));
    expect(await RecordingDraft.load(), isNull);
  });

  test('a draft from another account is not offered', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(5));
    RecordingDraft.uidProvider = () => 'user-b';
    expect(await RecordingDraft.load(), isNull);
  });

  test('a draft with fewer than two points is not offered', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(1));
    expect(await RecordingDraft.load(), isNull);
  });

  test('switching accounts preserves each account recording draft', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(5, id: 'draft-a'));

    RecordingDraft.uidProvider = () => 'user-b';
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(6, id: 'draft-b'));
    expect((await RecordingDraft.load())?.id, 'draft-b');

    RecordingDraft.uidProvider = () => 'user-a';
    expect((await RecordingDraft.load())?.id, 'draft-a');
  });

  test('clearing one account does not delete another account draft', () async {
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(5, id: 'draft-a'));

    RecordingDraft.uidProvider = () => 'user-b';
    RecordingDraft.begin();
    await RecordingDraft.save(_activity(6, id: 'draft-b'));

    await RecordingDraft.clear(ownerId: 'user-a');

    expect((await RecordingDraft.load())?.id, 'draft-b');
    RecordingDraft.uidProvider = () => 'user-a';
    expect(await RecordingDraft.load(), isNull);
  });
}
