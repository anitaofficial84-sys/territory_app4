import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:health/health.dart';

import 'health_sync.dart';
import 'pro_engine/resting_hr.dart';

/// Android Health Connect implementation of [HealthDataSource].
class HealthConnectSource implements HealthDataSource, RestingHeartRateSource {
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

  static const List<HealthDataType> _hrTypes = <HealthDataType>[
    HealthDataType.RESTING_HEART_RATE,
  ];
  static const List<HealthDataAccess> _hrAccess = <HealthDataAccess>[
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
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    await _ensureConfigured();
    return _health.requestAuthorization(_types, permissions: _access);
  }

  @override
  Future<void> openInstall() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await _ensureConfigured();
    await _health.installHealthConnect();
  }

  @override
  Future<bool> hasRestingHrPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    await _ensureConfigured();
    final granted = await _health.hasPermissions(_hrTypes, permissions: _hrAccess);
    return granted == true;
  }

  @override
  Future<bool> requestRestingHrPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    await _ensureConfigured();
    return _health.requestAuthorization(_hrTypes, permissions: _hrAccess);
  }

  @override
  Future<List<RestingHrSample>> fetchRestingHr(DateTime start, DateTime end) async {
    if (defaultTargetPlatform != TargetPlatform.android) return const [];
    await _ensureConfigured();
    final points = await _health.getHealthDataFromTypes(
      types: _hrTypes,
      startTime: DateTime(start.year, start.month, start.day),
      endTime: DateTime(end.year, end.month, end.day + 1),
    );
    final byDay = <DateTime, double>{};
    for (final p in points) {
      final v = p.value;
      if (v is NumericHealthValue) {
        final day = DateTime(p.dateFrom.year, p.dateFrom.month, p.dateFrom.day);
        byDay[day] = v.numericValue.toDouble();
      }
    }
    return [
      for (final e in byDay.entries) RestingHrSample(date: e.key, bpm: e.value),
    ];
  }

  @override
  Future<List<HealthDaySummary>> fetchDays(DateTime start, DateTime end) async {
    if (defaultTargetPlatform != TargetPlatform.android) return const [];
    await _ensureConfigured();
    final out = <HealthDaySummary>[];
    var day = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    while (!day.isAfter(last)) {
      final next = DateTime(day.year, day.month, day.day + 1);
      try {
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
      } catch (_) {}
      day = next;
    }
    return out;
  }
}
