import 'package:flutter_test/flutter_test.dart';

import '../lib/kingdom_engine.dart';

void main() {
  const engine = KingdomEngine();

  test('empty territory starts at kingdom level 1', () {
    final state = engine.fromTerritory(capturedCells: 0, areaHectares: 0);

    expect(state.level, 1);
    expect(state.coins, 0);
    expect(state.capturedCells, 0);
    expect(state.buildings.map((b) => b.id), contains('town_hall'));
  });

  test('captured territory produces deterministic kingdom progress', () {
    final state = engine.fromTerritory(
      capturedCells: 3,
      areaHectares: 0.093,
    );

    expect(state.capturedCells, 3);
    expect(state.xp, 300);
    expect(state.coins, 75);
    expect(state.level, 2);
    expect(state.areaHectares, closeTo(0.093, 0.000001));
    expect(state.buildings.map((b) => b.id), contains('resource_hut'));
  });

  test('activity XP can advance the kingdom without new cells', () {
    final state = engine.fromTerritory(
      capturedCells: 1,
      areaHectares: 0.031,
      activityXp: 100,
    );

    expect(state.level, 2);
    expect(state.coins, 25);
  });

  test('negative inputs are clamped safely', () {
    final state = engine.fromTerritory(
      capturedCells: -4,
      areaHectares: -2,
      activityXp: -100,
    );

    expect(state.capturedCells, 0);
    expect(state.areaHectares, 0);
    expect(state.coins, 0);
    expect(state.xp, 0);
  });
}
