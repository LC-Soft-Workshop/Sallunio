import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// In rectangle mode the canvas dispatches pointer events to the topmost item.
// Check the actual route before sending the gesture. Each test still checks
// the resulting selection, movement or dialog for the intended object.
Offset planPoint(WidgetTester tester, Finder item) {
  final center = tester.getCenter(item);
  final canvas = tester.renderObject(find.byKey(const ValueKey('plan-canvas')));
  final path = tester.hitTestOnBinding(center).path;
  expect(
    path.any((entry) => identical(entry.target, canvas)),
    isTrue,
    reason: 'The center of $item at $center must be reachable on the plan.',
  );
  return center;
}

Future<void> tapPlanItem(WidgetTester tester, Finder item) =>
    tester.tapAt(planPoint(tester, item));

Future<void> dragPlanItem(WidgetTester tester, Finder item, Offset delta) =>
    tester.dragFrom(planPoint(tester, item), delta);
