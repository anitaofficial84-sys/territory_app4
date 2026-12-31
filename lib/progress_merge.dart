/// A merged progress snapshot. Used inside a Firestore transaction so two
/// devices merge against the latest server value instead of racing full writes.
class ProgressSnapshot {
  const ProgressSnapshot({
    required this.cells,
    required this.coins,
    required this.xp,
    required this.carry,
  });

  final Set<String> cells;
  final int coins;
  final int xp;
  final double carry;
}

ProgressSnapshot mergeProgress({
  required Iterable<String> cloudCells,
  required int cloudCoins,
  required int cloudXp,
  required double cloudCarry,
  required Iterable<String> localCells,
  required int localCoins,
  required int localXp,
  required double localCarry,
  required bool switched,
}) {
  final safeLocalCells = switched ? const <String>[] : localCells;
  final safeLocalCoins = switched ? 0 : localCoins;
  final safeLocalXp = switched ? 0 : localXp;
  final safeLocalCarry = switched ? 0.0 : localCarry;
  return ProgressSnapshot(
    cells: {...cloudCells, ...safeLocalCells},
    coins: cloudCoins >= safeLocalCoins ? cloudCoins : safeLocalCoins,
    xp: cloudXp >= safeLocalXp ? cloudXp : safeLocalXp,
    carry: cloudCarry >= safeLocalCarry ? cloudCarry : safeLocalCarry,
  );
}
