import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/territory_engine.dart';
import 'package:territory_app/progression_rewards.dart';

void main() {
  group('TerritoryCaptureRecord', () {
    test('round trips a capture timestamp in UTC', () {
      final record = TerritoryCaptureRecord(
        cellKey: '12:-4',
        capturedAt: DateTime.utc(2026, 11, 19, 10, 30),
      );
      final restored = TerritoryCaptureRecord.fromJson(record.toJson());
      expect(restored?.cellKey, '12:-4');
      expect(restored?.capturedAt, DateTime.utc(2026, 11, 19, 10, 30));
    });

    test('ignores malformed capture history records', () {
      expect(TerritoryCaptureRecord.fromJson('bad'), isNull);
      expect(TerritoryCaptureRecord.fromJson({'cellKey': '', 'capturedAt': 'bad'}), isNull);
    });
  });

  group('Progression rewards', () {
    test('awards coins only when a new kingdom level is crossed', () {
      expect(ProgressionRewards.levelUpReward(0, 99), isNull);
      final reward = ProgressionRewards.levelUpReward(99, 100);
      expect(reward?.newLevel, 2);
      expect(reward?.coins, 100);
      final multi = ProgressionRewards.levelUpReward(0, 300);
      expect(multi?.newLevel, 3);
      expect(multi?.coins, 200);
    });

    test('awards each territory milestone only once', () {
      final first = ProgressionRewards.newlyReachedMilestones(10, <int>{});
      expect(first.map((reward) => reward.threshold), containsAll(<int>[5, 10]));
      expect(first.fold<int>(0, (sum, reward) => sum + reward.coins), 350);

      final later = ProgressionRewards.newlyReachedMilestones(
        25,
        <int>{5, 10},
      );
      expect(later.map((reward) => reward.threshold), contains(25));
      expect(later.map((reward) => reward.threshold), isNot(contains(5)));
      expect(later.fold<int>(0, (sum, reward) => sum + reward.coins), 750);
    });
  });

  group('TerritoryEngine capture', () {
    test('requires two accepted positions before claiming a new cell', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      final first = engine.capture(point);
      expect(first.newlyClaimed, isFalse);
      expect(first.confirmations, 1);
      expect(engine.claimedCells, isEmpty);
      final second = engine.capture(point);
      expect(second.newlyClaimed, isTrue);
      expect(second.confirmations, 2);
      expect(engine.claimedCells, contains(first.cellKey));
    });

    test('revisiting an owned cell does not claim it twice', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      engine.capture(point);
      final captured = engine.capture(point);
      final revisit = engine.capture(point);
      expect(captured.newlyClaimed, isTrue);
      expect(revisit.newlyClaimed, isFalse);
      expect(engine.claimedCells, hasLength(1));
    });

    test('changing cells restarts confirmation for the new candidate', () {
      final engine = TerritoryEngine();
      const firstPoint = LatLng(29.1492, 75.7217);
      const otherCellPoint = LatLng(29.1510, 75.7240);
      final first = engine.capture(firstPoint);
      final second = engine.capture(otherCellPoint);
      expect(first.newlyClaimed, isFalse);
      expect(second.newlyClaimed, isFalse);
      expect(second.confirmations, 1);
    });

    test('resetCandidate clears an incomplete capture', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      engine.capture(point);
      engine.resetCandidate();
      final next = engine.capture(point);
      expect(next.newlyClaimed, isFalse);
      expect(next.confirmations, 1);
    });
  });

  group('TerritoryEngine area', () {
    test('owned cell area is positive and invalid keys have zero area', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      final key = engine.capture(point).cellKey;
      expect(engine.cellAreaSquareMeters(key), greaterThan(0));
      expect(engine.cellAreaSquareMeters('bad'), 0);
      expect(engine.areaSquareMeters, 0);
      engine.capture(point);
      expect(engine.areaSquareMeters, greaterThan(0));
      expect(engine.areaHectares, greaterThan(0));
    });

    test('ground cell area decreases at higher latitude', () {
      final engine = TerritoryEngine();
      final equatorKey = engine.capture(const LatLng(0, 0)).cellKey;
      final highLatitudeKey = engine.capture(const LatLng(60, 0)).cellKey;
      expect(engine.cellAreaSquareMeters(equatorKey),
          greaterThan(engine.cellAreaSquareMeters(highLatitudeKey)));
    });


    test('stale confirmation expires after five seconds', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      final t0 = DateTime(2026, 11, 20, 10, 0, 0);
      final first = engine.captureAt(point, t0);
      final stale = engine.captureAt(point, t0.add(const Duration(seconds: 6)));
      expect(first.confirmations, 1);
      expect(first.remainingConfirmations, 1);
      expect(stale.newlyClaimed, isFalse);
      expect(stale.confirmations, 1);
      expect(stale.remainingConfirmations, 1);
    });
  });

  group('TerritoryEngine rewards', () {
    test('successful capture awards 25 coins and 50 XP only once', () {
      final engine = TerritoryEngine();
      const point = LatLng(29.1492, 75.7217);
      final first = engine.capture(point);
      final second = engine.capture(point);
      final revisit = engine.capture(point);
      expect(first.coinsEarned, 0);
      expect(first.xpEarned, 0);
      expect(second.newlyClaimed, isTrue);
      expect(second.coinsEarned, 25);
      expect(second.xpEarned, 50);
      expect(revisit.newlyClaimed, isFalse);
      expect(revisit.coinsEarned, 0);
      expect(revisit.xpEarned, 0);
    });
  });
}
