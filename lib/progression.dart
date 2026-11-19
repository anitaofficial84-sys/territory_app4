class Progression {
  Progression._();

  static int levelForXp(int xp) {
    var level = 1;
    var required = 100;
    var remaining = xp;
    while (remaining >= required) {
      remaining -= required;
      level++;
      required = 100 + (level - 1) * 50;
    }
    return level;
  }

  static int currentLevelXp(int xp) {
    var level = 1;
    var remaining = xp;
    var required = 100;
    while (remaining >= required) {
      remaining -= required;
      level++;
      required = 100 + (level - 1) * 50;
    }
    return remaining;
  }

  static int xpForNextLevel(int xp) {
    final level = levelForXp(xp);
    return 100 + (level - 1) * 50;
  }

  static double progress(int xp) => currentLevelXp(xp) / xpForNextLevel(xp);
  static double territoryAreaKm2(int cells, {double cellAreaM2 = 0.031}) => cells * cellAreaM2;
}
