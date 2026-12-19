import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/exports.dart';
import 'package:tableo/plan_export.dart';
import 'package:tableo/parcours.dart';

import 'joining_test.dart' show table;
import 'layout_areas_test.dart' show area, fixture;
import 'parcours_test.dart' show market;
import 'pmr_group_cohesion_test.dart' as bookings;

Json group(String name, int count, {bool pmr = false}) {
  final g = bookings.group(name, count, pmr: pmr);
  for (final s in g['seats']) {
    s.addAll({'meal': 'Normal', 'allergy': '', 'companion': ''});
  }
  return g;
}

Json hall(String activity) {
  final p = fixture();
  p['room']['width'] = 42.0;
  p['room']['height'] = 32.0;
  p['activity'] = activity;
  p['activities'] = [activity];
  p['joining'] = 'Petits côtés';
  p['arrangementCorner'] = 'Haut gauche';
  p['arrangementMode'] = 'Standard';
  p['comfort'] = {...comfortableDefaults(p), 'seatWidth': .6};
  return p;
}

void verify(Json p, int count, {bool backup = true}) {
  final pieces = tables(p), all = rows(p, 'items');
  final geometry = PlanGeometry(p, all);
  expect(pieces, hasLength(count));
  expect(pieces.map((t) => t['id']).toSet(), hasLength(count));
  for (final t in pieces) {
    expect(unplacedTable(p, t), false, reason: t['label']);
    expect(fits(p, t, all, geometry: geometry), true, reason: t['label']);
    expect(occupancy(p, t['id']), lessThanOrEqualTo(geometry.capacity(t)));
  }
  if (backup) {
    final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
    expect(rows(restored, 'items'), all);
    expect(rows(restored, 'groups'), rows(p, 'groups'));
  }
  expect(planSvg(p, sharedGeometry: geometry), contains('<svg'));
}

void main() {
  for (final target in [40, 200, 500]) {
    test('Seated layout with $target participants', () async {
      final p = hall(target == 500 ? 'Loto' : 'Repas');
      if (target == 500) {
        rows(
          p,
          'items',
        ).add(area('Scène', 0, 0, 2, 32)..['zoneExclusion'] = 'Oui');
      }
      final n = (target / 6).ceil();
      rows(p, 'items').addAll([for (var i = 0; i < n; i++) table('T$i', 0, 0)]);
      p['groups'] = <Json>[
        for (var i = 0; i < n; i++)
          group('G$i', i == n - 1 ? target - 6 * i : 6),
      ];
      expect(arrangeSelection(p), 0);
      allocate(p);
      expect(allocationSummary(p)['assigned'], target);
      verify(p, n);
      if (target == 500) {
        final directory = await Directory('tmp').createTemp('large-loto-');
        final file = File(newPdfPath(directory.path));
        await exportPdf(
          p,
          file.path,
          includeCards: false,
          includeSummary: false,
        );
        final bytes = await file.readAsBytes();
        expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
        expect(
          latin1.decode(bytes.skip(bytes.length - 32).toList()),
          contains('%%EOF'),
        );
        await file.delete();
        await directory.delete();
      }
    });
  }
  test('500 audience seats facing the stage', () {
    final p = hall('Concert / spectacle');
    p['items'] = <Json>[
      area('Scène', 0, 0, 42, 2)..['zoneExclusion'] = 'Oui',
      for (var i = 0; i < 500; i++)
        {
          ...table('C$i', 0, 0, w: .5, h: .5, capacity: 1),
          'kind': 'chair',
          'shape': 'chaise',
        },
    ];
    p['arrangementMode'] = 'Scène';
    p['audienceSettings'] = {
      'scene': 'Scène',
      'layout': audienceLayouts.first,
      'side': 'Bas',
      'aisles': 2,
    };
    expect(arrangeSelection(p), 0);
    verify(p, 500);
  });
  test('Christmas market with 100 stands and route', () {
    final p = market(count: 100);
    p['room']['width'] = 36.0;
    p['room']['height'] = 24.0;
    rows(p, 'items')[1].addAll({'x': 35.4, 'y': 23.4});
    expect(arrangeSelection(p), 0);
    expect(parcoursPaths(p), isNotEmpty);
    verify(p, 100, backup: false);
  });
  test('Flea market 300 exhibition tables', () {
    final p = hall('Brocante');
    p['room']['width'] = 50.0;
    p['room']['height'] = 50.0;
    p['items'] = <Json>[
      for (var i = 0; i < 300; i++)
        table('T$i', 0, 0, sides: 'Un côté')..['usage'] = furnitureUses[1],
    ];
    expect(arrangeSelection(p), 0);
    verify(p, 300);
  });
  test('Five independent areas', () {
    final p = hall('Personnalisé');
    p['items'] = <Json>[
      for (var i = 0; i < 5; i++) ...[
        area('Z$i', i * 8.0, 0, 8, 30),
        for (var j = 0; j < 8; j++)
          table('T$i-$j', i * 8.0 + 1, 2)..['type'] = 'tables',
      ],
    ];
    for (var i = 0; i < 5; i++) {
      p['layoutSelection'] = {
        'area': 'Z$i',
        'models': ['tables'],
        'previousMode': 'Standard',
      };
      expect(arrangeSelection(p), 0);
    }
    verify(p, 40);
  });
  test('Twenty wheelchair reservations, preserved on recalculation', () {
    final p = hall('Repas');
    p['items'] = <Json>[
      for (var i = 0; i < 20; i++)
        table('T$i', 3.0 + (i % 5) * 7, 4.0 + (i ~/ 5) * 6),
    ];
    p['groups'] = <Json>[
      for (var i = 0; i < 20; i++)
        group('G$i', 2, pmr: true)
          ..['alloc'] = [
            {'table': 'T$i', 'count': 2},
          ],
    ];
    expect(arrangeSelection(p), 0);
    expect(pendingMobility(p), 0);
    expect(allocationSummary(p)['assigned'], 40);
    verify(p, 20);
  });
}
