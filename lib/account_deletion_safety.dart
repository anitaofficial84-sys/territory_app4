/// A cloud cleanup failure must stop account deletion before Firebase Auth
/// removes the account. The original cause is retained for diagnostics.
class CloudCleanupException implements Exception {
  const CloudCleanupException(this.cause);
  final Object cause;
}

class AccountDeletionCancelled implements Exception {
  const AccountDeletionCancelled();
}

Future<void> deleteAccountAfterCloudCleanup({
  required Future<void> Function() deleteCloudData,
  required Future<void> Function() deleteAuthAccount,
}) async {
  try {
    await deleteCloudData();
  } catch (error) {
    throw CloudCleanupException(error);
  }
  await deleteAuthAccount();
}
