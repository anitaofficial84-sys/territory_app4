class CloudDeletionFailure implements Exception {
  const CloudDeletionFailure(this.cause);

  final Object cause;
}

/// Ensures Firebase Auth deletion is never attempted unless all cloud cleanup
/// operations have completed successfully.
Future<void> deleteCloudThenAuth({
  required Future<void> Function() deleteCloudData,
  required Future<void> Function() deleteAuthAccount,
}) async {
  try {
    await deleteCloudData();
  } catch (error) {
    throw CloudDeletionFailure(error);
  }
  await deleteAuthAccount();
}
