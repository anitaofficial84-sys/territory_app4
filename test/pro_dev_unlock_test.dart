import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/pro.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Guard: a normal build (no --dart-define) must never unlock Pro.
  test('dev unlock is off by default', () async {
    expect(kProDevUnlock, false);
    expect(await ProEntitlement.isActive(), false);
  });
}
