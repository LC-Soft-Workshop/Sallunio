import 'dart:math' show Point;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'layout_areas_test.dart' show area;

Future<void> openAdd(WidgetTester t, Offset point) async {
  final mouse = await t.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: 2,
  );
  await mouse.down(point);
  await mouse.up();
  await t.pumpAndSettle();
  await t.tap(find.text('Ajouter du mobilier…'));
  await t.pumpAndSettle();
  await t.tap(find.textContaining('Table 180 —').first);
  await t.pumpAndSettle();
}

Future<void> addFromMenu(WidgetTester t, Offset point, {int count = 1}) async {
  await openAdd(t, point);
  final input = find.byKey(const ValueKey('add-furniture-quantity'));
  if (input.evaluate().isNotEmpty) {
    await t.enterText(input, '$count');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    if (count >= 8) {
      for (var i = 0; i < 100; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await t.pump(const Duration(milliseconds: 40));
        if (find.text('Ajout du mobilier…').evaluate().isEmpty &&
            input.evaluate().isEmpty) {
          break;
        }
      }
      expect(
        find.text('Ajout du mobilier…'),
        findsNothing,
        reason: 'Background placement must finish before the plan is inspected',
      );
    }
    await t.pumpAndSettle();
  }
}

void main() {
  SnapshotStore emptyRoom() {
    final store = SnapshotStore();
    store.saved['items'] = <Json>[];
    store.saved['groups'] = <Json>[];
    store.saved['room']['width'] = 24.0;
    store.saved['room']['height'] = 14.0;
    return store;
  }

  testWidgets(
    'Cancelling a quantity above the event allowance leaves the entire event unchanged',
    (t) async {
      desktop(t);
      final store = emptyRoom();
      rows(store.saved, 'types').first['limit'] = 2;
      final before = clone(store.saved);
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await openAdd(t, t.getCenter(find.byKey(const ValueKey('plan-canvas'))));
      final input = find.byKey(const ValueKey('add-furniture-quantity'));
      for (final value in ['0', '-1', '1,5', '3']) {
        await t.enterText(input, value);
        await t.pumpAndSettle();
        expect(
          t
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Ajouter'),
              )
              .onPressed,
          isNull,
        );
      }
      await t.tap(find.widgetWithText(TextButton, 'Annuler'));
      await t.pumpAndSettle();
      expect(store.saved, before);
      expect(tables(store.saved), isEmpty);
      expect(
        find.byKey(const ValueKey('add-furniture-quantity')),
        findsNothing,
      );
    },
  );
  testWidgets(
    'Undo, redo and reopening preserve a whole batch without duplicating its stock',
    (t) async {
      desktop(t);
      final store = emptyRoom();
      final models = clone(store.saved)['types'];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await addFromMenu(
        t,
        t.getCenter(find.byKey(const ValueKey('plan-canvas'))),
        count: 3,
      );
      final saved = clone(store.saved);
      expect(tables(saved), hasLength(3));
      await t.tap(find.byTooltip('Annuler').first);
      await t.pumpAndSettle();
      expect(tables(store.saved), isEmpty);
      await t.tap(find.byTooltip('Rétablir').first);
      await t.pumpAndSettle();
      expect(tables(store.saved), tables(saved));
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      for (final item in tables(saved)) {
        expect(find.byKey(ValueKey('plan-item-${item['id']}')), findsOneWidget);
      }
      expect(store.saved['types'], models);
    },
  );
  test('A click in an exclusion never places furniture there, even inside a target zone', () {
    for (final reverse in [false, true]) {
      final p = emptyRoom().saved;
      final target = area('Repas', 3, 2, 16, 10);
      final kitchen = area('Cuisine', 9, 5, 4, 3)..['zoneExclusion'] = 'Oui';
      p['items'] = reverse ? [kitchen, target] : [target, kitchen];
      final added = addFurniture(
        p,
        [rows(p, 'types').first],
        layoutDestination: 'Repas',
        preferredCenter: const Point<double>(11, 6),
      );
      expect(added.placed, 1);
      final item = tables(p).single;
      expect(layoutContains(target, item), isTrue);
      expect(overlaps(item, kitchen), isFalse);
      expect(barrierComfortConflict(p, item, kitchen), isFalse);
    }
  });
  test('An explicit target zone overrides a click elsewhere and uses room coordinates', () {
    final p = emptyRoom().saved;
    final target = area('Repas', 10, 3, 12, 10);
    rows(p, 'items').add(target);
    final model = rows(p, 'types').first;
    addFurniture(
      p,
      [model],
      layoutDestination: 'Repas',
      preferredCenter: const Point<double>(15, 7),
    );
    final first = tables(p).single;
    expect(number(first['x']) + number(first['w']) / 2, closeTo(15, 1e-6));
    expect(number(first['y']) + number(first['h']) / 2, closeTo(7, 1e-6));
    addFurniture(
      p,
      [model],
      layoutDestination: 'Repas',
      preferredCenter: const Point<double>(4, 4),
    );
    expect(tables(p), hasLength(2));
    expect(layoutContains(target, tables(p).last), isTrue);
    expect(overlaps(first, tables(p).last), isFalse);
  });
  testWidgets(
    'Panned and zoomed right edge brings a fallback back into view without changing zoom',
    (t) async {
      desktop(t);
      final store = emptyRoom();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final viewer = find.byKey(const ValueKey('plan-view-navigation'));
      final viewport = t.getRect(viewer);
      final canvas = t.getRect(find.byKey(const ValueKey('plan-canvas')));
      final transform = t
          .widget<InteractiveViewer>(
            find.descendant(
              of: viewer,
              matching: find.byType(InteractiveViewer),
            ),
          )
          .transformationController!;
      final edge = canvas.centerRight - viewport.topLeft - const Offset(2, 0);
      final shift = viewport.center - viewport.topLeft - edge * 3;
      transform.value = Matrix4.identity()
        ..translateByDouble(shift.dx, shift.dy, 0, 1)
        ..scaleByDouble(3, 3, 1, 1);
      await t.pumpAndSettle();
      await addFromMenu(t, viewport.center);
      final added = tables(store.saved).single;
      final furniture = find.byKey(ValueKey('plan-item-${added['id']}'));
      expect(viewport.contains(t.getCenter(furniture)), isTrue);
      expect(find.textContaining('autre position libre'), findsOneWidget);
      expect(transform.value.getMaxScaleOnAxis(), closeTo(3, .001));
      expect(tableOutsideRoom(store.saved, added), isFalse);
    },
  );
  for (final tooLarge in [false, true]) {
    testWidgets(
      'Near wall uses a visible fallback or leaves the stock intact · oversized $tooLarge',
      (t) async {
        desktop(t);
        final store = SnapshotStore();
        final p = store.saved;
        p['items'] = <Json>[];
        p['groups'] = <Json>[];
        if (tooLarge) rows(p, 'types').first['w'] = 50.0;
        await t.pumpWidget(Tableo(store: store));
        await t.pumpAndSettle();
        final canvas = t.getRect(find.byKey(const ValueKey('plan-canvas')));
        await addFromMenu(t, canvas.topLeft + const Offset(4, 4));
        final items = tables(store.saved);
        if (tooLarge) {
          expect(items, isEmpty);
          expect(find.textContaining('reste en stock'), findsOneWidget);
        } else {
          final item = items.single;
          expect(tableOutsideRoom(store.saved, item), false);
          expect(find.textContaining('autre position libre'), findsOneWidget);
          expect(
            canvas.contains(
              t.getCenter(find.byKey(ValueKey('plan-item-${item["id"]}'))),
            ),
            isTrue,
          );
        }
        expect(t.takeException(), isNull);
      },
    );
  }
  for (final count in [1, 2, 8]) {
    testWidgets(
      'Right click anchors the first of $count tables on a zoomed plan',
      (t) async {
        desktop(t);
        final store = SnapshotStore();
        final p = store.saved;
        p['items'] = <Json>[];
        p['groups'] = <Json>[];
        p['room']['width'] = 24.0;
        p['room']['height'] = 14.0;
        rows(p, 'types').first['limit'] = count == 1 ? 1 : 10;
        await t.pumpWidget(Tableo(store: store));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('plan-zoom-in')));
        await t.pumpAndSettle();
        final canvas = t.getRect(find.byKey(const ValueKey('plan-canvas')));
        final point =
            canvas.topLeft + Offset(canvas.width * .56, canvas.height * .51);
        await addFromMenu(t, point, count: count);
        final items = tables(store.saved);
        expect(items, hasLength(count));
        final item = find.byKey(ValueKey('plan-item-${items.first["id"]}'));
        expect(item, findsOneWidget);
        expect((t.getCenter(item) - point).distance, lessThan(1));
        expect(items.map((e) => e['id']).toSet(), hasLength(count));
        expect(items.map((e) => e['label']).toSet(), hasLength(count));
        for (final (index, placed) in items.indexed) {
          expect(tableOutsideRoom(store.saved, placed), isFalse);
          expect(
            find.byKey(ValueKey('plan-item-${placed['id']}')),
            findsOneWidget,
          );
          for (final prior in items.take(index)) {
            expect(
              overlaps(prior, placed),
              isFalse,
              reason: "${prior['label']} / ${placed['label']}",
            );
          }
        }
        expect(t.takeException(), isNull);
      },
    );
  }
}
