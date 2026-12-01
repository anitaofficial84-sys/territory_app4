import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/pro.dart';

void main() {
  test('Pro dev unlock is OFF in normal builds', () {
    expect(kProDevUnlock, isFalse);
  });
}
