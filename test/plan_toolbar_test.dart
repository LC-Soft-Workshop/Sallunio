import 'plan_gestures.dart';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'joining_test.dart' show table;

Finder tool(String id) => find.byKey(ValueKey('plan-tool-$id'));
Future<void> clickTool(WidgetTester tester, String id) async {
  final target = id == 'assembly'
      ? 'select'
      : id == 'labels'
      ? 'display'
      : id;
  if (tool(target).evaluate().isEmpty) {
    await tester.ensureVisible(find.byKey(const ValueKey('plan-more-tools')));
    await tester.tap(find.byKey(const ValueKey('plan-more-tools')));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(tool(target));
  await tester.pumpAndSettle();
  await tester.tap(tool(target));
  await tester.pumpAndSettle();
  if (id == 'assembly' || id == 'labels') {
    await tester.tap(
      find.byWidgetPredicate(
        (w) =>
            w is CheckedPopupMenuItem<String> &&
            w.value == (id == 'assembly' ? 'group' : 'names'),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Json paintedTable(WidgetTester tester, String id) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<ItemPainter>()
    .firstWhere((p) => p.item['id'] == id)
    .item;

void main() {
  testWidgets(
    'Fix position becomes available and shows the locked state after a selection',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      final id = tables(store.saved).first['id'];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tapAt(t.getCenter(find.byKey(ValueKey('plan-item-$id'))));
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      final more = find.byKey(const ValueKey('plan-more-tools'));
      await t.ensureVisible(more);
      await t.tap(more);
      await t.pumpAndSettle();
      expect(t.widget<IconButton>(tool('fixed')).onPressed, isNotNull);
      await t.tap(tool('fixed'));
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
      expect(t.widget<IconButton>(tool('fixed')).isSelected, isTrue);
      expect(tables(store.saved).first['fixed'], isTrue);
    },
  );
  testWidgets(
    'Only actionable plan tools react to the mouse, including nested menus',
    (t) async {
      desktop(t);
      await t.pumpWidget(Tableo(store: SnapshotStore()));
      await t.pumpAndSettle();
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      Color? fill(Finder target) => t
          .widgetList<DecoratedBox>(
            find.descendant(of: target, matching: find.byType(DecoratedBox)),
          )
          .map((w) => w.decoration)
          .whereType<BoxDecoration>()
          .singleWhere((d) => d.border != null)
          .color;
      Future<void> hover(Finder target) async {
        await mouse.moveTo(t.getCenter(target));
        await t.pumpAndSettle();
      }

      final more = find.byKey(const ValueKey('plan-more-tools'));
      await t.ensureVisible(more);
      await t.pumpAndSettle();
      final normal = fill(more);
      await hover(more);
      expect(fill(more), isNot(normal));
      await t.tap(more);
      await t.pumpAndSettle();
      expect(fill(more), isNot(normal));
      final disabled = fill(tool('fixed'));
      await hover(tool('fixed'));
      expect(fill(tool('fixed')), disabled);
      expect(t.widget<IconButton>(tool('fixed')).onPressed, isNull);
      expect(
        t.widget<PopupMenuButton<String>>(tool('layers')).enabled,
        isFalse,
      );
      final idle = fill(tool('measure'));
      await hover(tool('measure'));
      expect(fill(tool('measure')), isNot(idle));
      await t.tap(tool('measure'));
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
      expect(t.widget<IconButton>(tool('measure')).isSelected, isTrue);
      expect(fill(tool('measure')), isNot(idle));
      final menu = tool('wall');
      final original = fill(menu);
      await hover(menu);
      expect(fill(menu), isNot(original));
      await t.tap(menu);
      await t.pumpAndSettle();
      await mouse.moveTo(Offset.zero);
      await t.pumpAndSettle();
      expect(fill(menu), isNot(original));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(fill(menu), original);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Square tools occupy the left canvas edge; rotation appears once',
    (tester) async {
      desktop(tester);
      final store = SnapshotStore();
      await tester.pumpWidget(Tableo(store: store));
      await tester.pumpAndSettle();
      for (final name in [
        'magnet',
        'display',
        'select',
        'rotate',
        'edit',
        'add',
        'settings',
        'center',
      ]) {
        expect(tool(name), findsOneWidget);
        final size = tester.getSize(tool(name));
        expect(size.width, 38);
        expect(size.height, 38);
      }
      await tester.ensureVisible(find.byKey(const ValueKey('plan-more-tools')));
      await tester.tap(find.byKey(const ValueKey('plan-more-tools')));
      await tester.pumpAndSettle();
      for (final name in [
        'filter',
        'measure',
        'adapted',
        'fixed',
        'clear-room',
        'joining',
        'wall',
      ]) {
        expect(tool(name), findsOneWidget);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final item = find.byKey(
        ValueKey('plan-item-${tables(store.saved)[0]['id']}'),
      );
      expect(
        tester.getTopLeft(tool('magnet')).dx,
        lessThan(tester.getTopLeft(item).dx),
      );
      expect(find.text('Toutes les tables : 90°'), findsNothing);
      expect(find.byIcon(Icons.rotate_right), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Wall and joining menus save choices, filters stay temporary', (
    tester,
  ) async {
    desktop(tester);
    final store = SnapshotStore();
    await tester.pumpWidget(Tableo(store: store));
    await tester.pumpAndSettle();
    await clickTool(tester, 'wall');
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is CheckedPopupMenuItem<String> && w.value == 'Mur gauche',
      ),
    );
    await tester.pumpAndSettle();
    expect(store.saved['wallSupport'], 'Mur gauche');
    await clickTool(tester, 'joining');
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is CheckedPopupMenuItem<String> && w.value == 'Petits côtés',
      ),
    );
    await tester.pumpAndSettle();
    expect(store.saved['joining'], 'Petits côtés');
    final before = clone(store.saved);
    await clickTool(tester, 'filter');
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is CheckedPopupMenuItem<String> && w.value == 'Tables vides',
      ),
    );
    await tester.pumpAndSettle();
    expect(store.saved, before);
    await clickTool(tester, 'labels');
    await clickTool(tester, 'display');
    expect(
      tester
          .widget<CheckedPopupMenuItem<String>>(
            find.byWidgetPredicate(
              (w) => w is CheckedPopupMenuItem<String> && w.value == 'names',
            ),
          )
          .checked,
      true,
    );
    await tester.tap(
      find.ancestor(
        of: find.text('Afficher les noms sur le mobilier'),
        matching: find.byType(CheckedPopupMenuItem<String>),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'An assembly magnetically joins another, then detaches with small moves; undo restores data',
    (tester) async {
      desktop(tester);
      final store = SnapshotStore();
      store.saved['items'] = [
        table('a', 1.4, 3),
        table('b', 3.2, 3),
        table('c', 7, 3),
        table('d', 8.8, 3),
      ];
      store.saved['groups'] = [];
      store.saved['joining'] = 'Petits côtés';
      store.saved['aisle'] = 1.2;
      final before = clone(store.saved);
      await tester.pumpWidget(Tableo(store: store));
      await tester.pumpAndSettle();
      await clickTool(tester, 'assembly');
      final item = find.byKey(const ValueKey('plan-item-a'));
      await tester.tap(item);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(item));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      final scale = tester.getSize(item).width / 1.8;
      final current = number(paintedTable(tester, 'a')['x']);
      await gesture.moveBy(Offset((3.46 - current) * scale, 0));
      await tester.pump();
      expect(number(paintedTable(tester, 'a')['x']), closeTo(3.4, 1e-7));
      expect(number(paintedTable(tester, 'b')['x']), closeTo(5.2, 1e-7));
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<MagneticGuidePainter>(),
        isNotEmpty,
      );
      for (var i = 0; i < 11; i++) {
        await gesture.moveBy(Offset(-.03 * scale, 0));
        await tester.pump();
      }
      expect(number(paintedTable(tester, 'a')['x']), lessThan(3.3));
      await gesture.up();
      await tester.pumpAndSettle();
      final moved = tables(store.saved);
      expect(number(moved[1]['x']) - number(moved[0]['x']), closeTo(1.8, 1e-7));
      expect(moved[2], tables(before)[2]);
      expect(moved[3], tables(before)[3]);
      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();
      expect(store.saved['items'], before['items']);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Alt and the magnet icon allow free positioning', (tester) async {
    desktop(tester);
    final store = SnapshotStore();
    store.saved['items'] = [table('a', 1.4, 3), table('b', 5, 3)];
    store.saved['groups'] = [];
    store.saved['joining'] = 'Petits côtés';
    await tester.pumpWidget(Tableo(store: store));
    await tester.pumpAndSettle();
    final item = find.byKey(const ValueKey('plan-item-a'));
    await tapPlanItem(tester, item);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    final gesture = await tester.startGesture(tester.getCenter(item));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    final scale = tester.getSize(item).width / 1.8;
    final current = number(paintedTable(tester, 'a')['x']);
    await gesture.moveBy(Offset((3.26 - current) * scale, 0));
    await tester.pump();
    expect(number(paintedTable(tester, 'a')['x']), closeTo(3.26, 1e-7));
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(number(tables(store.saved)[0]['x']), closeTo(3.26, 1e-7));
    await clickTool(tester, 'magnet');
    expect(tester.widget<IconButton>(tool('magnet')).isSelected, false);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Lock and edit tools act on the selected background object', (
    tester,
  ) async {
    desktop(tester);
    final store = SnapshotStore();
    final zone = rows(
      store.saved,
      'items',
    ).firstWhere((i) => i['kind'] == 'zone');
    zone['fixed'] = false;
    await tester.pumpWidget(Tableo(store: store));
    await tester.pumpAndSettle();
    await tapPlanItem(tester, find.byKey(ValueKey('plan-item-${zone['id']}')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await clickTool(tester, 'fixed');
    expect(
      rows(
        store.saved,
        'items',
      ).firstWhere((i) => i['id'] == zone['id'])['fixed'],
      true,
    );
    await clickTool(tester, 'fixed');
    expect(
      rows(
        store.saved,
        'items',
      ).firstWhere((i) => i['id'] == zone['id'])['fixed'],
      false,
    );
    await clickTool(tester, 'edit');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('A rotated table follows the pointer at 125 percent zoom', (
    tester,
  ) async {
    desktop(tester);
    final store = SnapshotStore();
    store.saved['items'] = [table('a', 4, 4)..['angle'] = 35.0];
    store.saved['groups'] = [];
    await tester.pumpWidget(Tableo(store: store));
    await tester.pumpAndSettle();
    await clickTool(tester, 'magnet');
    await tester.tap(find.byKey(const ValueKey('plan-zoom-in')));
    await tester.pumpAndSettle();
    final item = find.byKey(const ValueKey('plan-item-a'));
    final start = tester.getCenter(item);
    final pixelsPerMetre = tester.getSize(item).width / 1.8 * 1.25;
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(32, 16));
    await tester.pump();
    await gesture.moveBy(const Offset(13, 9));
    await tester.pump();
    final position = tester.getCenter(item);
    expect(position.dx - start.dx, closeTo(45, .1));
    expect(position.dy - start.dy, closeTo(25, .1));
    await gesture.up();
    await tester.pumpAndSettle();
    final moved = tables(store.saved).single;
    expect(number(moved['x']), closeTo(4 + 45 / pixelsPerMetre, .0001));
    expect(number(moved['y']), closeTo(4 + 25 / pixelsPerMetre, .0001));
  });
}
