import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'mixed_furniture_ui_test.dart' show choose, field;
import 'oblique_tables_test.dart' show obliquePlan;

void main() {
  testWidgets(
    'Oblique table menu exposes three layouts, angle and optional zone, then saves the result',
    (t) async {
      desktop(t);
      final store = SnapshotStore()..saved = obliquePlan(count: 9);
      rows(store.saved, 'items').add({
        'id': 'z',
        'kind': 'zone',
        'label': 'Estrade centrale',
        'shape': 'rectangle',
        'x': 12.0,
        'y': 8.0,
        'w': 3.0,
        'h': 2.0,
        'fixed': false,
      });
      await t.pumpWidget(
        Tableo(store: store, arrangementRunner: (p) async => arrangeProject(p)),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await choose(t, 'Mode de disposition', 'Tables en oblique');
      await t.tap(find.text('Disposer').last);
      await t.pumpAndSettle();
      expect(find.text('Disposition des tables en oblique'), findsOneWidget);
      expect(
        t
            .widget<TextField>(field('Inclinaison des tables (degrés)'))
            .controller!
            .text,
        '45',
      );
      await choose(t, 'Disposition des blocs', obliqueLayouts.last);
      await choose(t, 'Zone de référence (facultative)', 'Estrade centrale');
      await t.ensureVisible(find.text('Enregistrer').last);
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Appliquer'));
      await t.pumpAndSettle();
      expect(store.saved['arrangementMode'], 'Oblique');
      expect(store.saved['obliqueSettings']['reference'], 'z');
      expect(store.saved['obliqueSettings']['angle'], 45.0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Oversized table warning can cancel without moving the plan', (
    t,
  ) async {
    desktop(t);
    final store = SnapshotStore()..saved = obliquePlan(count: 1);
    tables(store.saved).single['w'] = 100.0;
    final original = clone(store.saved);
    await t.pumpWidget(
      Tableo(store: store, arrangementRunner: (p) async => arrangeProject(p)),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Aménager la salle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Réorganiser le mobilier existant'));
    await t.pumpAndSettle();
    await choose(t, 'Mode de disposition', 'Tables en oblique');
    await t.tap(find.text('Disposer').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Enregistrer').last);
    await t.tap(find.text('Enregistrer').last);
    await t.pumpAndSettle();
    expect(find.text('Tables non intégrées à la disposition'), findsOneWidget);
    expect(find.textContaining('trop longue'), findsOneWidget);
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    expect(tables(store.saved), tables(original));
    expect(store.saved['arrangementMode'], original['arrangementMode']);
    expect(t.takeException(), isNull);
  });
}
