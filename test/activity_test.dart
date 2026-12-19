import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'guided_helpers.dart';

import 'ui_test.dart' show MemoryStore;
import 'attributions_test.dart' show desktop;

void main() {
  test('Market profile proposes one seated side and follows rotation', () {
    final p = demoProject();
    p['room'] = <String, dynamic>{
      ...p['room'],
      ...activityDefaults('Brocante'),
    };
    p['items'] = <Json>[];
    p['groups'] = <Json>[];
    final type = rows(p, 'types').first;
    type['capacity'] = 3;
    expect(addFurniture(p, [type]).placed, 1);
    final table = tables(p).single;
    expect(table['sides'], 'Un côté');
    expect(seatedEdges(table).keys, ['bottom']);
    expect(comfortableCapacity(table), 3);
    rotateTable(table, p);
    expect(seatedEdges(table).keys, ['left']);
    expect(mealsEnabled(p), false);
    expect(mealTotals(p), isEmpty);
    validateProject(clone(p));
  });
  for (final stock in [true, false]) {
    testWidgets('New event copies the room independently, stock $stock', (
      tester,
    ) async {
      desktop(tester);
      final old = demoProject(), store = MemoryStore([demoProject()]);
      final original = rows(store.projects.first, 'items');
      for (final kind in ['door', 'obstacle', 'zone']) {
        original.add({
          'id': uid(),
          'kind': kind,
          'label': kind,
          'shape': 'rectangle',
          'x': 4.0,
          'y': 0.0,
          'w': 1.0,
          'h': 1.0,
          'fixed': false,
          if (kind == 'zone') ...{'zoneExclusion': 'Non', 'zoneHeight': .9},
        });
      }
      final previousName = store.projects.first['name'];
      await tester.pumpWidget(Tableo(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Événement'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        'Marché Noël test',
      );
      await tester.ensureVisible(find.text('Marché de Noël').last);
      await tester.tap(find.text('Marché de Noël').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      await finishQuestionnaire(tester);
      await tester.tap(find.text('Définir la salle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Précédent').last);
      await tester.pumpAndSettle();
      expect(find.text('Marché Noël test'), findsOneWidget);
      expect(store.projects, hasLength(1));
      final picker = find.byType(DropdownButtonFormField<Json>);
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(previousName).last);
      await tester.pumpAndSettle();
      final copy = find.text('Reprendre le mobilier appartenant à la salle');
      await tester.ensureVisible(copy);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(
              find.ancestor(of: copy, matching: find.byType(CheckboxListTile)),
            )
            .value,
        isTrue,
      );
      if (!stock) {
        await tester.tap(copy);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Définir la salle'));
      await tester.pumpAndSettle();
      expect(find.text('Côtés assis par défaut'), findsNothing);
      expect(find.text('Prévoir des repas'), findsNothing);
      expect(find.text('Activité'), findsNothing);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(store.projects.length, 2);
      final copied = rows(store.projects.last, 'types');
      if (stock) {
        expect(copied, hasLength(1));
        expect(copied.single['source'], 'Salle');
        expect(
          copied.single['id'],
          isNot(rows(store.projects.first, 'types').first['id']),
        );
      } else {
        expect(copied, isEmpty);
      }
      expect(store.projects.last['room'], isNot(contains('_models')));
      final items = rows(store.projects.last, 'items');
      expect(items.map((i) => i['kind']), [
        'zone',
        'entry',
        'exit',
        'door',
        'obstacle',
        'zone',
      ]);
      expect(items.first['label'], 'Cuisine');
      expect(items.last['zoneExclusion'], 'Non');
      expect(items.last['zoneHeight'], .9);
      expect(
        items.any((i) => original.any((o) => o['id'] == i['id'])),
        isFalse,
      );
      expect(store.projects.last['room'], isNot(contains('_sourceItems')));
      expect(store.projects.last['joining'], 'Petits côtés');
      expect(store.projects.first['joining'], old['joining']);
      expect(store.projects.last['activity'], 'Marché de Noël');
      expect(store.projects.last['defaultSides'], 'Un côté');
      expect(store.projects.last['room']['defaultSides'], isNull);
      expect(store.projects.last['mealService'], 'Non');
      expect(rows(store.projects.last, 'groups'), isEmpty);
      await tester.ensureVisible(find.text(previousName));
      await tester.tap(find.text(previousName));
      await tester.pumpAndSettle();
      expect(find.text('T1\n0/6'), findsOneWidget);
      expect(
        rows(store.projects.first, 'groups').length,
        rows(old, 'groups').length,
      );
      expect(tester.takeException(), isNull);
    });
  }
  test('Meals belong to the event and survive changing rooms', () {
    final p = demoProject();
    p['room']['activity'] = 'Soirée repas';
    p['room']['mealService'] = 'Non';
    expect(eventActivity(p), 'Soirée');
    expect(mealsEnabled(p), false);
    p['mealService'] = 'Oui';
    expect(mealsEnabled(p), true);
    p['room'] = newProject('Autre salle')['room'];
    expect(mealsEnabled(p), true);
    p['mealService'] = 'Non';
    expect(mealsEnabled(p), false);
    expect(roomActivities, contains('Soirée'));
    expect(roomActivities, isNot(contains('Soirée repas')));
  });
  test(
    'Legacy room seating migrates to event and survives room replacement',
    () {
      final p = demoProject();
      p['room']['defaultSides'] = 'Un côté';
      p['room']['mealService'] = 'Non';
      migrateEventSettings(p);
      expect(p['defaultSides'], 'Un côté');
      expect(p['room']['defaultSides'], isNull);
      p['room'] = newProject('Autre')['room'];
      expect(eventSeatingSides(p), 'Un côté');
      expect(mealsEnabled(p), false);
      final type = rows(p, 'types').first..remove('sides');
      p['items'] = <Json>[];
      expect(addFurniture(p, [type]).placed, 1);
      expect(tables(p).single['sides'], 'Un côté');
    },
  );
}
