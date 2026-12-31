class MergedProgress {
  const MergedProgress({
    required this.cells,
    required this.coins,
    required this.xp,
    required this.carryMeters,
  });

  final Set<String> cells;
  final int coins;
  final int xp;
  final double carryMeters;
}

MergedProgress mergeProgress({
  required Set<String> cloudCells,
  required int cloudCoins,
  required int cloudXp,
  required double cloudCarryMeters,
  required Set<String> localCells,
  required int localCoins,
  required int localXp,
  required double localCarryMeters,
  required bool includeLocal,
}) {
  final cells = <String>{...cloudCells, if (includeLocal) ...localCells};
  return MergedProgress(
    cells: cells,
    coins: cloudCoins > (includeLocal ? localCoins : 0)
        ? cloudCoins
        : (includeLocal ? localCoins : 0),
    xp: cloudXp > (includeLocal ? localXp : 0)
        ? cloudXp
        : (includeLocal ? localXp : 0),
    carryMeters: cloudCarryMeters > (includeLocal ? localCarryMeters : 0.0)
        ? cloudCarryMeters
        : (includeLocal ? localCarryMeters : 0.0),
  );
}
