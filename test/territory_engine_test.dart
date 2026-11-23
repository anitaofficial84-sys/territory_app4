import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/hex_grid.dart';
import 'package:territory_app/territory_engine.dart';

void main() {
  test('requires two consecutive positions before claiming', () {
    final engine = TerritoryEngine();
    final point = HexGrid.center('0:0')!;
    expect(engine.accept(point).newlyClaimed, isFalse);
    expect(engine.accept(point).newlyClaimed, isTrue);
    expect(engine.ownedCells, contains('0:0'));
  });

  test('revisit does not claim again', () {
    final engine = TerritoryEngine(owned: ['0:0']);
    final result = engine.accept(HexGrid.center('0:0')!);
    expect(result.alreadyOwned, isTrue);
    expect(result.newlyClaimed, isFalse);
  });

  test('changing cells resets candidate hits', () {
    final engine = TerritoryEngine();
    engine.accept(HexGrid.center('0:0')!);
    engine.accept(HexGrid.center('1:0')!);
    expect(engine.accept(HexGrid.center('0:0')!).newlyClaimed, isFalse);
  });

  test('controlled area is positive', () {
    expect(TerritoryEngine.areaHectaresForCell('0:0'), greaterThan(0));
    expect(
      TerritoryEngine(owned: ['0:0']).controlledAreaHectares,
      greaterThan(0),
    );
  });
}
