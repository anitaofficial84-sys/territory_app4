import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:territory_app/unclassified_chip.dart';

Widget host(Set<String> names) => MaterialApp(
      home: Scaffold(
        body: UnclassifiedChip(unclassifiedNames: names),
      ),
    );

void main() {
  testWidgets('#45 empty set renders no chip', (tester) async {
    await tester.pumpWidget(host(const {}));
    expect(find.byKey(const ValueKey('unclassified_chip')), findsNothing);
  });

  testWidgets('#46 chip shows correct count', (tester) async {
    await tester.pumpWidget(host(const {'unknown lift', 'mystery press'}));
    final chip = find.byKey(const ValueKey('unclassified_chip'));
    expect(chip, findsOneWidget);
    expect(find.text('2 unclassified'), findsOneWidget);
  });

  testWidgets('#47 tap opens read-only sheet with names', (tester) async {
    await tester.pumpWidget(host(const {'unknown lift', 'mystery press'}));
    await tester.tap(find.byKey(const ValueKey('unclassified_chip')));
    await tester.pumpAndSettle();

    expect(find.text('Unclassified exercises'), findsOneWidget);
    expect(find.text('mystery press'), findsOneWidget);
    expect(find.text('unknown lift'), findsOneWidget);
  });

  testWidgets('#48 sheet has no mutation actions', (tester) async {
    await tester.pumpWidget(host(const {'unknown lift'}));
    await tester.tap(find.byKey(const ValueKey('unclassified_chip')));
    await tester.pumpAndSettle();

    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.text('Rename'), findsNothing);
    expect(find.text('Merge'), findsNothing);
    expect(find.text('Add'), findsNothing);
  });
}
