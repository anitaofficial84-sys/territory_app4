import 'package:latlong2/latlong.dart';
import 'hex_grid.dart';

class TerritoryCaptureResult {
  final String cell;
  final bool newlyClaimed;
  final bool alreadyOwned;
  final int consecutiveHits;
  const TerritoryCaptureResult({
    required this.cell,
    required this.newlyClaimed,
    required this.alreadyOwned,
    required this.consecutiveHits,
  });
}

class TerritoryEngine {
  static const int requiredConsecutiveHits = 2;
  final Set<String> ownedCells;
  String? _candidate;
  int _candidateHits = 0;

  TerritoryEngine({Iterable<String> owned = const []})
      : ownedCells = {...owned};

  void resetCandidate() {
    _candidate = null;
    _candidateHits = 0;
  }

  TerritoryCaptureResult accept(LatLng position) {
    final cell = HexGrid.keyFor(position);
    if (ownedCells.contains(cell)) {
      resetCandidate();
      return TerritoryCaptureResult(
        cell: cell, newlyClaimed: false, alreadyOwned: true, consecutiveHits: 0);
    }
    if (_candidate == cell) {
      _candidateHits++;
    } else {
      _candidate = cell;
      _candidateHits = 1;
    }
    if (_candidateHits >= requiredConsecutiveHits) {
      ownedCells.add(cell);
      final hits = _candidateHits;
      resetCandidate();
      return TerritoryCaptureResult(
        cell: cell, newlyClaimed: true, alreadyOwned: false, consecutiveHits: hits);
    }
    return TerritoryCaptureResult(
      cell: cell, newlyClaimed: false, alreadyOwned: false,
      consecutiveHits: _candidateHits);
  }

  static double areaHectaresForCell(String cell) {
    final center = HexGrid.center(cell);
    if (center == null) return 0;
    const planarHexArea =
        3 * 1.7320508075688772 / 2 * HexGrid.edge * HexGrid.edge;
    final scale = _cosDegrees(center.latitude);
    return planarHexArea * scale * scale / 10000;
  }

  double get controlledAreaHectares =>
      ownedCells.fold<double>(0, (sum, cell) => sum + areaHectaresForCell(cell));

  static double _cosDegrees(double degrees) {
    final r = degrees * 3.141592653589793 / 180;
    final r2 = r * r;
    return 1 - r2 / 2 + r2 * r2 / 24 - r2 * r2 * r2 / 720;
  }
}
