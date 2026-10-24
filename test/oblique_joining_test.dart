import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

import 'joining_test.dart' show table;
import 'oblique_tables_test.dart' show obliquePlan, obliqueOptions;

void main() {
  test(
    'Wall permission preserves parallel mirror rows and mixed-size junctions',
    () {
      final p = obliquePlan(count: 74);
      p['room']['width'] = 25.0;
      p['room']['height'] = 12.0;
      p['joining'] = 'Petits côtés';
      p['arrangementMode'] = 'Oblique';
      final source = tables(p);
      for (var i = 0; i < source.length; i++) {
        source[i]['usage'] = 'Stand / exposition';
        if (i >= 35) {
          source[i]['w'] = 1.2;
          source[i]['h'] = .6;
        }
      }
      arrangeObliqueTables(
        p,
        obliqueOptions(obliqueLayouts[1], wall: 'Tous les murs'),
      );
      final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
      final step = .8 + math.max(eventCirculation(p), eventExhibitorGap(p));
      for (final angle in [-45.0, 45.0]) {
        final block = placed.where((t) => number(t['angle']) == angle).toList();
        expect(block.length, greaterThan(3));
        final r = angle * math.pi / 180;
        final normals = block
            .map(
              (t) =>
                  -(number(t['x']) + number(t['w']) / 2) * math.sin(r) +
                  (number(t['y']) + number(t['h']) / 2) * math.cos(r),
            )
            .toList();
        final baseline = normals.reduce(math.min);
        for (final n in normals) {
          final row = (n - baseline) / step;
          expect(
            (row - row.round()).abs(),
            lessThan(.00001),
            reason: 'No individual wall snap may break a row',
          );
        }
      }
      for (var i = 0; i < placed.length; i++) {
        expect(obliqueTableFits(p, placed[i], placed), true);
        expect(
          fits(p, placed[i], tables(p)),
          true,
          reason:
              'Outside parked tables must not create false passage conflicts',
        );
        for (var j = i + 1; j < placed.length; j++) {
          expect(rotatedOverlap(placed[i], placed[j]), false);
        }
      }
    },
  );

  test('Mirror rows use stand comfort and fill mixed lengths continuously', () {
    final p = obliquePlan(count: 74);
    p['room']['width'] = 25.0;
    p['room']['height'] = 12.0;
    p['arrangementMode'] = 'Oblique';
    p['joining'] = 'Petits côtés';
    final all = tables(p);
    for (var i = 0; i < all.length; i++) {
      all[i]['usage'] = 'Stand / exposition';
      if (i >= 35) {
        all[i]['w'] = 1.2;
        all[i]['h'] = .6;
      }
    }
    arrangeObliqueTables(p, obliqueOptions(obliqueLayouts[1]));
    final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
    expect(placed.length, greaterThanOrEqualTo(35));
    expect(placed.any((t) => number(t['w']) == 1.2), true);
    expect(issues(p).where((m) => m.contains('passage inférieur')), isEmpty);
    for (var i = 0; i < placed.length; i++) {
      expect(obliqueTableFits(p, placed[i], placed), true);
      for (var j = i + 1; j < placed.length; j++) {
        expect(rotatedOverlap(placed[i], placed[j]), false);
      }
    }
    final near = placed.first;
    expect(
      obliquePairGap(p, near, near),
      math.max(eventCirculation(p), eventExhibitorGap(p)),
    );
  });

  test('A rotated U keeps its free passage between connected arms', () {
    final p = obliquePlan(count: 0)..['joining'] = 'Les deux';
    p['items'] = <Json>[
      table('A', 1, 1, w: .8, h: .8),
      table('B', 1.8, 1, w: .8, h: .8),
      table('C', 2.6, 1, w: .8, h: .8),
      table('D', 1, 1.8, w: .8, h: .8),
      table('E', 2.6, 1.8, w: .8, h: .8),
    ];
    for (final t in tables(p)) {
      final x = number(t['x']) + .4, y = number(t['y']) + .4;
      t['x'] = 10 + x * math.cos(math.pi / 4) - y * math.sin(math.pi / 4) - .4;
      t['y'] = 10 + x * math.sin(math.pi / 4) + y * math.cos(math.pi / 4) - .4;
      t['angle'] = 45.0;
    }
    final items = tables(p), geo = PlanGeometry(p, tables(p));
    expect(geo.sameAssembly(items[3], items[4]), true);
    expect(geo.internalContact(items[3], items[4]), false);
  });

  test('Both permitted sides fill contiguous stand blocks without false aisle alerts', () {
    final p = obliquePlan(count: 60);
    p['room']['width'] = 25.0;
    p['room']['height'] = 12.0;
    p['arrangementMode'] = 'Oblique';
    p['joining'] = 'Les deux';
    for (final t in tables(p)) {
      t['usage'] = 'Stand / exposition';
    }
    arrangeObliqueTables(p, obliqueOptions(obliqueLayouts.first));
    final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
    expect(placed.length, greaterThanOrEqualTo(30));
    expect(issues(p).where((m) => m.contains('passage inférieur')), isEmpty);
    for (var i = 0; i < placed.length; i++) {
      expect(obliqueTableFits(p, placed[i], placed), true);
      for (var j = i + 1; j < placed.length; j++) {
        expect(rotatedOverlap(placed[i], placed[j]), false);
      }
    }
  });
  test('Rotated junctions honor sides, custom spacing and blocked seats', () {
    final a = table('A', 5, 5)..['angle'] = 45.0;
    final b = table('B', 0, 0, w: 1.2, h: .6)..['angle'] = 45.0;
    final p = obliquePlan(count: 0)..['joining'] = 'Petits côtés';
    p['joinGap'] = .6;
    final offset = .9 + .6 + .6;
    b['x'] = 5.9 + offset * math.cos(math.pi / 4) - .6;
    b['y'] = 5.4 + offset * math.sin(math.pi / 4) - .3;
    p['items'] = <Json>[a, b];
    expect(joinedEdges(p, a, b), ('right', 'left'));
    expect(joinedEdges(p, b, a), ('left', 'right'));
    final geometry = PlanGeometry(p, [a, b]);
    expect(geometry.blocked['A'], contains('right'));
    expect(geometry.blocked['B'], contains('left'));
    p['joining'] = 'Grands côtés';
    expect(joinedEdges(p, a, b), isNull);
    p['joining'] = 'Petits côtés';
    p['joinGap'] = .2;
    expect(joinedEdges(p, a, b), isNull);
  });

  test(
    'Oblique stands respect permitted end junctions and keep real aisles',
    () {
      for (final layout in obliqueLayouts) {
        Json sample(String joining) {
          final p = obliquePlan(count: 60);
          p['room']['width'] = 25.0;
          p['room']['height'] = 12.0;
          p['arrangementMode'] = 'Oblique';
          p['joining'] = joining;
          for (final t in tables(p)) {
            t['usage'] = 'Stand / exposition';
          }
          arrangeObliqueTables(p, obliqueOptions(layout));
          return p;
        }

        final separate = sample('Aucun');
        final joined = sample('Petits côtés');
        final placed = tables(joined)
            .where((t) => !unplacedTable(joined, t))
            .toList();
        final before = tables(separate)
            .where((t) => !unplacedTable(separate, t))
            .length;
        expect(placed.length, greaterThanOrEqualTo(before * 1.5));
        final geo = PlanGeometry(joined, placed);
        expect(
          placed.any(
            (a) =>
                placed.any((b) => a != b && joinedEdges(joined, a, b) != null),
          ),
          true,
        );
        for (var i = 0; i < placed.length; i++) {
          expect(
            obliqueTableFits(joined, placed[i], placed),
            true,
            reason: placed[i].toString(),
          );
          for (var j = i + 1; j < placed.length; j++) {
            expect(rotatedOverlap(placed[i], placed[j]), false);
          }
        }
        expect(
          issues(joined).where((m) => m.contains('passage inférieur')),
          isEmpty,
        );
        expect(geo.capacity(placed.first), 0);
      }
    },
  );
}
