import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/account_deletion_safety.dart';

void main() {
  test('cloud cleanup failure prevents auth account deletion', () async {
    var authDeleteCalled = false;
    await expectLater(
      deleteAccountAfterCloudCleanup(
        deleteCloudData: () async => throw StateError('permission-denied'),
        deleteAuthAccount: () async {
          authDeleteCalled = true;
        },
      ),
      throwsA(isA<CloudCleanupException>()),
    );
    expect(authDeleteCalled, isFalse);
  });

  test('auth account deletion runs only after cloud cleanup succeeds', () async {
    final events = <String>[];
    await deleteAccountAfterCloudCleanup(
      deleteCloudData: () async => events.add('cloud'),
      deleteAuthAccount: () async => events.add('auth'),
    );
    expect(events, ['cloud', 'auth']);
  });
}
