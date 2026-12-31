import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/progress_merge.dart';

void main() {
  test('same-account progress is unioned and counters never decrease', () {
    final merged = mergeProgress(
      cloudCells: ['a', 'b'], cloudCoins: 20, cloudXp: 30, cloudCarry: 4.5,
      localCells: ['b', 'c'], localCoins: 15, localXp: 45, localCarry: 6.0,
      switched: false,
    );
    expect(merged.cells, {'a', 'b', 'c'});
    expect(merged.coins, 20);
    expect(merged.xp, 45);
    expect(merged.carry, 6.0);
  });

  test('account switch ignores all previous-account local progress', () {
    final merged = mergeProgress(
      cloudCells: ['new-account-cell'], cloudCoins: 2, cloudXp: 3, cloudCarry: 1.0,
      localCells: ['old-account-cell'], localCoins: 999, localXp: 999,
      localCarry: 999.0, switched: true,
    );
    expect(merged.cells, {'new-account-cell'});
    expect(merged.coins, 2);
    expect(merged.xp, 3);
    expect(merged.carry, 1.0);
  });

  test('sequential device commits preserve both devices updates', () {
    final deviceA = mergeProgress(
      cloudCells: [], cloudCoins: 0, cloudXp: 0, cloudCarry: 0,
      localCells: ['a'], localCoins: 5, localXp: 8, localCarry: 2,
      switched: false,
    );
    final deviceB = mergeProgress(
      cloudCells: deviceA.cells, cloudCoins: deviceA.coins,
      cloudXp: deviceA.xp, cloudCarry: deviceA.carry,
      localCells: ['b'], localCoins: 7, localXp: 6, localCarry: 3,
      switched: false,
    );
    expect(deviceB.cells, {'a', 'b'});
    expect(deviceB.coins, 7);
    expect(deviceB.xp, 8);
    expect(deviceB.carry, 3.0);
  });
}
