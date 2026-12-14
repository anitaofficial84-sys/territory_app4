import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/vitals.dart';

class _Src implements VitalsSource {
  _Src({
    this.spo2Granted = false,
    this.bpGranted = false,
    this.grantOnAsk = true,
    this.spo2 = const [],
    this.bp = const [],
    this.failFetch = false,
  });

  bool spo2Granted;
  bool bpGranted;
  final bool grantOnAsk;
  final List<SpO2Reading> spo2;
  final List<BloodPressureReading> bp;
  final bool failFetch;
  int asked = 0;
  int spo2Fetches = 0;
  int bpFetches = 0;

  @override
  Future<bool> hasSpO2Permission() async => spo2Granted;
  @override
  Future<bool> hasBloodPressurePermission() async => bpGranted;
  @override
  Future<bool> requestVitalsPermission() async {
    asked++;
    spo2Granted = grantOnAsk;
    bpGranted = grantOnAsk;
    return grantOnAsk;
  }

  @override
  Future<List<SpO2Reading>> fetchSpO2(DateTime start, DateTime end) async {
    spo2Fetches++;
    if (failFetch) throw StateError('boom');
    return spo2;
  }

  @override
  Future<List<BloodPressureReading>> fetchBloodPressure(DateTime start, DateTime end) async {
    bpFetches++;
    return bp;
  }
}

void main() {
  final now = DateTime(2026, 12, 14, 12);

  group('ranges', () {
    test('SpO2 flags at the boundaries', () {
      expect(VitalsRules.spo2Flag(99), VitalFlag.normal);
      expect(VitalsRules.spo2Flag(95), VitalFlag.normal);
      expect(VitalsRules.spo2Flag(94), VitalFlag.watch);
      expect(VitalsRules.spo2Flag(90), VitalFlag.watch);
      expect(VitalsRules.spo2Flag(89), VitalFlag.seeDoctor);
    });

    test('blood pressure flags', () {
      expect(VitalsRules.bloodPressureFlag(118, 76), VitalFlag.normal);
      expect(VitalsRules.bloodPressureFlag(124, 78), VitalFlag.watch);
      expect(VitalsRules.bloodPressureFlag(118, 84), VitalFlag.watch);
      expect(VitalsRules.bloodPressureFlag(138, 88), VitalFlag.watch);
      expect(VitalsRules.bloodPressureFlag(85, 58), VitalFlag.watch);
      expect(VitalsRules.bloodPressureFlag(140, 80), VitalFlag.seeDoctor);
      expect(VitalsRules.bloodPressureFlag(128, 90), VitalFlag.seeDoctor);
    });

    test('a very high reading mentions urgent help, low readings never claim a diagnosis', () {
      expect(VitalsRules.bloodPressureNote(185, 115), contains('urgent'));
      expect(VitalsRules.spo2Note(88), contains('doctor'));
      for (final note in [
        VitalsRules.spo2Note(99),
        VitalsRules.spo2Note(92),
        VitalsRules.bloodPressureNote(118, 76),
        VitalsRules.bloodPressureNote(150, 95),
      ]) {
        expect(note.toLowerCase(), isNot(contains('hypertension')));
        expect(note.toLowerCase(), isNot(contains('diagnos')));
      }
    });

    test('SpO2 fractions are converted to percent', () {
      expect(VitalsRules.normaliseSpO2(0.97), closeTo(97, 1e-9));
      expect(VitalsRules.normaliseSpO2(97), 97);
    });

    test('plausibility limits', () {
      expect(VitalsRules.isPlausibleSpO2(97), isTrue);
      expect(VitalsRules.isPlausibleSpO2(101), isFalse);
      expect(VitalsRules.isPlausibleSpO2(20), isFalse);
      expect(VitalsRules.isPlausibleSpO2(double.nan), isFalse);
      expect(VitalsRules.isPlausibleBloodPressure(120, 80), isTrue);
      expect(VitalsRules.isPlausibleBloodPressure(80, 120), isFalse);
      expect(VitalsRules.isPlausibleBloodPressure(400, 80), isFalse);
    });
  });

  group('pairing', () {
    test('pairs by timestamp and drops unpaired or implausible values', () {
      final t1 = DateTime(2026, 12, 13, 8);
      final t2 = DateTime(2026, 12, 13, 9);
      final t3 = DateTime(2026, 12, 13, 10);
      final out = VitalsRules.pairBloodPressure(
        [(t1, 121.6), (t2, 130.0), (t3, 5.0)],
        [(t1, 79.4), (t3, 3.0)],
      );
      expect(out.length, 1);
      expect(out.first.systolic, 122);
      expect(out.first.diastolic, 79);
    });
  });

  group('sync', () {
    test('does nothing for sources without vitals support', () async {
      final s = await VitalsSync.load(Object(), askPermission: true, now: now);
      expect(s.permitted, isFalse);
      expect(s.spo2, isEmpty);
    });

    test('does not ask for permission unless allowed', () async {
      final src = _Src();
      final s = await VitalsSync.load(src, now: now);
      expect(src.asked, 0);
      expect(src.spo2Fetches + src.bpFetches, 0);
      expect(s.permitted, isFalse);
    });

    test('asks once when allowed, then reads, filters, sorts and de-duplicates', () async {
      final t1 = DateTime(2026, 12, 12, 7);
      final t2 = DateTime(2026, 12, 13, 7);
      final src = _Src(
        spo2: [
          SpO2Reading(time: t2, percent: 96),
          SpO2Reading(time: t1, percent: 0.98),
          SpO2Reading(time: t1, percent: 98),
          SpO2Reading(time: DateTime(2026, 12, 13, 9), percent: 140),
        ],
        bp: [
          BloodPressureReading(time: t2, systolic: 124, diastolic: 82),
          BloodPressureReading(time: t1, systolic: 500, diastolic: 82),
        ],
      );
      final s = await VitalsSync.load(src, askPermission: true, now: now);
      expect(src.asked, 1);
      expect(s.spo2.map((r) => r.percent), [98.0, 96.0]);
      expect(s.latestSpO2!.time, t2);
      expect(s.bloodPressure.length, 1);
      expect(s.latestBloodPressure!.systolic, 124);
      expect(s.fullyPermitted, isTrue);
    });

    test('reads only what was granted', () async {
      final src = _Src(
        spo2Granted: true,
        spo2: [SpO2Reading(time: DateTime(2026, 12, 13, 7), percent: 97)],
        bp: [BloodPressureReading(time: DateTime(2026, 12, 13, 7), systolic: 120, diastolic: 80)],
      );
      final s = await VitalsSync.load(src, now: now);
      expect(src.bpFetches, 0);
      expect(s.spo2.length, 1);
      expect(s.bloodPressure, isEmpty);
      expect(s.permitted, isTrue);
      expect(s.fullyPermitted, isFalse);
    });

    test('a failing source never throws', () async {
      final src = _Src(spo2Granted: true, bpGranted: true, failFetch: true);
      final s = await VitalsSync.load(src, now: now);
      expect(s.spo2, isEmpty);
    });

    test('denied permission keeps the snapshot empty', () async {
      final src = _Src(grantOnAsk: false);
      final s = await VitalsSync.load(src, askPermission: true, now: now);
      expect(src.asked, 1);
      expect(s.permitted, isFalse);
    });
  });
}
