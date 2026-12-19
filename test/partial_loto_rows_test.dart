import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

import 'loto_stage_test.dart' show zone, fixture;
import 'arrangement_start_test.dart' show table;

void main() {
  test('Partial third row in front of two doors leaves a clear aisle', () {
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
      zone('WC', 4.2, 0, 1, .4)
        ..['kind'] = 'door'
        ..['opening'] = 'Extérieur droite',
      zone('WC2', 6, 0, 1, .4)
        ..['kind'] = 'door'
        ..['opening'] = 'Extérieur gauche',
      zone('bar', 8.5, 0, 6.5, 1.3),
      zone('Entrée', 14, 4.2, 1, 1.8)..['kind'] = 'entry',
      for (var j = 8; j < 22; j++)
        table('T$j', h: j < 18 ? .8 : .6, w: j < 18 ? 1.8 : 1.2)
          ..['sides'] = 'Longs côtés'
          ..['capacity'] = j < 18 ? 6 : 4,
    ];
    p['comfort']['compactChairWall'] = true;
    arrange(p);
    final inside = tables(p).where((t) => !unplacedTable(p, t)).toList();
    expect(inside.any((t) => number(t['y']) < 2), true);
    final all = rows(p, 'items');
    final geo = PlanGeometry(p, all);
    for (final t in inside) {
      expect(fits(p, t, all, geometry: geo), true);
    }
    expect(inside.length, 14);
  });
}
