import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'mixed_furniture_ui_test.dart' show field, save;

void main() {
  testWidgets(
    'Reservation counts include companions without applying mobility to the entire group',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['groups'] = <Json>[];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tap(find.text('Réservations').first);
      await t.pumpAndSettle();
      await t.tap(find.text('+ Groupe'));
      await t.pumpAndSettle();
      Future<void> enter(String label, String text) async {
        final input = field(label);
        await t.ensureVisible(input);
        await t.enterText(input, text);
        await t.pumpAndSettle();
      }

      await enter('Nom du groupe ou du référent', 'Groupe test');
      await enter('Nombre de personnes', '6');
      await enter('Personnes en fauteuil roulant', '1');
      await enter('Personnes avec un autre besoin de mobilité', '2');
      await enter('Nombre d’accompagnants', '4');
      await save(t);
      expect(rows(store.saved, 'groups'), isEmpty);
      expect(find.textContaining('Réduisez les quantités'), findsOneWidget);
      await enter('Nombre d’accompagnants', '2');
      await save(t);
      final g = rows(store.saved, 'groups').single;
      expect(g['count'], 6);
      expect(reservationMobility(g), (wheelchairs: 1, other: 2, companions: 2));
      expect(reservationSpecialNeeds(g), contains('Accompagnants : 2'));
      expect(individualSeat(g, 5)['need'], '');
      expect(groupHasPmr(g), true);
      expect(g.keys.any((key) => key.startsWith('_mobility')), false);
      validateProject(store.saved);
      await t.ensureVisible(find.text('Modifier').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Modifier').first);
      await t.pumpAndSettle();
      expect(
        t
            .widget<TextField>(field('Personnes en fauteuil roulant'))
            .controller!
            .text,
        '1',
      );
      expect(
        t.widget<TextField>(field('Nombre d’accompagnants')).controller!.text,
        '2',
      );
      await enter('Personnes avec un autre besoin de mobilité', '0');
      await save(t);
      expect(reservationMobility(rows(store.saved, 'groups').single), (
        wheelchairs: 1,
        other: 0,
        companions: 2,
      ));
      expect(t.takeException(), isNull);
    },
  );
  test(
    'Preserve manual seat identities and pinned places, resize and clear',
    () {
      final g = rows(demoProject(), 'groups').first;
      g['count'] = 6;
      g['seats'] = [for (var i = 0; i < 6; i++) individualSeat(g, i)];
      g['seats'][4].addAll({
        'name': 'Marie',
        'need': 'Fauteuil',
        'table': 'A',
        'slot': 2,
      });
      g['seats'][5]['companion'] = '5';
      setReservationMobility(g, (wheelchairs: 1, other: 1, companions: 2));
      expect(individualSeat(g, 4)['need'], 'Fauteuil');
      expect(individualSeat(g, 4)['name'], 'Marie');
      expect(individualSeat(g, 4)['table'], 'A');
      expect(individualSeat(g, 4)['slot'], 2);
      expect(individualSeat(g, 5)['companion'], '5');
      resizeReservation(g, 4);
      setReservationMobility(g, (wheelchairs: 1, other: 0, companions: 2));
      expect(reservationMobility(g), (wheelchairs: 1, other: 0, companions: 2));
      setReservationMobility(g, (wheelchairs: 0, other: 0, companions: 0));
      expect(groupHasPmr(g), isFalse);
      expect(reservationSpecialNeeds(g), isEmpty);
      expect(
        mobilityCountError(3, (wheelchairs: 0, other: 0, companions: 1)),
        isNotNull,
      );
    },
  );
  test('Legacy group flag indicates one need and one companion only', () {
    final g = <String, dynamic>{
      'needs': 'Fauteuil',
      'count': 8,
      'companion': 'Oui',
    };
    expect(reservationMobility(g), (wheelchairs: 1, other: 0, companions: 1));
    expect(individualSeat(g, 1)['need'], '');
    expect(individualSeat(g, 7)['need'], '');
  });
}
