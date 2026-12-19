import 'plan_gestures.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'joining_test.dart' show table;
import 'plan_toolbar_test.dart' show clickTool;

Future<void> click(WidgetTester t, Finder f) async {
  await tapPlanItem(t, f);
  await t.pump(const Duration(milliseconds: 400));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Adding a zone replaces all old selections, including drag targets',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['items'] = [table('A', 5, 5), table('B', 8, 5)];
      store.saved['groups'] = <Json>[];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await click(t, find.byKey(const ValueKey('plan-item-A')));
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await click(t, find.byKey(const ValueKey('plan-item-B')));
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await clickTool(t, 'add');
      await t.tap(find.widgetWithText(MenuItemButton, 'Zone'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Enregistrer').last);
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      final zone = rows(store.saved, 'items').last;
      expect(zone['kind'], 'zone');
      final before = rows(store.saved, 'items').take(2).map(clone).toList();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(rows(store.saved, 'items').take(2).toList(), before);
      expect(find.text('1 objet(s)'), findsOneWidget);
    },
  );

  for (final mode in ['rectangle', 'multiple', 'group']) {
    testWidgets('Empty click clears selection in $mode mode', (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['items'] = [table('A', 3, 3)];
      store.saved['groups'] = <Json>[];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await clickTool(t, 'select');
      await t.tap(
        find.byWidgetPredicate(
          (w) => w is CheckedPopupMenuItem<String> && w.value == mode,
        ),
      );
      await t.pumpAndSettle();
      final item = find.byKey(const ValueKey('plan-item-A'));
      await click(t, item);
      final empty = t.getTopLeft(item) - const Offset(20, 20);
      await t.tapAt(empty);
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.text('Aucune sélection'), findsOneWidget);
      final before = clone(store.saved);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(store.saved['items'], before['items']);
    });
  }

  testWidgets(
    'Dragging an unselected upper zone leaves the covered table in place',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['groups'] = <Json>[];
      final covered = table('A', 4, 4);
      store.saved['items'] = [
        covered,
        {
          'id': 'Z',
          'kind': 'zone',
          'label': 'Dessus',
          'shape': 'rectangle',
          'x': 3.5,
          'y': 3.5,
          'w': 3.0,
          'h': 2.0,
          'fixed': false,
          'layer': 100,
        },
      ];
      final before = clone(covered);
      store.saved['planLayerOrder'] = ['A', 'Z'];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final start = t.getCenter(find.byKey(const ValueKey('plan-item-A')));
      final gesture = await t.startGesture(start);
      await gesture.moveBy(const Offset(30, 20));
      await t.pump();
      await gesture.moveBy(const Offset(30, 20));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(rows(store.saved, 'items').first, before);
      expect(number(rows(store.saved, 'items').last['x']), greaterThan(3.5));
      expect(find.text('1 objet(s)'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
