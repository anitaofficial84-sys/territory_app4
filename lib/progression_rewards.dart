import 'progression.dart';

class ProgressionReward {
  ProgressionReward({required this.newLevel, required this.coins});
  final int newLevel;
  final int coins;
}

class TerritoryMilestoneReward {
  TerritoryMilestoneReward({required this.threshold, required this.coins});
  final int threshold;
  final int coins;
}

class ProgressionRewards {
  ProgressionRewards._();

  static const int coinsPerLevelUp = 100;

  static const Map<int, int> territoryMilestones = <int, int>{
    5: 100,
    10: 250,
    25: 750,
    50: 1500,
  };

  static ProgressionReward? levelUpReward(int oldXp, int newXp) {
    final oldLevel = Progression.levelForXp(oldXp);
    final newLevel = Progression.levelForXp(newXp);
    if (newLevel <= oldLevel) return null;
    return ProgressionReward(
      newLevel: newLevel,
      coins: (newLevel - oldLevel) * coinsPerLevelUp,
    );
  }

  static List<TerritoryMilestoneReward> newlyReachedMilestones(
    int ownedCells,
    Set<int> alreadyAwarded,
  ) {
    return territoryMilestones.entries
        .where((entry) =>
            ownedCells >= entry.key && !alreadyAwarded.contains(entry.key))
        .map((entry) => TerritoryMilestoneReward(
              threshold: entry.key,
              coins: entry.value,
            ))
        .toList(growable: false);
  }
}
