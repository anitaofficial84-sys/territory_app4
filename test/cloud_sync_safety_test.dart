import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/account_deletion_guard.dart';
import 'package:territory_app/progress_merge.dart';

void main() {
  group('cloud deletion guard', () {
    test('does not call Firebase Auth deletion when cloud cleanup fails', () async {
      var authDeleteCalled = false;

      await expectLater(
        deleteCloudThenAuth(
          deleteCloudData: () async => throw StateError('offline'),
          deleteAuthAccount: () async {
            authDeleteCalled = true;
          },
        ),
        throwsA(isA<CloudDeletionFailure>()),
      );

      expect(authDeleteCalled, isFalse);
    });

    test('calls Firebase Auth deletion only after cloud cleanup succeeds', () async {
      final order = <String>[];

      await deleteCloudThenAuth(
        deleteCloudData: () async => order.add('cloud'),
        deleteAuthAccount: () async => order.add('auth'),
      );

      expect(order, ['cloud', 'auth']);
    });
  });

  group('mergeProgress account isolation and concurrent updates', () {
    test('account switch ignores all previous-owner local progress', () {
      final result = mergeProgress(
        cloudCells: {'cloud-cell'},
        cloudCoins: 12,
        cloudXp: 34,
        cloudCarryMeters: 56,
        localCells: {'old-owner-cell'},
        localCoins: 999,
        localXp: 888,
        localCarryMeters: 777,
        includeLocal: false,
      );

      expect(result.cells, {'cloud-cell'});
      expect(result.coins, 12);
      expect(result.xp, 34);
      expect(result.carryMeters, 56);
    });

    test('same-owner sync unions cells and keeps the larger counters', () {
      final result = mergeProgress(
        cloudCells: {'a', 'b'},
        cloudCoins: 10,
        cloudXp: 20,
        cloudCarryMeters: 30,
        localCells: {'b', 'c'},
        localCoins: 15,
        localXp: 18,
        localCarryMeters: 35,
        includeLocal: true,
      );

      expect(result.cells, {'a', 'b', 'c'});
      expect(result.coins, 15);
      expect(result.xp, 20);
      expect(result.carryMeters, 35);
    });

    test('two device updates preserve the union regardless of merge order', () {
      final deviceA = mergeProgress(
        cloudCells: {},
        cloudCoins: 0,
        cloudXp: 0,
        cloudCarryMeters: 0,
        localCells: {'a-cell'},
        localCoins: 40,
        localXp: 100,
        localCarryMeters: 120,
        includeLocal: true,
      );
      final deviceB = mergeProgress(
        cloudCells: {},
        cloudCoins: 0,
        cloudXp: 0,
        cloudCarryMeters: 0,
        localCells: {'b-cell'},
        localCoins: 55,
        localXp: 80,
        localCarryMeters: 150,
        includeLocal: true,
      );

      final aThenB = mergeProgress(
        cloudCells: deviceA.cells,
        cloudCoins: deviceA.coins,
        cloudXp: deviceA.xp,
        cloudCarryMeters: deviceA.carryMeters,
        localCells: deviceB.cells,
        localCoins: deviceB.coins,
        localXp: deviceB.xp,
        localCarryMeters: deviceB.carryMeters,
        includeLocal: true,
      );
      final bThenA = mergeProgress(
        cloudCells: deviceB.cells,
        cloudCoins: deviceB.coins,
        cloudXp: deviceB.xp,
        cloudCarryMeters: deviceB.carryMeters,
        localCells: deviceA.cells,
        localCoins: deviceA.coins,
        localXp: deviceA.xp,
        localCarryMeters: deviceA.carryMeters,
        includeLocal: true,
      );

      expect(aThenB.cells, {'a-cell', 'b-cell'});
      expect(bThenA.cells, {'a-cell', 'b-cell'});
      expect(aThenB.coins, 55);
      expect(bThenA.coins, 55);
      expect(aThenB.xp, 100);
      expect(bThenA.xp, 100);
      expect(aThenB.carryMeters, 150);
      expect(bThenA.carryMeters, 150);
    });
  });
}
