class KingdomBuilding {
  const KingdomBuilding({
    required this.id,
    required this.name,
    required this.unlockLevel,
  });

  final String id;
  final String name;
  final int unlockLevel;

  bool isUnlockedAt(int level) => level >= unlockLevel;
}

class KingdomState {
  const KingdomState({
    required this.level,
    required this.xp,
    required this.xpToNextLevel,
    required this.coins,
    required this.capturedCells,
    required this.areaHectares,
    required this.buildings,
  });

  final int level;
  final int xp;
  final int xpToNextLevel;
  final int coins;
  final int capturedCells;
  final double areaHectares;
  final List<KingdomBuilding> buildings;

  double get progress {
    if (xpToNextLevel <= 0) return 1.0;
    final value = xp / xpToNextLevel;
    return value.clamp(0.0, 1.0);
  }
}

/// Converts existing territory ownership into a simple kingdom progression
/// layer. It is intentionally deterministic so the same territory always
/// produces the same kingdom state.
class KingdomEngine {
  const KingdomEngine({this.xpPerCell = 100, this.coinsPerCell = 25});

  final int xpPerCell;
  final int coinsPerCell;

  static const List<KingdomBuilding> buildingCatalog = [
    KingdomBuilding(id: 'town_hall', name: 'Town Hall', unlockLevel: 1),
    KingdomBuilding(id: 'resource_hut', name: 'Resource Hut', unlockLevel: 2),
    KingdomBuilding(id: 'training_camp', name: 'Training Camp', unlockLevel: 3),
    KingdomBuilding(id: 'watch_tower', name: 'Watch Tower', unlockLevel: 4),
    KingdomBuilding(id: 'territory_hub', name: 'Territory Hub', unlockLevel: 5),
  ];

  KingdomState fromTerritory({
    required int capturedCells,
    required double areaHectares,
    int activityXp = 0,
  }) {
    final safeCells = capturedCells < 0 ? 0 : capturedCells;
    final safeActivityXp = activityXp < 0 ? 0 : activityXp;
    final totalXp = safeCells * xpPerCell + safeActivityXp;
    final level = _levelForXp(totalXp);
    final xpIntoLevel = _xpAtLevel(level);
    final xpToNextLevel = _xpAtLevel(level + 1);

    return KingdomState(
      level: level,
      xp: totalXp - xpIntoLevel,
      xpToNextLevel: xpToNextLevel - xpIntoLevel,
      coins: safeCells * coinsPerCell,
      capturedCells: safeCells,
      areaHectares: areaHectares < 0 ? 0 : areaHectares,
      buildings: buildingCatalog
          .where((building) => building.isUnlockedAt(level))
          .toList(growable: false),
    );
  }

  int _levelForXp(int xp) {
    var level = 1;
    while (_xpAtLevel(level + 1) <= xp && level < 100) {
      level++;
    }
    return level;
  }

  int _xpAtLevel(int level) {
    if (level <= 1) return 0;
    return 100 * (level - 1) + 50 * (level - 1) * (level - 2) ~/ 2;
  }
}
