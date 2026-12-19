import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:tableo/domain.dart';
import 'package:tableo/goal_layout.dart';
import 'package:tableo/parcours.dart';

import 'joining_test.dart' show table, plan;
import 'pmr_group_cohesion_test.dart' show group, fixture;
import 'parcours_test.dart' show market;

void main() {
  for (final vertical in [false, true]) {
    test('Two wheelchairs use the open long edge, vertical=$vertical', () {
      final a = table(
        'A',
        5,
        5,
        w: vertical ? .8 : 1.8,
        h: vertical ? 1.8 : .8,
      );
      final b = {...a, 'id': 'B'};
      final g = group('Family', 4, pmr: true);
      g['seats'][1]['need'] = 'Fauteuil';
      g['alloc'] = [
        {'table': 'A', 'count': 4},
      ];
      final p = fixture([a, b], [g]);
      final gap = eventTableGap(p);
      b[vertical ? 'x' : 'y'] = 5 - .8 - gap;
      final geo = PlanGeometry(p, rows(p, 'items'));
      expect(geo.capacity(a), 4);
      expect(geo.bounds(a)['_pmrEdges'], [vertical ? 'right' : 'bottom']);
      expect(fits(p, a, rows(p, 'items')), true);
      expect(tablePeople(p, a, geo).whereType<Json>().length, 4);
      b[vertical ? 'x' : 'y'] = 5.8 + gap;
      expect(geo.bounds(a)['_pmrEdges'], [vertical ? 'left' : 'top']);
      expect(fits(p, a, rows(p, 'items')), true);
      b[vertical ? 'x' : 'y'] = 5.8 + gap - .1;
      expect(fits(p, a, rows(p, 'items')), false);
    });
  }
  test('Preview and arrangement plan for pending wheelchairs without editing the source', () {
    final g = group('Family', 4, pmr: true);
    g['seats'][1]['need'] = 'Fauteuil';
    final p = fixture([], [g]);
    final before = clone(p);
    final preview = simulateTables(p, 1.8, .8, 6, null, available: 3);
    expect(preview['pendingMobility'], 0);
    expect(preview['places'], 16);
    final goal = simulateTables(p, 1.8, .8, 6, 12, available: 3);
    expect(goal['places'], 16);
    expect(p, before);
    p['items'] = <Json>[
      table('A', 5, 5),
      table('B', 6.8, 5),
      table('C', 8.6, 5),
    ];
    arrangeSelection(p);
    expect(pendingMobility(p), 0);
  });
  test('Existing and pending reservations are considered on a draft', () {
    final a = table('A', 5, 5), b = table('B', 6.8, 5);
    final g = group('Family', 6, pmr: true);
    g['seats'][1]['need'] = 'Fauteuil';
    final p = fixture([a, b], [g]);
    for (final existing in [false, true]) {
      g['alloc'] = <Json>[
        if (existing) {'table': 'A', 'count': 6},
      ];
      reconcileMobility(p, {'A', 'B'});
      expect(occupancy(p, 'A') + occupancy(p, 'B'), 6);
      for (final t in [a, b]) {
        expect(
          occupancy(p, t['id']),
          lessThanOrEqualTo(effectiveCapacity(p, t)),
        );
      }
      expect(pendingMobility(p), 0);
    }
    g['locked'] = true;
    g['alloc'] = <Json>[
      {'table': 'A', 'count': 6},
    ];
    final before = clone(p);
    reconcileMobility(p, {'A', 'B'});
    expect(p, before);
  });
  test('Four 90 cm wheelchair spaces fit on two 180 cm sides', () {
    final a = table('A', 5, 5);
    final g = group('Family', 4);
    for (final s in g['seats']) {
      s['need'] = 'Fauteuil';
    }
    final p = fixture([a], [g]);
    allocate(p);
    final geo = PlanGeometry(p, rows(p, 'items'));
    expect(occupancy(p, 'A'), 4);
    expect(geo.capacity(a), 4);
    expect(adaptedPlaces(geo.view(a)).length, 4);
    final points = placeLabelPositions(geo.view(a), 4, {});
    expect(points.where((p) => p.y < 0).length, 2);
    expect(points.where((p) => p.y > .8).length, 2);
  });
  for (final vertical in [false, true]) {
    test(
      'Two assigned wheelchairs reduce six seats to four and reserve both side passages ($vertical)',
      () {
        final a = table(
          'A',
          5,
          5,
          w: vertical ? 0.8 : 1.8,
          h: vertical ? 1.8 : 0.8,
        );
        final b = {
          ...a,
          'id': 'B',
          'label': 'B',
          if (vertical) 'x': 9.2 else 'y': 9.2,
        };
        final c = {
          ...a,
          'id': 'C',
          'label': 'C',
          if (vertical) 'x': .8 else 'y': .8,
        };
        final g = group('Family', 4, pmr: true);
        g['seats'][1]['need'] = 'Fauteuil';
        g['alloc'] = [
          {'table': 'A', 'count': 4},
        ];
        final p = fixture([a, b, c], [g]);
        final geo = PlanGeometry(p, rows(p, 'items'));
        expect(geo.capacity(a), 4);
        expect(geo.capacity(b), 6);
        expect(adaptedPlaces(a), isEmpty);
        expect(tablePeople(p, a, geo).whereType<Json>().length, 4);
        final required = 1.3 + 1.5 + number(p['comfort']['seatDepth']);
        expect(tablePassageGap(p, a, b, geo), closeTo(required, .00001));
        expect(tablePassageGap(p, a, c, geo), closeTo(required, .00001));
        b[vertical ? 'x' : 'y'] = 5 + .8 + required - .01;
        expect(fits(p, a, rows(p, 'items')), false);
        expect(issues(p).any((s) => s.contains('passage inférieur')), true);
        b[vertical ? 'x' : 'y'] = 5 + .8 + required;
        expect(fits(p, a, rows(p, 'items')), true);
        g['alloc'] = <Json>[];
        expect(effectiveCapacity(p, a), 6);
        expect(
          tablePassageGap(p, a, b, PlanGeometry(p, rows(p, 'items'))),
          eventTableGap(p),
        );
      },
    );
  }
  test(
    'Allocation budgets PMR seats and does not double charge explicit spaces',
    () {
      final a = table('A', 5, 5);
      final g = group('G', 6, pmr: true);
      g['seats'][1]['need'] = 'Fauteuil';
      final p = fixture([a], [g]);
      allocate(p);
      expect(occupancy(p, 'A'), 4);
      expect(effectiveCapacity(p, a), 4);
      a['adaptedPlaces'] = [
        for (final n in [0, 2]) {'slot': n, 'width': .9, 'depth': 1.3},
      ];
      expect(effectiveCapacity(p, a), 4);
      allocate(p);
      expect(occupancy(p, 'A'), 4);
    },
  );
  test('One adapted side does not enlarge the opposite aisle', () {
    final a = table('A', 5, 5)
      ..['adaptedPlaces'] = [
        {'slot': 0, 'width': .9, 'depth': 1.3},
      ];
    final b = table('B', 5, 1);
    final c = table('C', 5, 9);
    final p = fixture([a, b, c], []);
    final geo = PlanGeometry(p, rows(p, 'items'));
    expect(tablePassageGap(p, a, b, geo), greaterThan(eventTableGap(p)));
    expect(tablePassageGap(p, a, c, geo), eventTableGap(p));
    b['adaptedPlaces'] = [
      {'slot': 4, 'width': .9, 'depth': 1.3},
    ];
    expect(
      tablePassageGap(p, a, b, PlanGeometry(p, rows(p, 'items'))),
      closeTo(4.1, .00001),
    );
  });
  test(
    'Existing PMR assignments keep their space after arranging along an aisle',
    () {
      final g = group('Family', 4, pmr: true);
      g['seats'][1]['need'] = 'Fauteuil';
      g['alloc'] = [
        {'table': 'A', 'count': 4},
      ];
      final a = table('A', 5, 5, w: .8, h: 1.8);
      final p = fixture(
        [
          a,
          table('B', 8, 5, w: .8, h: 1.8),
          table('C', 12, 5, w: .8, h: 1.8),
          {
            'kind': 'zone',
            'label': 'Allée',
            'id': 'aisle',
            'x': 0.0,
            'y': 4.0,
            'w': 30.0,
            'h': 1.2,
            'mainAisle': 'Oui',
            'shape': 'rectangle',
          },
        ],
        [g],
      );
      p['arrangementAisle'] = 'aisle';
      p['arrangementCorner'] = 'Haut gauche';
      expect(arrange(p), 0);
      expect(effectiveCapacity(p, a), 4);
      expect(occupancy(p, 'A'), 4);
      expect(issues(p).where((s) => s.contains('passage inférieur')), isEmpty);
      expect(number(a['y']), closeTo(2.2, .001));
    },
  );
  test('Numbered seat allocation also reserves PMR widths on a mixed plan', () {
    final a = table('A', 5, 5);
    final g = group('Family', 6, pmr: true);
    g['seats'][1]['need'] = 'Fauteuil';
    final p = fixture(
      [
        a,
        {...table('C', 14, 8, w: .5, h: .5, capacity: 1), 'kind': 'chair'},
      ],
      [g],
    );
    allocate(p);
    expect(occupancy(p, 'A'), 4);
    expect(effectiveCapacity(p, a), 4);
    expect(occupancy(p, 'C'), 1);
  });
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
