import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'hex_grid.dart';

/// Result of processing one accepted GPS position for territory capture.
class TerritoryCaptureResult {
  const TerritoryCaptureResult({
    required this.cellKey,
    required this.newlyClaimed,
    required this.confirmations,
    required this.remainingConfirmations,
    required this.coinsEarned,
    required this.xpEarned,
  });

  final String cellKey;
  final bool newlyClaimed;
  final int confirmations;
  final int remainingConfirmations;
  final int coinsEarned;
  final int xpEarned;
}


/// Immutable local record of a successfully claimed territory cell.
class TerritoryCaptureRecord {
  const TerritoryCaptureRecord({required this.cellKey, required this.capturedAt});

  final String cellKey;
  final DateTime capturedAt;

  Map<String, Object> toJson() => <String, Object>{
        'cellKey': cellKey,
        'capturedAt': capturedAt.toUtc().toIso8601String(),
      };

  static TerritoryCaptureRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    final key = value['cellKey'];
    final time = value['capturedAt'];
    if (key is! String || key.isEmpty || time is! String) return null;
    final parsed = DateTime.tryParse(time);
    if (parsed == null) return null;
    return TerritoryCaptureRecord(cellKey: key, capturedAt: parsed.toUtc());
  }
}

/// Local territory ownership and capture rules.
///
/// A cell is only claimed after two consecutive accepted GPS positions map to
/// the same unowned cell. Re-visiting an owned cell never awards it again.
class TerritoryEngine {
  TerritoryEngine({this.requiredConfirmations = 2})
      : assert(requiredConfirmations >= 1);

  final int requiredConfirmations;
  final Set<String> claimedCells = <String>{};

  String? _candidateCell;
  int _candidateConfirmations = 0;
  DateTime? _candidateAt;

  static const Duration confirmationWindow = Duration(seconds: 5);

  void resetCandidate() {
    _candidateCell = null;
    _candidateConfirmations = 0;
    _candidateAt = null;
  }

  TerritoryCaptureResult capture(LatLng position) => captureAt(position, DateTime.now());

  TerritoryCaptureResult captureAt(LatLng position, DateTime timestamp) {
    final key = HexGrid.keyFor(position);

    if (claimedCells.contains(key)) {
      resetCandidate();
      return TerritoryCaptureResult(
        cellKey: key,
        newlyClaimed: false,
        confirmations: 0,
        remainingConfirmations: requiredConfirmations,
        coinsEarned: 0,
        xpEarned: 0,
      );
    }

    if (_candidateCell == key &&
        _candidateAt != null &&
        timestamp.difference(_candidateAt!).abs() <= confirmationWindow) {
      _candidateConfirmations++;
    } else {
      _candidateCell = key;
      _candidateConfirmations = 1;
    }
    _candidateAt = timestamp;

    if (_candidateConfirmations < requiredConfirmations) {
      return TerritoryCaptureResult(
        cellKey: key,
        newlyClaimed: false,
        confirmations: _candidateConfirmations,
        remainingConfirmations: requiredConfirmations - _candidateConfirmations,
        coinsEarned: 0,
        xpEarned: 0,
      );
    }

    claimedCells.add(key);
    final confirmations = _candidateConfirmations;
    resetCandidate();
    return TerritoryCaptureResult(
      cellKey: key,
      newlyClaimed: true,
      confirmations: confirmations,
      remainingConfirmations: 0,
      coinsEarned: 25,
      xpEarned: 50,
    );
  }

  /// Approximate ground area of one hex, accounting for Mercator scale.
  double cellAreaSquareMeters(String key) {
    final center = HexGrid.center(key);
    if (center == null) return 0;
    final scale = math.cos(center.latitude * math.pi / 180);
    final groundEdge = HexGrid.edge * scale;
    return (3 * math.sqrt(3) / 2) * groundEdge * groundEdge;
  }

  /// Sum of the approximate ground areas of all currently owned cells.
  double get areaSquareMeters => claimedCells.fold<double>(
        0.0,
        (total, key) => total + cellAreaSquareMeters(key),
      );

  double get areaHectares => areaSquareMeters / 10000;
}
