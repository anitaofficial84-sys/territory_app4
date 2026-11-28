import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/pro_engine/resting_hr.dart';

class _Src implements RestingHeartRateSource {
  _Src({this.granted = false, this.grantOnAsk = true, this.samples = const []});
  bool granted;
  final bool grantOnAsk;
  final List<RestingHrSample> samples;
  int asked = 0;

  @override
  Future<bool> hasRestingHrPermission() async => granted;
  @override
  Future<bool> requestRestingHrPermission() async {
    asked++;
    granted = grantOnAsk;
    return granted;
  }

  @override
  Future<List<RestingHrSample>> fetchRestingHr(DateTime s, DateTime e) async => samples;
}

void main() {
  final now = DateTime(2026, 11, 28, 12);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('store keeps plausible values and drops implausible ones', () async {
    await RestingHrStore.merge([
      RestingHrSample(date: DateTime(2026, 11, 27), bpm: 60),
      RestingHrSample(date: DateTime(2026, 11, 26), bpm: 999),
      RestingHrSample(date: DateTime(2026, 11, 25), bpm: double.nan),
    ]);
    final list = await RestingHrStore.load();
    expect(list.length, 1);
    expect(list.first.restingHr, 60);
  });

  test('does not ask for permission unless allowed', () async {
    final src = _Src(samples: [RestingHrSample(date: DateTime(2026, 11, 27), bpm: 58)]);
    await RestingHrSync.run(src, now: now);
    expect(src.asked, 0);
    expect(await RestingHrStore.load(), isEmpty);
  });

  test('asks once when allowed and stores the data', () async {
    final src = _Src(samples: [RestingHrSample(date: DateTime(2026, 11, 27), bpm: 58)]);
    await RestingHrSync.run(src, askPermission: true, now: now);
    expect(src.asked, 1);
    expect((await RestingHrStore.load()).length, 1);
  });

  test('ignores sources without resting HR support', () async {
    await RestingHrSync.run(Object(), askPermission: true, now: now);
    expect(await RestingHrStore.load(), isEmpty);
  });
}
