import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kMiddleMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'plan_toolbar_test.dart' show tool, clickTool;
import 'mixed_furniture_ui_test.dart' show choose;

void main() {
  testWidgets('Selection icon and tooltip follow all three modes', (t) async {
    desktop(t);
    await t.pumpWidget(Tableo(store: SnapshotStore()));
    await t.pumpAndSettle();
    void check(IconData icon, String name) {
      expect(
        find.descendant(of: tool('select'), matching: find.byIcon(icon)),
        findsOneWidget,
      );
      expect(find.byTooltip('Sélection — $name'), findsOneWidget);
    }

    check(Icons.select_all, 'rectangle');
    for (final mode in ['rectangle', 'group', 'multiple']) {
      await clickTool(t, 'select');
      await t.tap(
        find.byWidgetPredicate(
          (w) => w is CheckedPopupMenuItem<String> && w.value == mode,
        ),
      );
      await t.pumpAndSettle();
      check(
        mode == 'rectangle'
            ? Icons.select_all
            : mode == 'group'
            ? Icons.widgets_outlined
            : Icons.ads_click,
        mode == 'group' ? 'groupée' : mode,
      );
    }
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Middle button pans the view without moving furniture or changing selection mode',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      final beforeItems = store.saved['items'].toString();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final controller = t
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final before = controller.value.clone();
      final start = t.getCenter(
        find.byKey(const ValueKey('plan-view-navigation')),
      );
      final gesture = await t.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await gesture.moveBy(const Offset(40, 25));
      await t.pump();
      await gesture.moveBy(const Offset(15, 10));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(
        controller.value.storage[12] - before.storage[12],
        closeTo(55, .001),
      );
      expect(
        controller.value.storage[13] - before.storage[13],
        closeTo(35, .001),
      );
      expect(store.saved['items'].toString(), beforeItems);
      expect(find.byTooltip('Sélection — rectangle'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Space and left drag pan the view over furniture without editing it',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      final original = store.saved['items'].toString();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final controller = t
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      final start = t.getCenter(
        find.byKey(
          ValueKey('plan-item-${(store.saved['items'] as List).first['id']}'),
        ),
      );
      await t.sendKeyDownEvent(LogicalKeyboardKey.space);
      await t.pump();
      final gesture = await t.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(30, 20));
      await t.pump();
      await gesture.moveBy(const Offset(15, 10));
      await t.pump();
      await gesture.up();
      await t.sendKeyUpEvent(LogicalKeyboardKey.space);
      await t.pumpAndSettle();
      expect(controller.value.storage[12], closeTo(45, .001));
      expect(controller.value.storage[13], closeTo(30, .001));
      expect(store.saved['items'].toString(), original);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Hand mode toggles and the navigation key can be changed to Ctrl',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      final beforeItems = store.saved['items'].toString();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final controller = t
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      await clickTool(t, 'pan');
      expect(t.widget<IconButton>(tool('pan')).isSelected, true);
      final canvas = find.byKey(const ValueKey('plan-view-navigation'));
      final drag = await t.startGesture(t.getCenter(canvas));
      await drag.moveBy(const Offset(35, 20));
      await t.pump();
      await drag.up();
      await t.pumpAndSettle();
      expect(controller.value.storage[12], closeTo(35, .001));
      expect(store.saved['items'].toString(), beforeItems);
      await clickTool(t, 'pan');
      expect(t.widget<IconButton>(tool('pan')).isSelected, false);

      await clickTool(t, 'select');
      await t.tap(find.text('Régler la touche de déplacement…'));
      await t.pumpAndSettle();
      await choose(t, 'Touche + glisser du clic gauche', 'Ctrl');
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      expect(store.panShortcut, 'Ctrl');
      expect(find.textContaining('Ctrl + glisser'), findsNothing);
      expect(
        find.byTooltip(
          'Déplacer la vue — mode main, clic central ou Ctrl + glisser',
        ),
        findsOneWidget,
      );
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.pump();
      final ctrlDrag = await t.startGesture(t.getCenter(canvas));
      await ctrlDrag.moveBy(const Offset(25, 10));
      await t.pump();
      await ctrlDrag.up();
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(controller.value.storage[12], closeTo(60, .001));
      expect(store.saved['items'].toString(), beforeItems);
      expect(t.takeException(), isNull);
    },
  );
}
