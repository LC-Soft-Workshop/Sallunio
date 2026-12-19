import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'joining_test.dart' show table;
import 'layout_areas_test.dart' show fixture, area;
import 'mixed_furniture_ui_test.dart' show choose, save;

void main() {
  testWidgets(
    'A door conflict shows the shortfall at selection without moving furniture',
    (t) async {
      desktop(t);
      final p = newProject('Essai');
      p['comfort'] = {
        ...comfortableDefaults(p),
        'pmrAisleWidth': 1.5,
        'seatDepth': .55,
      };
      final door = <String, dynamic>{
        'id': 'd',
        'label': 'Galerie',
        'kind': 'door',
        'shape': 'rectangle',
        'fixed': false,
        'x': 4.0,
        'y': 0.0,
        'w': 1.0,
        'h': .4,
        'opening': 'Extérieur gauche',
        'doorPmr': 'Oui',
      };
      final item = table('T', 4, 1.5);
      p['items'] = [door, item];
      final f = preparationFindings(p)
          .firstWhere((f) => f.itemIds.contains('d'));
      expect(f.measured, closeTo(1.1, .001));
      expect(f.requiredGap, closeTo(1.65, .001));
      expect(conflictRegions(p, item, [f]).length, 3);
      await t.pumpWidget(Tableo(store: SnapshotStore()..saved = p));
      await t.pumpAndSettle();
      await t.tapAt(
        t.getCenter(find.byKey(ValueKey('plan-item-${item['id']}'))),
      );
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(find.textContaining('il manque 55 cm'), findsOneWidget);
      expect(find.text('Proposer une correction'), findsOneWidget);
      expect(item['y'], 1.5);
    },
  );
  testWidgets(
    'Optional seating footprints follow table seats without adding furniture',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['items'] = <Json>[
        table('T', 4, 3),
        table('Stand', 4, 7)..['usage'] = 'Stand / exposition',
      ];
      store.saved['groups'] = <Json>[];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final spaces = find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('seat-space-'),
      );
      expect(spaces, findsNothing);
      for (final visible in [true, false]) {
        final btn = find.byKey(const ValueKey('plan-tool-display'));
        await t.ensureVisible(btn);
        await t.pumpAndSettle();
        await t.tap(btn);
        await t.pumpAndSettle();
        await t.tap(
          find.ancestor(
            of: find.text('Espace des assises'),
            matching: find.byType(CheckedPopupMenuItem<String>),
          ),
        );
        await t.pumpAndSettle();
        expect(spaces, visible ? findsOneWidget : findsNothing);
        expect(store.saved['planView']['seatSpace'], visible);
        expect(rows(store.saved, 'items').length, 2);
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
        await t.pumpWidget(Tableo(store: store));
        await t.pumpAndSettle();
        expect(spaces, visible ? findsOneWidget : findsNothing);
        expect(find.byKey(const ValueKey('seat-space-Stand')), findsNothing);
      }
    },
  );
  testWidgets('Aisle and furnished stage presets save their roles', (t) async {
    desktop(t);
    final store = SnapshotStore();
    store.saved['items'] = <Json>[];
    store.saved['groups'] = <Json>[];
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    for (final name in ['Allée', 'Scène']) {
      final add = find.byKey(const ValueKey('plan-tool-add'));
      await t.ensureVisible(add);
      await t.pumpAndSettle();
      await t.tap(add);
      await t.pumpAndSettle();
      await t.tap(find.text('Zone').last);
      await t.pumpAndSettle();
      await t.tap(find.byKey(ValueKey('choice-$name')));
      await t.pumpAndSettle();
      if (name == 'Scène') await choose(t, 'Zone aménageable', 'Oui');
      await save(t);
    }
    final items = rows(store.saved, 'items');
    expect(items.first['parcoursPassage'], 'Oui');
    expect(isLayoutArea(items.first), false);
    expect(items.last['stage'], 'Oui');
    expect(isLayoutArea(items.last), true);
  });
  testWidgets('Scope from the first question reaches the layout editor', (
    t,
  ) async {
    desktop(t);
    final p = fixture();
    p['items'] = <Json>[
      area('Repas', 1, 1, 10, 10),
      table('T1', 2, 2)..['type'] = 'tables',
    ];
    await t.pumpWidget(Tableo(store: SnapshotStore()..saved = p));
    await t.pumpAndSettle();
    await t.tap(find.text('Aménager la salle'));
    await t.pumpAndSettle();
    await choose(t, 'Où disposer le mobilier ?', 'Repas');
    await t.tap(find.text('Réorganiser le mobilier existant'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('layout-area-Repas')), findsOneWidget);
    expect(find.byKey(const ValueKey('choice-Oblique')), findsOneWidget);
  });
}
