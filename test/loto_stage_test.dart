import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/goal_layout.dart';

import 'arrangement_start_test.dart' show room, table;

Json zone(String name, double x, double y, double w, double h) => {
  'kind': 'zone',
  'label': name,
  'id': name,
  'zoneExclusion': 'Oui',
  'x': x,
  'y': y,
  'w': w,
  'h': h,
};
Json fixture(Json stage) {
  final p = room(start: 'Haut gauche')
    ..['activities'] = ['Loto']
    ..['arrangementMode'] = 'Standard';
  p['items'] = <Json>[stage, table('T1'), table('T2')];
  return p;
}

void main() {
  test(
    'Explicit stage overrides saved and named zones, including after reload',
    () {
      final old = zone('Scène', 0, 0, 8, 2);
      final p = fixture(old)..['audienceSettings'] = {'scene': 'Scène'};
      final podium = zone('Podium', 0, 0, 2, 7)..['stage'] = 'Oui';
      rows(p, 'items').add(podium);
      expect(lotoVertical(clone(p)), false);
      expect(defaultStageId(p, [old, podium], 'Scène'), 'Podium');
      old['stage'] = 'Oui';
      saveStageChoice(p, old);
      expect(podium['stage'], 'Non');
      expect(lotoVertical(p), true);
      old['stage'] = 'Non';
      expect(lotoStage(p), isNull);
    },
  );
  for (final top in [true, false]) {
    test('Stage gap in simulation and arrangement top=$top', () {
      final stage = zone('Podium', 0, 0, top ? 12 : 2, top ? 2 : 9)
        ..['stage'] = 'Oui'
        ..['stageGap'] = 1.15;
      final p = fixture(stage);
      for (final t in tables(p)) {
        t['sides'] = 'Longs côtés';
      }
      final trial = simulateTables(p, 1.8, .8, 6, 12);
      arrange(p);
      expect(rows(trial, 'tables'), isNotEmpty);
      for (final t in [...tables(p), ...rows(trial, 'tables')]) {
        expect(unplacedTable(p, t), false);
        expect(number(t[top ? 'y' : 'x']), greaterThanOrEqualTo(3.14999));
      }
      final near = {
        ...tables(p).first,
        'x': top ? 4.0 : 2.0,
        'y': top ? 2.0 : 4.0,
      };
      expect(barrierComfortConflict(p, near, stage), true);
      stage['stageGap'] = 0;
      expect(barrierComfortConflict(p, near, stage), false);
    });
    test('Loto stage top=$top and manual override', () {
      final p = fixture(zone('Scene', 0, 0, top ? 8 : 2, top ? 2 : 8));
      for (final manual in [false, true]) {
        if (manual) p['lotoDirection'] = top ? 'Horizontales' : 'Verticales';
        final trial = simulateTables(p, 1.8, .8, 6, 12);
        expect(rows(trial, 'tables'), isNotEmpty);
        arrange(p);
        for (final t in [...tables(p), ...rows(trial, 'tables')]) {
          expect(t['h'] > t['w'], top != manual);
        }
      }
    });
  }
  test('No stage or other activity retains current direction', () {
    final p = fixture(zone('Bar', 0, 0, 8, 2));
    arrange(p);
    expect(tables(p).first['w'], 1.8);
    p['activities'] = ['Repas'];
    rows(p, 'items').first['label'] = 'Scène';
    arrange(p);
    expect(tables(p).first['w'], 1.8);
  });
  test('Joined rows clear the bar and leave room for seats', () {
    final p = fixture(zone('Scene', 0, 0, 2.4, 7.5));
    p['room']['width'] = 15.0;
    p['room']['height'] = 7.5;
    p['items'] = <Json>[
      rows(p, 'items').first,
      zone('WC', 4.2, 0, 1, 1),
      zone('WC2', 6, 0, 1, 1),
      zone('bar', 8.5, 0, 6.5, 1.3),
      zone('Sapin', 14, 1.8, 1, 1),
      zone('Entrée', 14, 4.2, 1, 1.4)..['kind'] = 'entry',
      for (var i = 0; i < 12; i++)
        table('T${i + 8}')..['sides'] = 'Longs côtés',
    ];
    arrange(p);
    final items = rows(p, 'items');
    final inside = tables(p).where((t) => !unplacedTable(p, t)).toList();
    final geo = PlanGeometry(p, items);
    final clusters = {for (final t in inside) geo.root(t['id'])};
    expect(
      inside.length,
      12,
      reason: inside.map((t) => [t['x'], t['y']]).toString(),
    );
    expect(
      clusters.length,
      2,
      reason: inside.map((t) => [t['x'], t['y']]).toString(),
    );
    for (final t in inside) {
      expect(fits(p, t, items, geometry: geo), true);
    }
  });
}
