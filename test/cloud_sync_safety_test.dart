import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/progress_merge.dart';

void main() {
  group('mergeProgress account isolation', () {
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
  });
}
