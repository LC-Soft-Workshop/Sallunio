import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/door_signs.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_library.dart';
import 'package:tableo/room_3d.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'door_plan_test.dart' show door;
import 'mixed_furniture_ui_test.dart' show field, save;
import 'parcours_ui_test.dart' show fonts;
import 'room_3d_test.dart' show capture;

void main() {
  test(
    'Door signs preserve the opening and PMR clearance through room exchange',
    () {
      final p = newProject('Essai');
      final item = door(0, 'Intérieur droite');
      final geometry = doorPlanGeometry(p, item);
      p['items'] = <Json>[item];
      for (final section in doorSigns.values) {
        for (final entry in section.entries) {
          item['doorSign'] = entry.key;
          item['label'] = '${entry.value.name} B';
          final copy = rows(
            decodeRoom(encodeRoom(roomTemplate(p))),
            'items',
          ).single;
          expect(copy['doorSign'], entry.key);
          expect(copy['label'], item['label']);
          expect(doorIcon(copy), entry.value.icon);
          expect(doorPlanGeometry(p, copy)!.clearance, geometry!.clearance);
          expect(copy['doorPmr'], 'Non');
          expect(copy['opening'], 'Intérieur droite');
        }
      }
    },
  );
  testWidgets(
    'Sign chosen at creation can be renamed and changed by double click',
    (t) async {
      desktop(t);
      final store = SnapshotStore()..saved = newProject('Essai');
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('plan-tool-add')));
      await tap(find.text('Porte').last);
      await tap(find.byType(DoorSignPicker));
      await tap(find.text('Sortie de secours').last);
      final label = field('Texte de l’écriteau');
      expect(t.widget<TextField>(label).controller!.text, 'Sortie de secours');
      await t.enterText(label, 'Sortie côté jardin');
      await t.pumpAndSettle();
      await save(t);
      final item = rows(store.saved, 'items').single;
      expect(item['doorSign'], 'emergency');
      expect(item['label'], 'Sortie côté jardin');
      final symbol = find.byKey(ValueKey('door-symbol-${item['id']}'));
      expect(t.widget<Icon>(symbol).icon, Icons.directions_run);
      final point = t.getCenter(symbol);
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 90));
      await t.tapAt(point);
      await t.pumpAndSettle();
      await tap(find.byType(DoorSignPicker));
      await t.scrollUntilVisible(
        find.text('Toilettes PMR'),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      await tap(find.text('Toilettes PMR').last);
      await save(t);
      final updated = rows(store.saved, 'items').single;
      expect(updated['doorPmr'], 'Non');
      expect(updated['label'], 'Toilettes PMR');
      expect(t.widget<Icon>(symbol).icon, Icons.accessible);
    },
  );
  testWidgets('Adjacent door signs render with opposite hinges', (t) async {
    desktop(t);
    if (const bool.fromEnvironment('QA3D')) await fonts(t);
    final p = newProject('Salle');
    p['items'] = <Json>[
      for (final (index, id) in [
        'emergency',
        'women',
        'men',
        'wc_pmr',
        'kitchen',
        'private',
      ].indexed)
        door(0, index.isEven ? 'Intérieur gauche' : 'Extérieur droite')
          ..addAll({
            'id': 'door$index',
            'x': .5 + index * 2,
            'doorSign': id,
            'label': doorSigns.values
                .firstWhere((s) => s.containsKey(id))[id]!
                .name,
          }),
    ];
    await t.pumpWidget(
      MaterialApp(
        home: RoomViewer(project: p, conflicts: const {}),
      ),
    );
    await t.pumpAndSettle();
    await capture(t, 'room3d-signs');
    expect(t.takeException(), isNull);
  });
}
