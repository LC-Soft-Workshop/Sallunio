import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/goal_layout.dart';

import 'joining_test.dart' show plan, table;
import 'opposite_seating_test.dart' show booking;

void main() {
  test('Caroline leaves an opposite pair at the end of the second table', () {
    final a = table('T5', 3, 3, w: .8, h: 1.8),
        b = table('T6', 3, 4.8, w: .8, h: 1.8);
    final p = plan([a, b], 'Petits côtés')
      ..['activities'] = ['Loto']
      ..['groups'] = <Json>[
        {...booking(10), 'name': 'Caroline'},
      ];
    allocate(p);
    expect(tablePlaceLabels(p, b), [
      'Caroline',
      'Caroline',
      null,
      'Caroline',
      'Caroline',
      null,
    ]);
  });

  test('Rachid four followed by Choisy two plus one', () {
    final a = table('T11', 3, 3, w: .8, h: 1.8),
        b = table('T12', 3, 4.8, w: .8, h: 1.8);
    final p = plan([a, b], 'Petits côtés')
      ..['activities'] = ['Loto']
      ..['groups'] = <Json>[
        {...booking(3), 'name': 'Choisy', 'id': 'c'},
        {...booking(4), 'name': 'Rachid', 'id': 'r'},
      ];
    allocate(p);
    expect(tablePlaceLabels(p, b), [
      'Choisy',
      'Rachid',
      'Rachid',
      'Choisy',
      'Rachid',
      'Rachid',
    ]);
    expect(tablePlaceLabels(p, a), [null, null, 'Choisy', null, null, null]);
  });

  for (final vertical in [true, false]) {
    test('Two partial groups meet at the joint (vertical $vertical)', () {
      Json piece(String id, double pos) => table(
        id,
        vertical ? 3 : pos,
        vertical ? pos : 3,
        w: vertical ? 0.8 : 1.8,
        h: vertical ? 1.8 : .8,
      );
      final a = piece('A', 3), b = piece('B', 4.8);
      final p = plan([a, b], 'Petits côtés')
        ..['activities'] = ['Loto']
        ..['groups'] = [
          for (final id in ['A', 'B'])
            {
              ...booking(4),
              'name': id,
              'id': id,
              'alloc': [
                {'table': id, 'count': 4},
              ],
            },
        ];
      expect(tablePlaceLabels(p, a), [null, 'A', 'A', null, 'A', 'A']);
      expect(tablePlaceLabels(p, b), ['B', 'B', null, 'B', 'B', null]);
    });
  }
  test('Preview is isolated, respects obstacles and stops at goal', () {
    final barrier = {
      'id': 'zone',
      'kind': 'zone',
      'x': 5.0,
      'y': 0.0,
      'w': 1.0,
      'h': 9.0,
      'zoneExclusion': 'Oui',
    };
    final p = plan([table('original', 2, 2), barrier], 'Petits côtés')
      ..['room'] = {'width': 16.0, 'height': 9.0};
    final before = clone(p);
    final small = simulateTables(p, 1.8, .8, 6, 10);
    expect(rows(small, 'tables'), hasLength(2));
    expect(small['places'], 12);
    final full = simulateTables(p, 1.8, .8, 6, null);
    final capped = simulateTables(p, 1.8, .8, 6, null, available: 2);
    expect(rows(capped, 'tables'), hasLength(2));
    expect(rows(capped, 'base').any((i) => i['id'] == 'original'), true);
    expect(full['places'], greaterThan(12));
    final placed = rows(full, 'tables');
    for (final t in placed) {
      expect(overlaps(t, barrier), false);
      expect(placed.where((b) => b != t && overlaps(t, b)), isEmpty);
    }
    expect(simulateTables(p, 30, .8, 6, 10)['places'], 0);
    expect(p, before);
  });
}
