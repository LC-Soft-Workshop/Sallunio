import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/goal_layout.dart';

import 'loto_stage_test.dart' show zone, fixture;
import 'arrangement_start_test.dart' show table;

void main() {
  test(
    'Loto from bottom right with stage, bar, entrance and mixed lengths',
    () {
      final p = fixture(zone('Scène', 0, 0, 2.4, 7.5));
      p['room']['width'] = 15.0;
      p['room']['height'] = 7.5;
      p['arrangementCorner'] = 'Bas droite';
      p['mealService'] = 'Non';
      p['comfort'] = {
        ...comfortableDefaults(p),
        'sharedClearance': true,
        'seatDepth': .55,
        'wallGap': 1.45,
        'aisleWidth': .9,
      };
      p['items'] = [
        rows(p, 'items').first,
        zone('WC', 4.2, 0, 1, 1),
        zone('WC2', 6, 0, 1, 1),
        zone('bar', 8.5, 0, 6.5, 1.3),
        zone('Entrée', 14, 4.2, 1, 1.8)..['kind'] = 'entry',
        for (var j = 8; j < 40; j++)
          table('T$j', w: j < 30 ? 1.8 : 1.2)
            ..['sides'] = 'Longs côtés'
            ..['capacity'] = j < 30 ? 6 : 4,
      ];
      for (final compact in [false, true]) {
        final q = clone(p);
        q['comfort']['compactChairWall'] = compact;
        arrange(q);
        final inside = tables(q).where((t) => !unplacedTable(q, t)).toList();
        final clearance = inside
            .map((t) => 7.5 - number(t['y']) - number(t['h']))
            .reduce((a, b) => a < b ? a : b);
        expect(
          inside.length,
          12,
          reason: inside.map((t) => [t['label'], t['x'], t['y']]).toString(),
        );
        expect(clearance, closeTo(compact ? .95 : 1.45, .0001));
        for (final t in inside) {
          final bar = rows(q, 'items').firstWhere((z) => z['id'] == 'bar');
          expect(overlaps(envelope(comfortTable(q, t)), bar, .9), false);
          expect(fits(q, t, rows(q, 'items')), true);
        }
      }
    },
  );
  test('Simulation, normal seats and wheelchair reserves at a wall', () {
    final p = fixture(zone('Scène', 0, 0, 2, 9));
    p['comfort'] = {
      ...comfortableDefaults(p),
      'compactChairWall': true,
      'seatDepth': .5,
      'wallChairClearance': .42,
    };
    final a = table('A')
      ..['sides'] = 'Longs côtés'
      ..['x'] = 4.0
      ..['y'] = .92;
    expect(wallClearanceFits(p, a), true);
    a['y'] = .91;
    expect(wallClearanceFits(p, a), false);
    a['y'] = .92;
    a['adaptedPlaces'] = <Json>[
      {'slot': 0, 'width': .9, 'depth': 1.3},
      {'slot': 5, 'width': .9, 'depth': 1.3},
    ];
    expect(wallClearanceFits(p, a), false);
    final trial = simulateTables(p, 1.8, .8, 6, 12);
    expect(rows(trial, 'tables'), isNotEmpty);
    for (final t in rows(trial, 'tables')) {
      expect(wallClearanceFits(p, t), true);
    }
  });
}
