import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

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
        table('T8', 8, 7, w: 2.4),
        table('T9', 5.6, 7, w: 2.4),
        table('T10', 8, 11, w: 2.4),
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
