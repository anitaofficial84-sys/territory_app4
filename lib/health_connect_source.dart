import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:health/health.dart';

import 'health_sync.dart';

/// Android Health Connect implementation of [HealthDataSource].
class HealthConnectSource implements HealthDataSource {
  final Health _health = Health();
  bool _configured = false;

  static const List<HealthDataType> _types = <HealthDataType>[
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
  ];
  static const List<HealthDataAccess> _access = <HealthDataAccess>[
    HealthDataAccess.READ,
    HealthDataAccess.READ,
  ];

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  @override
  Future<HealthStatus> status() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return HealthStatus.unavailable;
    }
    await _ensureConfigured();
    final sdk = await _health.getHealthConnectSdkStatus();
    if (sdk == HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired) {
      return HealthStatus.needsInstall;
    }
    if (sdk != HealthConnectSdkStatus.sdkAvailable) {
      return HealthStatus.unavailable;
    }
    final granted = await _health.hasPermissions(_types, permissions: _access);
    return granted == true ? HealthStatus.ready : HealthStatus.needsPermission;
  }

  @override
  Future<bool> requestPermission() async {
    await _ensureConfigured();
    return _health.requestAuthorization(_types, permissions: _access);
  }

  @override
  Future<void> openInstall() async {
    await _ensureConfigured();
    await _health.installHealthConnect();
  }

  @override
  Future<List<HealthDaySummary>> fetchDays(DateTime start, DateTime end) async {
    await _ensureConfigured();
    final out = <HealthDaySummary>[];
    var day = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    while (!day.isAfter(last)) {
      final next = DateTime(day.year, day.month, day.day + 1);
      final steps = await _health.getTotalStepsInInterval(day, next) ?? 0;
      final points = await _health.getHealthDataFromTypes(
        types: const <HealthDataType>[HealthDataType.ACTIVE_ENERGY_BURNED],
        startTime: day,
        endTime: next,
      );
      var calories = 0.0;
      for (final p in points) {
        final v = p.value;
        if (v is NumericHealthValue) calories += v.numericValue.toDouble();
      }
      out.add(HealthDaySummary(date: day, steps: steps, activeCalories: calories));
      day = next;
    }
    return out;
  }
}
