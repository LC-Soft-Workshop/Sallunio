import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'mixed_furniture_ui_test.dart' show choose, field;

void main() {
  testWidgets('Labeled controls remain actionable and can collapse', (t) async {
    desktop(t);
    await t.pumpWidget(Tableo(store: SnapshotStore()));
    await t.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('tool-names'));
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(find.text('Sélectionner'), findsOneWidget);
    await t.tap(find.text('Sélectionner'));
    await t.pumpAndSettle();
    expect(find.textContaining('Sélection par rectangle'), findsWidgets);
    await t.tapAt(const Offset(2, 2));
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(find.text('Sélectionner'), findsNothing);
  });
  testWidgets(
    'Inventory reflects the limit, disabled state and six already placed',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      rows(store.saved, 'types').first['limit'] = 9;
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tap(find.text('Mobilier').first);
      await t.pumpAndSettle();
      final card = find.byKey(const ValueKey('stock-rect'));
      for (final label in ['12', '9', '6', '3']) {
        expect(
          find.descendant(of: card, matching: find.text(label)),
          findsOneWidget,
        );
      }
      expect(find.textContaining('null'), findsNothing);
      await t.tap(find.descendant(of: card, matching: find.byType(Checkbox)));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('0')),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'New booking preferences are committed only when the parent form is saved',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      final first = rows(store.saved, 'groups').first;
      final before = rows(store.saved, 'groups').length;
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final btn = find.text(label).last;
        await t.ensureVisible(btn);
        await t.pumpAndSettle();
        await t.tap(btn);
        await t.pumpAndSettle();
      }

      await t.tap(find.text('Réservations').first);
      await t.pumpAndSettle();
      for (final save in [false, true]) {
        await tap('+ Groupe');
        await t.enterText(field('Nom du groupe ou du référent'), 'Invités');
        await t.pumpAndSettle();
        await tap('Préférences de placement');
        await choose(t, first['name'], 'Proche de ce groupe');
        await tap('Valider les souhaits');
        await tap(save ? 'Enregistrer' : 'Annuler');
        expect(rows(store.saved, 'groups').length, before + (save ? 1 : 0));
      }
      expect(
        reservationPreferences(
          store.saved,
          rows(store.saved, 'groups').last,
        )[first['id']],
        'near',
      );
    },
  );
}
