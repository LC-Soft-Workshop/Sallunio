import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

import 'joining_test.dart' show plan, table;

Json barrier(String kind, double x, double y, double w, double h) => {
  'id': 'barrier',
  'kind': kind,
  'label': kind,
  'shape': 'rectangle',
  'x': x,
  'y': y,
  'w': w,
  'h': h,
};

Json fixture(Json t, String joining) {
  final p = plan([t], joining);
  p['room'] = {'width': 30.0, 'height': 30.0};
  p['comfort'] = {
    ...comfortableDefaults(p),
    'wallGap': .5,
    'seatDepth': .6,
    'aisleWidth': .8,
    'pmrAisleWidth': 1.1,
    'exhibitorGap': 1.8,
    'parcoursWallGap': .7,
  };
  p['groups'] = <Json>[];
  return p;
}

void main() {
  for (final kind in ['zone', 'obstacle', 'door', 'entry', 'exit']) {
    test(
      '$kind cannot occupy seats or circulation beside the kitchen table',
      () {
        final t = table('T1', 10, 10), p = fixture(t, 'Petits côtés');
        final b = barrier(kind, 10, 9.2, 1.8, .7);
        expect(overlaps(t, b), false);
        expect(fits(p, t, [b]), false);
        b['y'] = 7.6; // Exactly .6 seat + .8 passage before the table.
        b['h'] = 1.0;
        expect(fits(p, t, [b]), true);
        p['items'] = [
          t,
          {...b, 'y': 9.2, 'h': .7},
        ];
        expect(
          issues(p).any((s) => s.contains('espace de confort occupé')),
          true,
        );
      },
    );
  }

  test('Bar and WC reserve the aisle even at joinable ends', () {
    final t = table('T32', 10, 10, w: 1.2, capacity: 4),
        p = fixture(t, 'Petits côtés');
    final bar = barrier('zone', 11.2, 10, 3, 1)..['label'] = 'Bar';
    expect(fits(p, t, [bar]), isFalse);
    bar['x'] = 12.0;
    expect(fits(p, t, [bar]), isTrue);
    bar['x'] = 11.99;
    expect(fits(p, t, [bar]), isFalse);
    bar['x'] = 11.2;
    bar['stage'] = 'Oui';
    expect(fits(p, t, [bar]), isTrue);
    bar.remove('stage');
    p['arrangementAisle'] = bar['id'];
    expect(fits(p, t, [bar]), isTrue);
  });

  test('Only permitted junction sides can touch an aisle, never physically overlap', () {
    final t = table('T1', 10, 10), p = fixture(t, 'Aucun');
    final end = barrier('zone', 11.8, 10, 1, .8);
    p['arrangementAisle'] = end['id'];
    expect(fits(p, t, [end]), false);
    p['joining'] = 'Petits côtés';
    expect(fits(p, t, [end]), true);
    end['x'] = 11.79;
    expect(fits(p, t, [end]), false);
    final side = barrier('zone', 10, 10.8, 1.8, 1);
    expect(fits(p, t, [side]), false);
    p['joining'] = 'Grands côtés';
    expect(fits(p, t, [side]), true);
    end['x'] = 11.8;
    expect(fits(p, t, [end]), false);
  });

  test('Stands preserve exhibitor and visitor space on their free sides', () {
    final t = table('T1', 10, 10)..['usage'] = 'Stand / exposition';
    final p = fixture(t, 'Petits côtés');
    final b = barrier('obstacle', 10, 11.4, 1.8, 1);
    expect(fits(p, t, [b]), false);
    b['y'] = 11.7; // Half the back-to-back exhibitor spacing: .9 m.
    expect(fits(p, t, [b]), true);
    p['comfort']['aisleWidth'] = 1.2;
    expect(fits(p, t, [b]), false);
    b['y'] = 12.0;
    expect(fits(p, t, [b]), true);
  });

  test('Rotation carries the free sides and seat clearance with the table', () {
    final t = table('T1', 10, 10)..['angle'] = 45.0;
    final p = fixture(t, 'Petits côtés');
    // A small barrier in local table coordinates, then rotated around its centre.
    Json local(double x, double y) {
      final cx = 10.9, cy = 10.4, r = pi / 4;
      return barrier(
        'door',
        cx + x * cos(r) - y * sin(r) - .1,
        cy + x * sin(r) + y * cos(r) - .1,
        .2,
        .2,
      )..['angle'] = 45.0;
    }

    expect(fits(p, t, [local(0, -.7)]), false);
    expect(obliqueTableFits(p, t, [local(0, -.7)]), false);
    expect(fits(p, t, [local(0, -2)]), true);
    expect(fits(p, t, [local(1, 0)]), true);
    expect(fits(p, t, [local(.99, 0)]), false);
  });

  test('Aménageable areas and annotations keep their non-blocking role', () {
    final t = table('T1', 10, 10), p = fixture(t, 'Aucun');
    final a = barrier('zone', 9, 9, 5, 5)..['zoneExclusion'] = 'Non';
    expect(fits(p, t, [a]), true);
    expect(
      fits(p, t, [
        {...a, 'kind': 'info'},
      ]),
      true,
    );
    expect(
      fits(p, t, [
        {...a, 'zoneExclusion': 'Oui'},
      ]),
      false,
    );
  });

  test('Automatic placement moves tables clear of barriers and reports no conflict', () {
    final t = table('T1', 0, 0), p = fixture(t, 'Petits côtés');
    p['room'] = {'width': 12.0, 'height': 9.0};
    final kitchen = barrier('zone', 0, 0, 3.6, 1.8);
    p['items'] = [t, kitchen];
    expect(arrange(p), 0);
    expect(fits(p, t, [kitchen]), true);
    expect(barrierComfortConflict(p, t, kitchen), false);
    expect(issues(p).where((s) => s.contains('confort occupé')), isEmpty);
  });
}
