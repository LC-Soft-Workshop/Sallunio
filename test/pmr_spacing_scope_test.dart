import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/parcours.dart';

import 'joining_test.dart' show table, plan;
import 'parcours_test.dart' show market;

void main() {
  test('One PMR reservation and the main-aisle preference do not spread all 30 tables', () {
    final p = newProject('Salle fictive');
    p['room'] = {'width': 30.0, 'height': 9.0};
    p['arrangementCorner'] = 'Haut gauche';
    p['wallSupport'] = 'Haut + bas';
    p['joining'] = 'Petits côtés';
    p['comfort'] = {
      ...comfortableDefaults(p),
      'aisleWidth': .8,
      'pmrAisleWidth': 3.5,
      'tableGap': 1.8,
      'wallGap': 1.3,
      'seatDepth': .5,
      'seatWidth': .6,
      'preferMainAisles': 'Non',
    };
    p['groups'] = <Json>[];
    p['items'] = [
      {
        'id': 'aisle',
        'kind': 'zone',
        'label': 'Allée centrale',
        'shape': 'rectangle',
        'x': 0.0,
        'y': 4.2,
        'w': 30.0,
        'h': .9,
        'mainAisle': 'Oui',
        'fixed': false,
      },
      for (var i = 1; i <= 30; i++)
        table(
          'T$i',
          0,
          0,
          w: i <= 10 ? .8 : .6,
          h: i <= 10 ? 1.8 : 1.2,
          capacity: i <= 10 ? 6 : 4,
        ),
    ];
    final baseline = clone(p);
    expect(arrange(baseline), 0);
    p['comfort']['preferMainAisles'] = 'Oui';
    p['groups'] = [
      {
        'id': 'g',
        'name': 'PMR',
        'count': 1,
        'needs': 'Fauteuil',
        'meal': 'Normal',
        'allergy': '',
        'locked': false,
        'alloc': <Json>[],
      },
    ];
    expect(arrange(p), 0);
    expect(tables(p), tables(baseline));
    expect(eventCirculation(p), .8);
    expect(eventCirculation(p, pmr: true), 3.5);
  });

  test(
    'PMR clearance stays local to the table with an explicit adapted place',
    () {
      final a = table('A', 5, 5, w: 2.4), b = table('B', 15, 5, w: 2.4);
      final p = plan([a, b], 'Aucun');
      p['comfort'] = {
        ...comfortableDefaults(p),
        'aisleWidth': 1.0,
        'pmrAisleWidth': 2.0,
      };
      final before = barrierComfortBounds(p, b);
      a['adaptedPlaces'] = [
        {'slot': 0, 'width': .9, 'depth': 1.3},
      ];
      expect(tableCirculation(p, a), 2);
      expect(tableCirculation(p, b), 1);
      expect(barrierComfortBounds(p, b), before);
      expect(
        number(barrierComfortBounds(p, a)['h']),
        greaterThan(number(before['h'])),
      );
    },
  );

  test(
    'Changing a mobility reservation alone keeps the existing route current',
    () {
      final p = market(count: 8);
      p['comfort'] = comfortableDefaults(p);
      arrange(p);
      expect(parcoursCurrent(p), true);
      final signature = parcoursSignature(p);
      p['groups'] = [
        {
          'id': 'g',
          'name': 'PMR',
          'count': 1,
          'needs': 'Fauteuil',
          'meal': 'Normal',
          'allergy': '',
          'locked': false,
          'alloc': <Json>[],
        },
      ];
      expect(parcoursSignature(p), signature);
      expect(parcoursCurrent(p), true);
    },
  );
}
