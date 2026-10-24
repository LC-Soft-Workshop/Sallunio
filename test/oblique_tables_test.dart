import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';

import 'joining_test.dart' show table;

Json obliquePlan({int count = 18}) {
  final p = newProject('Disposition oblique fictive');
  p['room']['width'] = 30.0;
  p['room']['height'] = 24.0;
  p['comfort'] = comfortableDefaults(p);
  p['items'] = <Json>[for (var i = 0; i < count; i++) table('T${i + 1}', 0, 0)];
  return p;
}

Json obliqueOptions(
  String layout, {
  String reference = '',
  String side = 'Bas',
  double angle = 45,
  String wall = 'Aucun',
}) => {
  'layout': layout,
  'angle': angle,
  'reference': reference,
  'side': side,
  'wall': wall,
};

void main() {
  test('Wall-supported arrangements at steep angles remain valid backups', () {
    for (final side in seatingSideNames) {
      final p = obliquePlan(count: 8);
      p['arrangementMode'] = 'Oblique';
      arrangeObliqueTables(
        p,
        obliqueOptions(
          obliqueLayouts.last,
          angle: 75,
          side: side,
          wall: 'Tous les murs',
        ),
      );
      expect(
        () => readEventBackup(jsonEncode(eventBackup([p]))),
        returnsNormally,
      );
      expect(tables(p).where((t) => !unplacedTable(p, t)), isNotEmpty);
    }
  });
  test('Deleting a reference resets it; switching to standard clears generated angles', () {
    final p = obliquePlan(count: 6);
    p['obliqueSettings'] = obliqueOptions(
      obliqueLayouts.first,
      reference: 'deleted',
    );
    prunePlacePreferences(p);
    expect(p['obliqueSettings']['reference'], '');
    p['arrangementMode'] = 'Oblique';
    arrange(p);
    p['arrangementMode'] = 'Standard';
    arrange(p);
    expect(tables(p).every((t) => number(t['angle']) == 0), true);
  });
  for (final layout in obliqueLayouts) {
    for (final angle in [0.0, 30.0, 45.0, 60.0, 75.0]) {
      test('$layout at $angle respects furniture, seats and aisles', () {
        final p = obliquePlan();
        final original = clone(p);
        final failed = arrangeObliqueTables(
          p,
          obliqueOptions(layout, angle: angle),
        );
        final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
        expect(placed.length, greaterThan(3));
        expect(failed, tables(p).length - placed.length);
        expect(
          issues(p).where((message) => message.contains('passage inférieur')),
          isEmpty,
        );
        for (final t in placed) {
          expect(obliqueInsideRoom(p, t), true);
          expect(obliqueTableFits(p, t, placed), true, reason: '${t['label']}');
          expect(t['w'], 1.8);
          expect(t['h'], .8);
          expect(t['capacity'], 6);
        }
        expect(rows(p, 'groups'), rows(original, 'groups'));
        if (angle > 0 && layout == obliqueLayouts.last) {
          expect(placed.map((t) => t['angle']).toSet(), {angle});
        }
        if (angle > 0 && layout == obliqueLayouts.first) {
          expect(
            placed.map((t) => t['angle']).toSet(),
            containsAll([-angle, 0.0, angle]),
          );
        }
      });
    }
  }

  test(
    'A selected zone in the middle moves the reference on all four sides',
    () {
      for (final side in seatingSideNames) {
        final p = obliquePlan(count: 8);
        final zone = <String, dynamic>{
          'id': 'z',
          'kind': 'zone',
          'label': 'Zone centrale',
          'shape': 'rectangle',
          'x': 13.0,
          'y': 9.0,
          'w': 4.0,
          'h': 3.0,
          'fixed': false,
        };
        rows(p, 'items').add(zone);
        arrangeObliqueTables(
          p,
          obliqueOptions(
            obliqueLayouts.last,
            reference: 'z',
            side: side,
            angle: 30,
          ),
        );
        final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
        expect(placed, isNotEmpty);
        for (final t in placed) {
          final b = furnitureAabb(t);
          expect(rotatedOverlap(t, zone), false);
          expect(switch (side) {
            'Bas' => number(b['y']) >= 12,
            'Haut' => number(b['y']) + number(b['h']) <= 9,
            'Droite' => number(b['x']) >= 17,
            _ => number(b['x']) + number(b['w']) <= 13,
          }, true);
        }
      }
    },
  );

  test('Oversized table is reported without excluding smaller models or moving fixed objects', () {
    final p = obliquePlan(count: 8);
    final fixed = {...table('Fixe', 12, 18), 'fixed': true};
    rows(p, 'items').addAll([fixed, table('Longue', 0, 0, w: 20)]);
    final before = jsonEncode(fixed);
    arrangeObliqueTables(p, obliqueOptions(obliqueLayouts.first));
    expect(p['obliqueWarnings'].join(' '), contains('Longue'));
    expect(p['obliqueWarnings'].join(' '), contains('trop longue'));
    expect(tables(p).where((t) => !unplacedTable(p, t)).length, greaterThan(2));
    expect(jsonEncode(fixed), before);
    expect(tables(p).last['w'], 20);
  });

  test('Wall blocks actual chair footprints; movement restores capacity without changing declared capacity', () {
    final p = obliquePlan(count: 0);
    p['wallSupport'] = 'Tous les murs';
    final t = {...table('Mur', 5, 5), 'angle': 45.0};
    final baseline = effectiveCapacity(p, t);
    t['x'] = 0.0;
    final bounds = furnitureAabb(t);
    t['x'] = number(t['x']) - number(bounds['x']);
    rows(p, 'items').add(t);
    final geo = PlanGeometry(p, rows(p, 'items'));
    expect(geo.capacity(t), baseline - 1);
    expect(geo.capacity(t), greaterThan(0));
    final positions = placeLabelPositions(geo.view(t), geo.capacity(t), {});
    for (var n = 0; n < positions.length; n++) {
      expect(
        obliqueInsideRoom(
          p,
          obliqueSeatRectangle(geo.view(t), positions[n], n),
        ),
        true,
      );
    }
    expect(obliqueTableFits(p, t, []), true);
    t['x'] = 5.0;
    expect(effectiveCapacity(p, t), baseline);
    expect(t['capacity'], 6);
  });

  test('Saved oblique settings round-trip; invalid or deleted references are rejected', () {
    final p = obliquePlan(count: 4);
    p['arrangementMode'] = 'Oblique';
    arrangeObliqueTables(p, obliqueOptions(obliqueLayouts.last));
    final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
    expect(restored['obliqueSettings'], p['obliqueSettings']);
    expect(
      tables(restored).map((t) => t['angle']),
      tables(p).map((t) => t['angle']),
    );
    expect(
      () => arrangeObliqueTables(
        p,
        obliqueOptions(obliqueLayouts.last, angle: double.nan),
      ),
      throwsFormatException,
    );
    expect(
      () => arrangeObliqueTables(
        p,
        obliqueOptions(obliqueLayouts.last, reference: 'absente'),
      ),
      throwsFormatException,
    );
  });
}
