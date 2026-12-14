/// Oxygen saturation (SpO2) and blood pressure readings from the phone's health platform,
/// plus the plain-language range check shown on the Insights screen.
///
/// Nothing here is stored: readings are read from Health Connect when Insights opens and kept in
/// memory. The ranges are general adult reference ranges to prompt a second look, not a diagnosis.
library;

enum VitalFlag { normal, watch, seeDoctor }

class SpO2Reading {
  const SpO2Reading({required this.time, required this.percent});

  final DateTime time;
  final double percent;
}

class BloodPressureReading {
  const BloodPressureReading({
    required this.time,
    required this.systolic,
    required this.diastolic,
  });

  final DateTime time;
  final int systolic;
  final int diastolic;
}

/// Optional capability of a health data source (Health Connect implements it).
abstract interface class VitalsSource {
  Future<bool> hasSpO2Permission();
  Future<bool> hasBloodPressurePermission();

  /// Asks for oxygen and blood pressure access. The user may grant only one of the two.
  Future<bool> requestVitalsPermission();
  Future<List<SpO2Reading>> fetchSpO2(DateTime start, DateTime end);
  Future<List<BloodPressureReading>> fetchBloodPressure(DateTime start, DateTime end);
}

class VitalsRules {
  const VitalsRules._();

  /// Android reports SpO2 as 0-100, some platforms as a 0-1 fraction.
  static double normaliseSpO2(double raw) => raw > 0 && raw <= 1.0 ? raw * 100 : raw;

  static bool isPlausibleSpO2(double percent) =>
      percent.isFinite && percent >= 50 && percent <= 100;

  static bool isPlausibleBloodPressure(int systolic, int diastolic) =>
      systolic >= 60 && systolic <= 260 && diastolic >= 30 && diastolic <= 150 && systolic > diastolic;

  static VitalFlag spo2Flag(double percent) {
    if (percent >= 95) return VitalFlag.normal;
    if (percent >= 90) return VitalFlag.watch;
    return VitalFlag.seeDoctor;
  }

  static String spo2Note(double percent) {
    switch (spo2Flag(percent)) {
      case VitalFlag.normal:
        return 'Normal range';
      case VitalFlag.watch:
        return 'A little low. Keep an eye on it.';
      case VitalFlag.seeDoctor:
        return 'Low. Worth checking with a doctor. If you struggle to breathe, get urgent help.';
    }
  }

  static VitalFlag bloodPressureFlag(int systolic, int diastolic) {
    if (systolic >= 140 || diastolic >= 90) return VitalFlag.seeDoctor;
    if (systolic < 90 || diastolic < 60) return VitalFlag.watch;
    if (systolic >= 120 || diastolic >= 80) return VitalFlag.watch;
    return VitalFlag.normal;
  }

  static String bloodPressureNote(int systolic, int diastolic) {
    if (systolic >= 180 || diastolic >= 120) {
      return 'Very high. If you have chest pain, breathlessness or a severe headache, get urgent medical help.';
    }
    if (systolic >= 140 || diastolic >= 90) return 'High. Worth checking with a doctor.';
    if (systolic < 90 || diastolic < 60) return 'On the low side. Keep an eye on it.';
    if (systolic >= 120 || diastolic >= 80) return 'Slightly raised. Keep an eye on it.';
    return 'Normal range';
  }

  /// Pairs systolic and diastolic values that carry the same timestamp (one cuff measurement).
  /// Values without a partner, and implausible pairs, are dropped.
  static List<BloodPressureReading> pairBloodPressure(
    Iterable<(DateTime, double)> systolic,
    Iterable<(DateTime, double)> diastolic,
  ) {
    final dia = <int, double>{
      for (final d in diastolic)
        if (d.$2.isFinite) d.$1.millisecondsSinceEpoch: d.$2,
    };
    final out = <BloodPressureReading>[];
    for (final s in systolic) {
      if (!s.$2.isFinite) continue;
      final d = dia[s.$1.millisecondsSinceEpoch];
      if (d == null) continue;
      final sys = s.$2.round();
      final dias = d.round();
      if (!isPlausibleBloodPressure(sys, dias)) continue;
      out.add(BloodPressureReading(time: s.$1, systolic: sys, diastolic: dias));
    }
    return out;
  }
}

class VitalsSnapshot {
  const VitalsSnapshot({
    this.spo2Permitted = false,
    this.bloodPressurePermitted = false,
    this.spo2 = const <SpO2Reading>[],
    this.bloodPressure = const <BloodPressureReading>[],
  });

  static const VitalsSnapshot empty = VitalsSnapshot();

  final bool spo2Permitted;
  final bool bloodPressurePermitted;

  /// Oldest first.
  final List<SpO2Reading> spo2;
  final List<BloodPressureReading> bloodPressure;

  bool get permitted => spo2Permitted || bloodPressurePermitted;
  bool get fullyPermitted => spo2Permitted && bloodPressurePermitted;
  SpO2Reading? get latestSpO2 => spo2.isEmpty ? null : spo2.last;
  BloodPressureReading? get latestBloodPressure => bloodPressure.isEmpty ? null : bloodPressure.last;
}

class VitalsSync {
  const VitalsSync._();

  /// Best effort: never throws, so it can never break the main health sync. Asks for the extra
  /// permissions only when [askPermission] is true, and only reads what was actually granted.
  static Future<VitalsSnapshot> load(
    Object source, {
    bool askPermission = false,
    int days = 14,
    DateTime? now,
  }) async {
    if (source is! VitalsSource) return VitalsSnapshot.empty;
    var spo2Ok = false;
    var bpOk = false;
    final spo2 = <SpO2Reading>[];
    final bp = <BloodPressureReading>[];
    try {
      spo2Ok = await source.hasSpO2Permission();
      bpOk = await source.hasBloodPressurePermission();
      if (askPermission && !(spo2Ok && bpOk)) {
        await source.requestVitalsPermission();
        spo2Ok = await source.hasSpO2Permission();
        bpOk = await source.hasBloodPressurePermission();
      }
      final n = now ?? DateTime.now();
      final today = DateTime(n.year, n.month, n.day);
      final start = DateTime(today.year, today.month, today.day - (days - 1));
      final end = DateTime(today.year, today.month, today.day + 1);
      if (spo2Ok) {
        final seen = <int>{};
        for (final r in await source.fetchSpO2(start, end)) {
          final percent = VitalsRules.normaliseSpO2(r.percent);
          if (!VitalsRules.isPlausibleSpO2(percent)) continue;
          if (!seen.add(r.time.millisecondsSinceEpoch)) continue;
          spo2.add(SpO2Reading(time: r.time, percent: percent));
        }
        spo2.sort((a, b) => a.time.compareTo(b.time));
      }
      if (bpOk) {
        final seen = <int>{};
        for (final r in await source.fetchBloodPressure(start, end)) {
          if (!VitalsRules.isPlausibleBloodPressure(r.systolic, r.diastolic)) continue;
          if (!seen.add(r.time.millisecondsSinceEpoch)) continue;
          bp.add(r);
        }
        bp.sort((a, b) => a.time.compareTo(b.time));
      }
    } catch (_) {
      // keep whatever was read before the failure
    }
    return VitalsSnapshot(
      spo2Permitted: spo2Ok,
      bloodPressurePermitted: bpOk,
      spo2: spo2,
      bloodPressure: bp,
    );
  }
}
