import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> finishQuestionnaire(WidgetTester tester) async {
  for (
    var i = 0;
    i < 10 && find.text('Définir la salle').evaluate().isEmpty;
    i++
  ) {
    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
  }
  expect(find.text('Définir la salle'), findsOneWidget);
}

Finder input(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);
Future<void> openPlanTool(WidgetTester tester, String id) async {
  final tool = find.byKey(ValueKey('plan-tool-$id'));
  if (tool.evaluate().isEmpty) {
    await tester.ensureVisible(find.byKey(const ValueKey('plan-more-tools')));
    await tester.tap(find.byKey(const ValueKey('plan-more-tools')));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(tool);
  await tester.tap(tool);
  await tester.pumpAndSettle();
}

Future<void> waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 100 && find.text(text).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
  await tester.pumpAndSettle();
  expect(find.text(text), findsWidgets);
}

Future<void> openAdvancedFields(WidgetTester tester) async {
  final advanced = find.widgetWithText(ExpansionTile, 'Réglages avancés');
  await tester.ensureVisible(advanced);
  await tester.tap(advanced);
  await tester.pumpAndSettle();
}
