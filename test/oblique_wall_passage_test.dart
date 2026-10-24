import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

import 'joining_test.dart' show table;
import 'oblique_tables_test.dart' show obliquePlan, obliqueOptions;

void main() {
  test('Three stand blocks retain public perimeter passage and central fits agrees with preparation', () {
    final p = obliquePlan(count: 60);
    p['room']['width'] = 25.0;
    p['room']['height'] = 12.0;
    p['arrangementMode'] = 'Oblique';
    p['joining'] = 'Petits côtés';
    for (final t in tables(p)) {
      t['usage'] = 'Stand / exposition';
    }
    rows(p, 'items').add({
      'id': 'toilettes',
      'kind': 'zone',
      'label': 'Toilettes',
      'shape': 'rectangle',
      'x': 13.0,
      'y': 0.0,
      'w': 1.2,
      'h': 1.2,
    });
    arrangeObliqueTables(
      p,
      obliqueOptions(obliqueLayouts.first, wall: 'Tous les murs'),
    );
    final placed = tables(p).where((t) => !unplacedTable(p, t)).toList();
    expect(placed.where((t) => number(t['angle']) == 0), isNotEmpty);
    final all = physicalPlanItems(p);
    for (final t in placed) {
      expect(
        fits(p, t, all),
        true,
        reason: '${t['label']} must not get a false red border',
      );
      expect(wallClearanceFits(p, t), true);
      final b = furnitureAabb(t), required = obliqueWallGap(p, t);
      expect(number(b['y']), greaterThanOrEqualTo(required - .00001));
      expect(
        number(b['y']) + number(b['h']),
        lessThanOrEqualTo(12 - required + .00001),
      );
    }
    expect(
      issues(p).where(
        (m) => m.contains('passage inférieur') || m.contains('chevauchement'),
      ),
      isEmpty,
    );
  });
  test('Wall permission allows connection ends but never a whole occupied long edge', () {
    final p = obliquePlan(count: 0)..['arrangementMode'] = 'Oblique';
    p['wallSupport'] = 'Tous les murs';
    final stand = table('stand', 10, 0)..['usage'] = 'Stand / exposition';
    expect(obliqueTableFits(p, stand, []), false);
    expect(wallClearanceFits(p, stand), false);
    stand['y'] = obliqueWallGap(p, stand);
    expect(obliqueTableFits(p, stand, []), true);
    stand['x'] = 0.0;
    stand['y'] = 5.0;
    expect(obliqueTableFits(p, stand, []), true);
    final meal = table('repas', 10, 0);
    expect(obliqueTableFits(p, meal, []), false);
    meal['y'] = 5.0;
    expect(obliqueTableFits(p, meal, []), true);
  });
}
