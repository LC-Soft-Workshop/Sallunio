import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

Json room({String start = 'Centre'}) {
  final p = demoProject();
  p['groups'] = <Json>[];
  p['items'] = <Json>[];
  p['room']['width'] = 12.0;
  p['room']['height'] = 9.0;
  p['room']['polygon'] = '';
  p['arrangementCorner'] = start;
  p['joining'] = 'Petits côtés';
  return p;
}

Json table(String id, {double w = 1.8, double h = .8}) => {
  'id': id,
  'label': id,
  'kind': 'table',
  'shape': 'rectangle',
  'x': 2.0,
  'y': 2.0,
  'w': w,
  'h': h,
  'capacity': 6,
  'fixed': false,
  'sides': 'Tous côtés',
  'seating': 'Chaises',
};

void main() {
  test('18 tables beside a partial aisle with a bar, door and entrance', () {
    final p = room(start: 'Haut gauche');
    p['room']['width'] = 16.0;
    p['arrangementAisle'] = 'centre';
    p['arrangementMode'] = 'Standard';
    Json block(
      String id,
      String kind,
      double x,
      double y,
      double w,
      double h,
    ) => {
      'kind': kind,
      'id': id,
      'label': id,
      'shape': 'rectangle',
      'x': x,
      'y': y,
      'w': w,
      'h': h,
      'fixed': true,
    };
    final aisle = block('centre', 'zone', 1, 3.98, 14.2, .91);
    p['items'] = [
      aisle,
      block('bar', 'zone', 9.5, 0, 6.5, 1.25),
      block('porte', 'door', 6, 0, 1, 1),
      block('entrée', 'entry', 15.2, 3.98, .8, 1),
      for (var i = 1; i <= 18; i++)
        table('T$i', w: .8, h: 1.8)..['sides'] = 'Longs côtés',
    ];
    p['layoutSelection'] = {
      'area': '',
      'models': [layoutModelKey(tables(p).first)],
    };
    expect(arrangeSelection(p), 0);
    expect(layoutSavedSettings(p, {'area': ''})['arrangementAisle'], 'centre');
    for (final t in tables(p)) {
      expect(fits(p, t, rows(p, 'items')), true);
      expect(overlaps(t, aisle), false);
      final y = number(t['y']);
      if ((y - 2.18).abs() < .00001 || (y - 4.89).abs() < .00001) continue;
      expect(
        tables(p).any(
          (a) =>
              joinedEdges(p, t, a) != null &&
              (number(a['x']) - number(t['x'])).abs() < .00001,
        ),
        true,
        reason: t.toString(),
      );
    }
  });
  for (final horizontal in [true, false]) {
    for (final corner in ['Haut gauche', 'Bas droite', 'Centre']) {
      test(
        'Columns start on both aisle edges, horizontal=$horizontal, $corner',
        () {
          final p = room(start: corner);
          p['room']['width'] = horizontal ? 16.0 : 9.0;
          p['room']['height'] = horizontal ? 9.0 : 16.0;
          p['wallSupport'] = 'Tous les murs';
          p['arrangementAisle'] = 'aisle';
          final aisle = <String, dynamic>{
            'kind': 'zone',
            'shape': 'rectangle',
            'id': 'aisle',
            'label': 'Allée Centre',
            'x': horizontal ? 1.0 : 3.97,
            'y': horizontal ? 3.97 : 1.0,
            'w': horizontal ? 14.0 : .91,
            'h': horizontal ? 0.91 : 14.0,
            'fixed': false,
          };
          p['items'] = [
            aisle,
            for (var i = 1; i <= 12; i++)
              table('T$i', w: horizontal ? 0.8 : 1.8, h: horizontal ? 1.8 : .8)
                ..['sides'] = 'Longs côtés',
          ];
          expect(arrange(p), 0);
          final positions = tables(p)
              .map((t) => number(t[horizontal ? 'y' : 'x']))
              .toList();
          expect(positions, contains(closeTo(2.17, .00001)));
          expect(positions, contains(closeTo(4.88, .00001)));
          for (final t in tables(p)) {
            expect(
              number(t[horizontal ? 'y' : 'x']),
              anyOf([
                for (final v in [.37, 2.17, 4.88, 6.68]) closeTo(v, .00001),
              ]),
            );
            expect(overlaps(t, aisle), false);
            expect(fits(p, t, rows(p, 'items')), true);
          }
        },
      );
    }
  }
  test('Aisle alignment respects clearance, doors and fixed items', () {
    final p = room(start: 'Haut gauche');
    p['joining'] = 'Aucun';
    p['arrangementAisle'] = 'aisle';
    final aisle = <String, dynamic>{
      'kind': 'zone',
      'id': 'aisle',
      'label': 'Allée',
      'x': 0.0,
      'y': 4.0,
      'w': 12.0,
      'h': 1.0,
      'mainAisle': 'Oui',
    };
    final fixed = table('fixed')
      ..['fixed'] = true
      ..['x'] = 1.0
      ..['y'] = 1.0;
    final door = {...aisle, 'id': 'door', 'kind': 'door', 'y': 5.0, 'w': 2.0}
      ..remove('mainAisle');
    final before = clone(fixed);
    p['items'] = [aisle, fixed, door, table('t')..['sides'] = 'Longs côtés'];
    expect(arrange(p), 0);
    expect(fixed, before);
    final t = tables(p).last;
    expect(number(t['y']), anyOf(closeTo(2.65, .00001), closeTo(5.55, .00001)));
    expect(fits(p, t, rows(p, 'items')), true);
  });

  for (final corner in [
    'Haut gauche',
    'Haut droite',
    'Bas gauche',
    'Bas droite',
  ]) {
    test(
      '$corner fills the chosen side across a central aisle before the opposite side',
      () {
        final p = room(start: corner);
        p['room']['width'] = 30.0;
        p['wallSupport'] = 'Haut + bas';
        p['comfort'] = {...comfortableDefaults(p), 'seatWidth': .6};
        final aisle = <String, dynamic>{
          'id': 'aisle',
          'kind': 'zone',
          'label': 'Allée principale',
          'shape': 'rectangle',
          'x': 0.0,
          'y': 4.2,
          'w': 30.0,
          'h': .9,
          'mainAisle': 'Oui',
          'fixed': false,
        };
        p['items'] = [
          for (var i = 1; i <= 3; i++)
            table('T$i', w: .8, h: 1.8)..['sides'] = 'Longs côtés',
          aisle,
        ];
        final beforeAisle = clone(aisle);
        expect(arrange(p), 0);
        final ts = tables(p);
        expect(number(ts[1]['x']), closeTo(number(ts[0]['x']), .000001));
        expect(number(ts[2]['x']), closeTo(number(ts[0]['x']), .000001));
        expect(ts.any((t) => number(t['y']) < 4.2), true);
        expect(ts.any((t) => number(t['y']) >= 5.1), true);
        for (final t in ts) {
          expect(fits(p, t, rows(p, 'items')), true);
          expect(overlaps(t, aisle), false);
        }
        expect(rows(p, 'items').last, beforeAisle);
        expect(issues(p), isEmpty);
      },
    );
  }
  test(
    'Boundary roundoff is accepted but a real seating overflow is rejected',
    () {
      final p = room();
      final t = table('edge');
      t['x'] = .6;
      t['y'] = 8 - (8 - .55 - .8) - .8;
      expect(number(t['y']) - .55, lessThan(0));
      expect(fits(p, t, []), true);
      t['y'] = .549;
      expect(fits(p, t, []), false);
    },
  );

  for (final start in ['Bas gauche', 'Bas droite']) {
    test(
      '$start keeps mixed tables and seating envelopes inside with no spatial alert',
      () {
        final p = room(start: start);
        p['items'] = [
          for (var i = 0; i < 15; i++)
            table('T$i', w: i < 10 ? 1.8 : 1.2, h: i < 10 ? .8 : .75),
        ];
        expect(arrange(p), 0);
        final geometry = PlanGeometry(p, rows(p, 'items'));
        for (final t in tables(p)) {
          expect(
            fits(p, t, rows(p, 'items'), geometry: geometry),
            true,
            reason: t['label'],
          );
        }
        expect(issues(p), isEmpty);
      },
    );
  }

  test(
    'Centre begins at exact room centre and preserves fixed/service positions',
    () {
      final p = room();
      final fixed = table('fixed')
        ..['fixed'] = true
        ..['x'] = .6
        ..['y'] = .6;
      final service = table('service')
        ..['capacity'] = 0
        ..['x'] = 9.5
        ..['y'] = 7.5;
      p['items'] = [table('first'), table('second'), fixed, service];
      final beforeFixed = clone(fixed), beforeService = clone(service);
      expect(arrange(p), 0);
      final first = tables(p).first;
      expect(number(first['x']) + number(first['w']) / 2, 6);
      expect(number(first['y']) + number(first['h']) / 2, 4.5);
      expect(joinedEdges(p, first, tables(p)[1]), isNotNull);
      expect(fixed, beforeFixed);
      expect(service, beforeService);
      validateProject(p);
    },
  );

  test('Centre avoids invisible central zone and places excess outside', () {
    final p = room();
    final zone = {
      'id': 'zone',
      'kind': 'zone',
      'label': '',
      'shape': 'rectangle',
      'x': 5.0,
      'y': 0.0,
      'w': 2.0,
      'h': 9.0,
      'fixed': true,
      'fill': 'Invisible',
    };
    p['items'] = [table('first'), table('second'), zone];
    expect(arrange(p), 0);
    expect(tables(p).every((t) => fits(p, t, rows(p, 'items'))), true);
    expect(tables(p).every((t) => !overlaps(t, zone)), true);
    p['room']['width'] = 1.0;
    p['room']['height'] = 1.0;
    expect(arrange(p), greaterThan(0));
    expect(tables(p).every((t) => unplacedTable(p, t)), true);
    expect(rows(p, 'items').last, zone);
  });
}
