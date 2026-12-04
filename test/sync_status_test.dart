import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:territory_app/sync_status.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncTracker.resetForTest();
  });

  test('unknown activity has no state', () async {
    await SyncTracker.load();
    expect(SyncTracker.stateOf('x'), isNull);
    expect(SyncTracker.hasUnsynced, isFalse);
  });

  test('pending then synced', () async {
    await SyncTracker.markPending('a');
    expect(SyncTracker.stateOf('a'), SyncState.pending);
    expect(SyncTracker.pendingCount, 1);
    expect(SyncTracker.hasUnsynced, isTrue);
    await SyncTracker.markSynced('a');
    expect(SyncTracker.stateOf('a'), SyncState.synced);
    expect(SyncTracker.hasUnsynced, isFalse);
    expect(SyncTracker.lastError, isNull);
  });

  test('failure needs attention and keeps the error', () async {
    await SyncTracker.markFailed('a', 'permission-denied');
    expect(SyncTracker.stateOf('a'), SyncState.needsAttention);
    expect(SyncTracker.attentionCount, 1);
    expect(SyncTracker.lastError, 'permission-denied');
  });

  test('states survive an app restart', () async {
    await SyncTracker.markPending('a');
    await SyncTracker.markFailed('b', 'offline');
    await SyncTracker.markSynced('c');
    SyncTracker.resetForTest();
    await SyncTracker.load();
    expect(SyncTracker.stateOf('a'), SyncState.pending);
    expect(SyncTracker.stateOf('b'), SyncState.needsAttention);
    expect(SyncTracker.stateOf('c'), SyncState.synced);
  });

  test('markManySynced updates only what changed', () async {
    await SyncTracker.markFailed('a', 'offline');
    await SyncTracker.markManySynced(['a', 'b']);
    expect(SyncTracker.stateOf('a'), SyncState.synced);
    expect(SyncTracker.stateOf('b'), SyncState.synced);
    final v = SyncTracker.version.value;
    await SyncTracker.markManySynced(['a', 'b']);
    expect(SyncTracker.version.value, v);
  });

  testWidgets('chip shows a word, not only an icon', (tester) async {
    await SyncTracker.markFailed('a', 'offline');
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SyncStatusChip(activityId: 'a')),
    ));
    expect(find.text('Needs attention'), findsOneWidget);
  });

  testWidgets('chip is hidden for an unknown activity', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SyncStatusChip(activityId: 'nope')),
    ));
    expect(find.byType(Text), findsNothing);
  });
}
