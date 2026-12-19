import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_library.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'mixed_furniture_ui_test.dart' show choose, save;
import 'joining_test.dart' show table;

void main() {
  test('Door access includes seat depth, PMR and full inward swing', () {
    final p = newProject('Essai');
    p['comfort'] = {
      ...comfortableDefaults(p),
      'aisleWidth': .9,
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
    };
    final t = table('T', 4, 1.5);
    p['items'] = [door, t];
    for (final hinge in ['gauche', 'droite']) {
      door['opening'] = 'Extérieur $hinge';
      door['doorPmr'] = 'Non';
      expect(barrierComfortConflict(p, t, door), false);
      door['doorPmr'] = 'Oui';
      expect(barrierComfortConflict(p, t, door), true);
      t['y'] = 2.05;
      expect(barrierComfortConflict(p, t, door), false);
      door['opening'] = 'Intérieur $hinge';
      expect(barrierComfortConflict(p, t, door), true);
      t['y'] = 3.05;
      expect(barrierComfortConflict(p, t, door), false);
      t['y'] = 1.5;
    }
    final copy = rows(roomTemplate(p), 'items').single;
    expect(copy['doorPmr'], 'Oui');
    expect(copy['opening'], 'Intérieur droite');
    door.addAll({'x': 11.6, 'y': 3.0, 'w': .4, 'h': 1.0});
    final chair = <String, dynamic>{
      'kind': 'chair',
      'x': 9.55,
      'y': 3.1,
      'w': .5,
      'h': .5,
    };
    expect(doorAccessConflict(p, chair, door), true);
    door['opening'] = 'Extérieur droite';
    expect(doorAccessConflict(p, chair, door), false);
  });
  testWidgets(
    'Door properties remember PMR access and opening independently of label',
    (t) async {
      desktop(t);
      final store = SnapshotStore()..saved = newProject('Essai');
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final add = find.byKey(const ValueKey('plan-tool-add'));
      await t.ensureVisible(add);
      await t.pumpAndSettle();
      await t.tap(add);
      await t.pumpAndSettle();
      await t.tap(find.text('Porte').last);
      await t.pumpAndSettle();
      await choose(t, 'Sens d’ouverture de la porte', 'Intérieur gauche');
      final check = find.byKey(const ValueKey('door-pmr'));
      await t.ensureVisible(check);
      await t.pumpAndSettle();
      await t.tap(check);
      await t.pumpAndSettle();
      await save(t);
      final door = rows(store.saved, 'items').single;
      expect(door['doorPmr'], 'Oui');
      expect(door['opening'], 'Intérieur gauche');
      final pt = t.getCenter(find.byKey(ValueKey('plan-item-${door['id']}')));
      await t.tapAt(pt);
      await t.pump(const Duration(milliseconds: 90));
      await t.tapAt(pt);
      await t.pumpAndSettle();
      expect(t.widget<CheckboxListTile>(check).value, true);
      await t.ensureVisible(check);
      await t.pumpAndSettle();
      await t.tap(check);
      await t.pumpAndSettle();
      await save(t);
      expect(rows(store.saved, 'items').single['doorPmr'], 'Non');
    },
  );
}
