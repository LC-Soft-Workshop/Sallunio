import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/plan_export.dart';
import 'package:tableo/main.dart' show Tableo;

import 'attributions_test.dart' show SnapshotStore, desktop;

import 'joining_test.dart' show plan, table;

Json group(String id, int count, {bool pmr = false}) => {
  'id': id,
  'name': id,
  'count': count,
  'meal': 'Normal',
  'needs': '',
  'allergy': '',
  'locked': false,
  'alloc': <Json>[],
  'seats': [
    for (var i = 0; i < count; i++)
      {'number': i + 1, 'need': pmr && i == 0 ? 'Fauteuil' : ''},
  ],
};

Json fixture(List<Json> items, List<Json> groups) {
  final p = plan(items, 'Petits côtés');
  p['room'] = {'width': 30.0, 'height': 20.0};
  p['comfort'] = {...comfortableDefaults(p), 'seatWidth': .6, 'wallGap': .5};
  p['groups'] = groups;
  return p;
}

void main() {
  testWidgets('Loto screen draws the T2 hexagon at the aisle, not beside T3', (
    tester,
  ) async {
    desktop(tester);
    final store = SnapshotStore();
    final p = store.saved;
    p['room']['width'] = 16.0;
    p['room']['height'] = 9.0;
    p['room']['polygon'] = '';
    p['comfort'] = {...comfortableDefaults(p), 'preferMainAisles': 'Oui'};
    p['arrangementAisle'] = 'centre';
    p['items'] = [
      {
        'kind': 'zone',
        'label': 'Allée Centre',
        'id': 'centre',
        'x': 2.5,
        'y': 4.0,
        'w': 12.5,
        'h': 1.2,
        'shape': 'rectangle',
        'fixed': false,
      },
      for (var col = 0; col < 6; col++)
        for (var row = 0; row < 3; row++)
          table(
            'T${col * 3 + row + 1}',
            4 + col * 1.7,
            [2.2, 5.2, 7.0][row],
            w: .8,
            h: 1.8,
          )..['rotation'] = 90,
    ];
    p['groups'] = [
      {
        ...rows(p, 'groups').first,
        'needs': 'Fauteuil',
        'count': 12,
        'alloc': [
          {'table': 'T2', 'count': 6},
          {'table': 'T3', 'count': 6},
        ],
      },
    ];
    await tester.pumpWidget(Tableo(store: store));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byKey(const ValueKey('plan-item-T2')));
    final marker = find.byWidgetPredicate(
      (w) => w.key.toString().contains('pmr-marker-T2-'),
    );
    expect(marker, findsOneWidget);
    final center = tester.getCenter(marker);
    expect(box.contains(center), isTrue);
    expect(center.dy - box.top, lessThan(box.height / 3));
    expect(tester.takeException(), isNull);
  });
  for (final reference in ['alignment', 'marked', 'default', 'named']) {
    test('Loto T2 and T3: PMR faces the central aisle ($reference)', () {
      final t2 = table('T2', 4, 5.2, w: .8, h: 1.8)..['rotation'] = 90;
      final t3 = table('T3', 4, 7, w: .8, h: 1.8)..['rotation'] = 90;
      final g = group('G', 12, pmr: true)
        ..['alloc'] = [
          {'table': 'T2', 'count': 6},
          {'table': 'T3', 'count': 6},
        ];
      for (final seat in g['seats']) {
        seat['meal'] = 'Normal';
      }
      final aisle = <String, dynamic>{
        'kind': 'zone',
        'label': 'Allée Centre',
        'id': 'centre',
        'x': 2.5,
        'y': 4.0,
        'w': 12.5,
        'h': 1.2,
        'zoneFill': 'Hachures',
        'mainAisle': reference == 'marked' ? 'Oui' : 'Non',
      };
      final p = fixture(
        [
          t2,
          t3,
          aisle,
          {
            'kind': 'entry',
            'id': 'door',
            'x': 15.0,
            'y': 4.0,
            'w': 1.0,
            'h': 1.2,
          },
          for (var col = 0; col < 6; col++)
            for (var row = 0; row < 3; row++)
              if (col > 0 || row == 0)
                table(
                  'T${col * 3 + row + 1}',
                  4 + col * 1.7,
                  [2.2, 5.2, 7.0][row],
                  w: .8,
                  h: 1.8,
                )..['rotation'] = 90,
        ],
        [g],
      );
      p['room'] = {'width': 16.0, 'height': 9.0};
      if (reference == 'alignment' || reference == 'default') {
        p['arrangementAisle'] = 'centre';
      }
      if (reference == 'default') {
        p.remove('comfort');
      } else {
        p['comfort']['preferMainAisles'] = 'Oui';
      }
      final geo = PlanGeometry(p, rows(p, 'items'));
      final point = pmrMarkerPositions(p, t2, geo, 35.7).values.single;
      // The centre of a 90 cm space is farther from the end than a chair.
      expect(geo.capacity(t2), 5);
      expect(point.y, lessThan(1.8 * 35.7 / 3));
      expect(pmrMarkerPositions(p, t3, geo, 35.7), isEmpty);
      expect(pmrMarkerPositions(p, t2, geo, 100).values.single.y, lessThan(60));
      expect(mainAisleGuides(p).single.$1.y, closeTo(4.6, .001));
    });
  }
  test('Purple marker follows the closest real aisle seat and respects a pinned place', () {
    final t = table('T', 4, 5);
    final g = group('G', 2, pmr: true)
      ..['alloc'] = [
        {'table': 'T', 'count': 2},
      ];
    final aisle = <String, dynamic>{
      'kind': 'zone',
      'label': 'Allée',
      'id': 'aisle',
      'mainAisle': 'Oui',
      'x': 5.4,
      'y': 3.0,
      'w': 1.2,
      'h': .8,
    };
    final p = fixture([t, aisle], [g]);
    for (final seat in g['seats']) {
      seat['meal'] = 'Normal';
    }
    p['comfort']['preferMainAisles'] = 'Oui';
    final geo = PlanGeometry(p, rows(p, 'items'));
    final positions = pmrMarkerPositions(p, t, geo, 100);
    final point = positions.values.single;
    expect(point.x, greaterThan(120));
    expect(point.y, 7);
    expect(tablePeople(p, t, geo)[positions.keys.single]?['index'], 0);
    expect(
      planSvg(p),
      contains(planMarkerSvg('Mobilité / PMR', 0xff6a1b9a, point.x, point.y)),
    );
    g['seats'][0].addAll({'table': 'T', 'slot': 3});
    expect(pmrMarkerPositions(p, t, geo, 100).keys.single, 3);
    p['comfort']['preferMainAisles'] = 'Non';
    expect(pmrMarkerPositions(p, t, geo, 100), isEmpty);
  });
  test(
    'An ordinary group cannot consume the designated slot before a PMR group',
    () {
      final ordinary = group('Ordinary', 6), pmr = group('PMR', 1, pmr: true);
      final t = table('T', 4, 5, w: 3.6, capacity: 8)
        ..['adaptedPlaces'] = [
          {'slot': 4, 'width': .9, 'depth': 1.3},
        ];
      final chair = {
        ...table('C', 15, 5, w: .5, h: .5, capacity: 1),
        'kind': 'chair',
      };
      final p = fixture([t, chair], [ordinary, pmr]);
      allocate(p);
      expect(individualSeat(pmr, 0)['table'], 'T');
      expect(individualSeat(pmr, 0)['slot'], 4);
      expect(tablePeople(p, t)[4]?['group']['id'], 'PMR');
    },
  );
  test(
    'Standalone PMR spaces place each group beside its wheelchair member',
    () {
      final gs = [group('A', 4, pmr: true), group('B', 4, pmr: true)];
      final items = <Json>[];
      for (var i = 0; i < 3; i++) {
        items.add(table('T$i', 5.0 + i * 7, 6, w: 2.4));
        items.add({
          ...table('P$i', 3.9 + i * 7, 6, w: .9, h: 1.3, capacity: 1),
          'kind': 'pmr',
          'shape': 'emplacement PMR',
        });
      }
      final p = fixture(items, gs);
      allocate(p);
      for (var i = 0; i < 2; i++) {
        expect(individualSeat(gs[i], 0)['table'], 'P$i');
        expect(assignedTables(p, gs[i]).map((t) => t['id']).toSet(), {
          'P$i',
          'T$i',
        });
      }
      expect(occupancy(p, 'P2'), 0);
    },
  );
  test(
    'One adapted anchor does not scatter a whole group across adapted tables',
    () {
      final carole = group('Carole', 10, pmr: true);
      final brigitte = group('Brigitte', 10);
      final ts = [
        table('T6', 8, 3, w: 2.4),
        table('T7', 5.6, 3, w: 2.4),
        // Keep 3.5 m clear of the tabletop for wheelchair + aisle + chair.
        table('T8', 8, 7.3, w: 2.4),
        table('T9', 5.6, 7.3, w: 2.4),
        table('T10', 8, 11.6, w: 2.4),
      ];
      for (final t in [ts.first, ts.last]) {
        t['adaptedPlaces'] = [
          {'slot': 3, 'width': .9, 'depth': 1.3},
        ];
      }
      final p = fixture(ts, [carole, brigitte]);
      setReservationPreference(p, brigitte, carole['id'], 'near');
      allocate(p);
      expect(assignedTables(p, carole).map((t) => t['id']).toSet(), {
        'T6',
        'T7',
      });
      expect(assignedTables(p, brigitte).map((t) => t['id']).toSet(), {
        'T8',
        'T9',
      });
      expect(tablePeople(p, ts.first)[3]?['group']['id'], 'Carole');
      expect(tablePeople(p, ts.first)[3]?['seat']['need'], 'Fauteuil');
    },
  );

  test('Two PMR groups use two of three configured table places', () {
    final gs = [group('A', 1, pmr: true), group('B', 1, pmr: true)];
    final ts = [
      for (var i = 0; i < 3; i++)
        table('T$i', 3.0 + i * 6, 4, w: 2.4)
          ..['adaptedPlaces'] = [
            {'slot': 4, 'width': .9, 'depth': 1.3},
          ],
    ];
    final p = fixture(ts, gs);
    allocate(p);
    final used = <String>{};
    for (final g in gs) {
      final t = assignedTables(p, g).single;
      used.add(t['id']);
      expect(tablePeople(p, t)[4]?['group']['id'], g['id']);
    }
    expect(used.length, 2);
  });

  test(
    'Without adapted places a PMR person gets an existing end-side seat first',
    () {
      final t = table('T', 4, 5, w: 3.6, capacity: 12);
      final g = group('G', 4);
      g['seats'][3]['need'] = 'Mobilité réduite';
      final p = fixture([t], [g]);
      rows(p, 'items').add({
        'id': 'entry',
        'kind': 'entry',
        'label': 'Entrée PMR',
        'x': 9.0,
        'y': 3.0,
        'w': 1.0,
        'h': 1.0,
      });
      allocate(p);
      final people = tablePeople(p, t);
      final slot = people.indexWhere((person) => person?['index'] == 3);
      final positions = placeLabelPositions(
        PlanGeometry(p, rows(p, 'items')).view(t),
        effectiveCapacity(p, t),
        {},
      );
      expect(positions[slot].x, greaterThan(3));
      expect(positions[slot].y < 0, true); // Entry side, not a short table end.
      expect(people.whereType<Json>().length, 4);
    },
  );

  test('Mixed furniture allocation uses the declared adapted slot, never slot zero', () {
    final t = table('T', 4, 5, w: 2.4)
      ..['adaptedPlaces'] = [
        {'slot': 4, 'width': .9, 'depth': 1.3},
      ];
    final g = group('G', 1, pmr: true);
    final chair = {
      ...table('C', 15, 5, w: .5, h: .5, capacity: 1),
      'kind': 'chair',
    };
    final p = fixture([t, chair], [g]);
    allocate(p);
    expect(individualSeat(g, 0)['table'], 'T');
    expect(individualSeat(g, 0)['slot'], 4);
  });
}
