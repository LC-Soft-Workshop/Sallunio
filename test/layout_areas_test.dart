import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/parcours.dart';
import 'package:tableo/plan_export.dart';
import 'package:tableo/room_3d.dart';

import 'joining_test.dart' show table, type;

Json area(String id, double x, double y, double w, double h) => {
  'id': id,
  'kind': 'zone',
  'label': id,
  'x': x,
  'y': y,
  'w': w,
  'h': h,
  'fixed': false,
  'shape': 'rectangle',
  'zoneExclusion': 'Non',
};
Json fixture() {
  final p = newProject('Aménagement fictif');
  p['room']['width'] = 30.0;
  p['room']['height'] = 20.0;
  p['comfort'] = comfortableDefaults(p);
  p['types'] = <Json>[];
  p['items'] = <Json>[];
  return p;
}

void main() {
  test('Two local visitor routes coexist and other-sector changes keep the first route current', () {
    final p = fixture();
    p['room']['width'] = 40.0;
    p['activity'] = 'Marché de Noël';
    p['mealService'] = 'Non';
    final a = area('A', 0, 0, 18, 18), b = area('B', 21, 0, 18, 18);
    rows(p, 'items').addAll([a, b]);
    for (var i = 0; i < 12; i++) {
      rows(p, 'items').add(
        table('A$i', 4, 4, sides: 'Un côté')
          ..addAll({'type': 'stands', 'usage': 'Stand / exposition'}),
      );
      rows(p, 'items').add(
        table('B$i', 25, 4, sides: 'Un côté')
          ..addAll({'type': 'stands', 'usage': 'Stand / exposition'}),
      );
    }
    p['parcoursSettings'] = {
      'orientation': 'Horizontale',
      'closure': 'À l’extérieur',
      'exhibitorGap': 1.4,
      'wallLayout': 'Automatique',
      'circulation': 'Ouvert',
      'imposedLoop': false,
    };
    for (final id in ['A', 'B']) {
      p['arrangementMode'] = 'Parcours';
      p['layoutSelection'] = {
        'area': id,
        'models': ['stands'],
        'previousMode': 'Standard',
      };
      arrangeSelection(p);
    }
    expect((p['layoutRoutes'] as Map).keys, containsAll(['A', 'B']));
    expect(
      issues(p).where(
        (s) => s.contains('passage inférieur') || s.contains('chevauchement'),
      ),
      isEmpty,
    );
    final geometry = PlanGeometry(p, physicalPlanItems(p));
    for (final t in tables(p).where((t) => !unplacedTable(p, t))) {
      expect(
        fits(p, t, physicalPlanItems(p), geometry: geometry),
        true,
        reason: '${t['label']} must use its sector layout context',
      );
    }
    expect(layoutRoutesCurrent(p), true);
    expect(parcoursPaths(p).length, greaterThanOrEqualTo(2));
    expect(planSvg(p), contains('<polyline'));
    final first = layoutParcoursPaths(p)
        .where((path) => path.every((point) => point.x < 20))
        .toList();
    expect(first, isNotEmpty);
    final moved = tables(p).firstWhere((t) => t['id'] == 'B0');
    moved['y'] = number(moved['y']) + .2;
    expect(layoutRoutesCurrent(p), false);
    expect(
      layoutParcoursPaths(p)
          .where((path) => path.every((point) => point.x < 20))
          .length,
      first.length,
    );
    expect(
      layoutParcoursPaths(p, allowStale: true).length,
      greaterThan(layoutParcoursPaths(p).length),
    );
    final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
    expect((restored['layoutRoutes'] as Map).length, 2);
  });

  test('A non-exclusion zone renders below furniture and has no collision', () {
    final p = fixture(), a = area('A', 0, 0, 12, 10), t = table('T', 3, 3);
    rows(p, 'items').addAll([a, t]);
    expect(physicalPlanItems(p), [t]);
    expect(overlaps(a, t), false);
    expect(rotatedOverlap(a, t), false);
    expect(planPaintOrder(p).map((i) => i['id']).toList(), ['A', 'T']);
    a['zoneExclusion'] = 'Oui';
    expect(overlaps(a, t), true);
  });
  test('Only selected furniture inside a zone moves; fixed pieces and reservations survive', () {
    final p = fixture(),
        a = area('A', 1, 1, 12, 12),
        b = area('B', 16, 1, 12, 12);
    final t = table('T', 6, 6)..['type'] = 'meal';
    final excluded = table('Excluded', 10, 8)..['type'] = 'otherModel';
    final outside = table('B1', 18, 4)..['type'] = 'meal';
    final fixed = table('Fixed', 5, 3)
      ..['type'] = 'meal'
      ..['fixed'] = true;
    rows(p, 'items').addAll([a, b, t, excluded, outside, fixed]);
    final saved = jsonEncode([excluded, outside, fixed, p['groups']]);
    p['layoutSelection'] = {
      'area': 'A',
      'models': ['meal'],
      'previousMode': 'Standard',
    };
    p['arrangementMode'] = 'Standard';
    expect(arrangeSelection(p), 0);
    expect(jsonEncode([excluded, outside, fixed, p['groups']]), saved);
    expect(layoutContains(a, t), true);
    expect(t['layoutAreaId'], 'A');
    expect(t['x'] != 6 || t['y'] != 6, true);
    expect(overlaps(t, excluded), false);
    expect(overlaps(t, fixed), false);
  });
  test('Multiple other models preserve stock, have zero seats and can be selected for arrangement', () {
    final p = fixture();
    final grid = type('grid')
      ..addAll({
        'shape': 'autre',
        'capacity': 0,
        'usage': 'Service',
        'w': 1.0,
        'h': .4,
        'name': 'Grille',
      });
    final coat = type('coat')
      ..addAll({
        'shape': 'autre',
        'capacity': 0,
        'usage': 'Service',
        'w': .8,
        'h': .5,
        'name': 'Portant',
      });
    p['types'] = <Json>[grid, coat];
    addFurniture(p, [grid, coat], requestedCount: 2);
    expect(tables(p).length, 4);
    expect(tables(p).every((t) => t['kind'] == 'other'), true);
    expect(PlanGeometry(p, rows(p, 'items')).capacity(tables(p).first), 0);
    final unselected = clone(tables(p).last);
    p['layoutSelection'] = {
      'area': '',
      'models': ['grid'],
    };
    expect(arrangeSelection(p), 0);
    expect(tables(p).last, unselected);
    final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
    expect(rows(restored, 'types').length, 2);
    expect(tables(restored).length, 4);
  });
  test('The scene gap stays in comfort and a second seating layout preserves the other sector', () {
    final p = fixture(),
        a = area('A', 0, 0, 14, 16),
        b = area('B', 16, 0, 14, 16);
    final scene = area('Scene', 4, 0, 4, 2)..['zoneExclusion'] = 'Oui';
    final untouched = table('Repas', 20, 5)..['type'] = 'meal';
    rows(p, 'items').addAll([a, b, scene, untouched]);
    for (var i = 0; i < 12; i++) {
      rows(p, 'items').add({
        ...table('C$i', 2, 5, w: .5, h: .5, capacity: 1),
        'kind': 'chair',
        'shape': 'chaise',
        'type': 'chairs',
      });
    }
    final before = clone(untouched);
    p['comfort']['sceneGap'] = 2.0;
    p['arrangementMode'] = 'Scène';
    p['audienceSettings'] = {
      'scene': 'Scene',
      'layout': 'Rangées droites',
      'side': 'Bas',
      'leftAngle': 45.0,
      'rightAngle': 45.0,
      'opening': 90.0,
      'fanClearanceAngle': 30.0,
    };
    p['layoutSelection'] = {
      'area': 'A',
      'models': ['chairs'],
      'previousMode': 'Standard',
    };
    arrangeSelection(p);
    expect(untouched, before);
    expect(p['arrangementMode'], 'Standard');
    final chairs = tables(p)
        .where((t) => t['kind'] == 'chair' && !unplacedTable(p, t));
    expect(chairs, isNotEmpty);
    for (final t in chairs) {
      expect(number(furnitureAabb(t)['y']), greaterThanOrEqualTo(4.0 - .00001));
      expect(layoutContains(a, t), true);
    }
  });
  test('An offset stage fills straight rows across the seating sector and retries parked chairs', () {
    final p = fixture();
    p['room']['width'] = 25.0;
    p['room']['height'] = 12.0;
    p['wallSupport'] = 'Haut + bas';
    final seating = area('Spectacle', 0, 7, 6.55, 5);
    final stage = area('scene', 7.6, 9.75, 1.3, 1.55)
      ..['zoneExclusion'] = 'Oui';
    final stand = table('Stand', 6.05, 7.1)
      ..addAll({'angle': 45.0, 'usage': 'Stand / exposition'});
    final standBefore = clone(stand);
    rows(p, 'items').addAll([seating, stage, stand]);
    for (var n = 0; n < 10; n++) {
      rows(p, 'items').add({
        ...table(
          'C$n',
          n < 3 ? 2 : 26,
          n < 3 ? 9 : n.toDouble(),
          w: .5,
          h: .5,
          capacity: 1,
        ),
        'kind': 'chair',
        'shape': 'chaise',
        'type': 'chairs',
        if (n >= 3) ...{
          'unplacedByArrangement': true,
          'layoutAreaId': 'Spectacle',
        },
      });
    }
    p['arrangementMode'] = 'Scène';
    p['audienceSettings'] = {
      'scene': 'scene',
      'layout': audienceLayouts.first,
      'side': 'Gauche',
    };
    p['layoutSelection'] = {
      'area': 'Spectacle',
      'models': ['chairs'],
      'previousMode': 'Oblique',
    };
    expect(arrangeSelection(p), 0);
    final chairs = tables(p).where((t) => t['kind'] == 'chair');
    expect(chairs, hasLength(10));
    expect(
      chairs.every((t) => !unplacedTable(p, t) && layoutContains(seating, t)),
      true,
    );
    expect(chairs.every((t) => fits(p, t, physicalPlanItems(p))), true);
    expect(chairs.map((t) => number(t['y'])).toSet().length, greaterThan(1));
    expect(
      chairs.every(
        (t) =>
            number(t['x']) + number(t['w']) <=
            number(stage['x']) - number(eventComfort(p)['sceneGap']) + .000001,
      ),
      true,
    );
    expect(stand, standBefore);
  });
  test(
    'Outside scope preserves a meal area and arranges only exterior chairs',
    () {
      final p = fixture(), a = area('Meals', 10, 0, 10, 12);
      final meal = table('Meal', 12, 5)..['type'] = 'meals';
      final locked = table('Locked', 25, 15)
        ..addAll({'type': 'chairs', 'fixed': true});
      rows(p, 'items').addAll([a, meal, locked]);
      for (var i = 0; i < 20; i++) {
        rows(p, 'items').add({
          ...table('C$i', 2, 15, w: .5, h: .5, capacity: 1),
          'kind': 'chair',
          'shape': 'chaise',
          'type': 'chairs',
        });
      }
      final before = clone(meal), beforeLocked = clone(locked);
      p['layoutSelection'] = {
        'area': layoutOutside,
        'models': ['chairs'],
      };
      expect(arrangeSelection(p), 0);
      expect(meal, before);
      expect(locked, beforeLocked);
      for (final c in tables(p).where((t) => t['kind'] == 'chair')) {
        expect(layoutContains(a, c), false);
        expect(overlaps(c, {...a, 'zoneExclusion': 'Oui'}), false);
      }
      expect(
        layoutSavedSettings(p, {'area': layoutOutside})['mode'],
        'Standard',
      );
      prunePlacePreferences(p);
      expect(p['layoutSelection']['area'], layoutOutside);
      validateProject(p);
    },
  );
  test(
    'Whole room includes area furniture; exclusion-only rooms still arrange',
    () {
      for (final exclusion in ['Non', 'Oui']) {
        final p = fixture(),
            a = area('A', 10, 2, 8, 8)..['zoneExclusion'] = exclusion;
        final inside = table('In', 12, 4)..['type'] = 't';
        final outside = table('Out', 25, 15)..['type'] = 't';
        rows(p, 'items').addAll([a, inside, outside]);
        p['layoutSelection'] = {
          'area': '',
          'models': ['t'],
        };
        expect(arrangeSelection(p), 0);
        expect(inside['x'] == 12 && inside['y'] == 4, false);
        expect(outside['x'] == 25 && outside['y'] == 15, false);
        if (exclusion == 'Oui') {
          for (final t in tables(p)) {
            expect(overlaps(t, a), false);
          }
        }
      }
    },
  );
  test(
    'Insertion into area and general space respects stock and reservations',
    () {
      final p = fixture(),
          a = area('Meals', 0, 0, 12, 12),
          model = type('meals', quantity: 4, limit: 4);
      rows(p, 'items').add(a);
      rows(p, 'types').add(model);
      expect(
        addFurniture(
          p,
          [model],
          requestedCount: 2,
          layoutDestination: 'Meals',
        ).placed,
        2,
      );
      expect(tables(p).every((t) => layoutContains(a, t)), true);
      expect(
        addFurniture(
          p,
          [model],
          requestedCount: 2,
          layoutDestination: '',
        ).placed,
        2,
      );
      expect(tables(p).skip(2).every((t) => !layoutContains(a, t)), true);
      expect(addFurniture(p, [model], layoutDestination: 'Meals').placed, 0);
      final before = jsonEncode(p);
      expect(addFurniture(p, [model], layoutDestination: 'missing').placed, 0);
      expect(jsonEncode(p), before);
    },
  );

  for (final mode in ['Standard', 'Oblique', 'Scène']) {
    test(
      '$mode subtracts overlapping exclusions regardless of paint order',
      () {
        for (final reversed in [false, true]) {
          final p = fixture();
          p['room']['width'] = 30.0;
          final sector = area('Sector', 1, 1, 22, 18);
          final excluded = area('Excluded', 8, 7, 5, 5)
            ..addAll({'zoneExclusion': 'Oui', 'layer': reversed ? -10 : 10});
          rows(
            p,
            'items',
          ).addAll(reversed ? [excluded, sector] : [sector, excluded]);
          final scene = area('Scene', 5, 0, 6, .5)..['zoneExclusion'] = 'Oui';
          if (mode == 'Scène') rows(p, 'items').add(scene);
          for (var n = 0; n < 12; n++) {
            rows(p, 'items').add({
              ...table(
                'Item$n',
                4,
                5,
                w: mode == 'Scène' ? .5 : 1.8,
                h: mode == 'Scène' ? .5 : .8,
              ),
              'type': 'model',
              'kind': mode == 'Scène' ? 'chair' : 'table',
              'shape': mode == 'Scène' ? 'chaise' : 'rectangle',
            });
          }
          p['arrangementMode'] = mode;
          p['audienceSettings'] = {
            'scene': 'Scene',
            'side': 'Bas',
            'layout': audienceLayouts.first,
          };
          p['obliqueSettings'] = {
            'layout': obliqueLayouts.last,
            'angle': 45.0,
            'reference': '',
            'side': 'Bas',
            'wall': 'Aucun',
          };
          p['layoutSelection'] = {
            'area': 'Sector',
            'models': ['model'],
          };
          arrangeSelection(p);
          final placed = tables(p).where((t) => !unplacedTable(p, t));
          expect(
            placed.length,
            greaterThanOrEqualTo(mode == 'Oblique' ? 6 : 8),
          );
          for (final item in placed) {
            expect(layoutContains(sector, item), true);
            expect(rotatedOverlap(item, excluded), false);
            expect(barrierComfortConflict(p, item, excluded), false);
          }
        }
      },
    );
  }

  test('Global table layouts preserve a chair sector and recover an intruding table', () {
    for (final mode in ['Standard', 'Oblique']) {
      final p = fixture();
      final sector = area('Spectacle', 0, 8, 8, 10)
        ..['layoutSettings'] = {
          'mode': 'Scène',
          'models': ['chairs'],
        };
      final chair = {
        ...table('C1', 5, 10, w: .5, h: .5),
        'kind': 'chair',
        'type': 'chairs',
      };
      final chairBefore = clone(chair);
      rows(p, 'items').addAll([sector, chair]);
      for (var n = 0; n < 10; n++) {
        rows(p, 'items').add(
          table('T$n', n == 0 ? 1 : 12, n == 0 ? 10 : 4)
            ..addAll({'type': 'stands', 'usage': 'Stand / exposition'}),
        );
      }
      p['arrangementMode'] = mode;
      p['obliqueSettings'] = {
        'layout': obliqueLayouts.last,
        'angle': 45.0,
        'reference': '',
        'side': 'Bas',
        'wall': 'Aucun',
      };
      p['layoutSelection'] = {
        'area': '',
        'models': ['stands'],
      };
      expect(arrangeSelection(p), 0);
      expect(chair, chairBefore);
      final boundary = {...sector, 'zoneExclusion': 'Oui'};
      for (final item in tables(p).where((t) => t['kind'] == 'table')) {
        expect(rotatedOverlap(item, boundary), false, reason: item['id']);
      }
      expect(sector['zoneExclusion'], 'Non');
      expect(sector['layoutSettings']['models'], ['chairs']);
    }
  });

  test('Unplaced furniture from different sectors stays separated after repeated layouts', () {
    final p = fixture(), sector = area('Small', 1, 1, 2, 2);
    rows(p, 'items').add(sector);
    final fixed = table('Fixed', 31, .6)..['fixed'] = true;
    rows(p, 'items').add(fixed);
    final beforeFixed = clone(fixed);
    for (var n = 0; n < 6; n++) {
      rows(p, 'items').add({
        ...table('C$n', 31, .6, w: .5, h: .5),
        'kind': 'chair',
        'type': 'chairs',
        'unplacedByArrangement': true,
      });
    }
    for (var n = 0; n < 4; n++) {
      rows(p, 'items').add(
        table('T$n', 1.2, 1.2)..addAll({
          'type': 'stands',
          'usage': 'Stand / exposition',
          'angle': 45.0,
        }),
      );
    }
    p['arrangementMode'] = 'Oblique';
    p['obliqueSettings'] = {
      'layout': obliqueLayouts.last,
      'angle': 45.0,
      'reference': '',
      'side': 'Bas',
      'wall': 'Aucun',
    };
    p['layoutSelection'] = {
      'area': 'Small',
      'models': ['stands'],
    };
    for (var pass = 0; pass < 2; pass++) {
      arrangeSelection(p);
      final parked = tables(p).where((t) => unplacedTable(p, t)).toList();
      expect(parked.length, greaterThanOrEqualTo(6));
      for (var i = 0; i < parked.length; i++) {
        expect(rotatedOverlap(parked[i], fixed), false);
        for (var j = i + 1; j < parked.length; j++) {
          expect(rotatedOverlap(parked[i], parked[j]), false);
        }
      }
      expect(fixed, beforeFixed);
    }
    final equipment = table('M1', 31, .6, capacity: 0)
      ..addAll({'kind': 'other', 'unplacedByArrangement': true, 'angle': 35.0});
    rows(p, 'items').add(equipment);
    parkUnplacedTables(p);
    expect(
      tables(p)
          .where((t) => t['id'] != 'M1')
          .every((t) => !rotatedOverlap(t, equipment)),
      true,
    );
  });

  test('Parked chairs stay compact independently of event comfort gaps', () {
    List<Json>? previous;
    for (final comfortGap in [.2, 5.0]) {
      final p = fixture();
      p['comfort']['tableGap'] = comfortGap;
      p['aisle'] = comfortGap;
      for (var n = 0; n < 6; n++) {
        rows(p, 'items').add({
          ...table('C$n', 31, n * 4.0, w: .5, h: .5),
          'kind': 'chair',
          'shape': 'chaise',
          'unplacedByArrangement': true,
        });
      }
      parkUnplacedTables(p);
      final chairs = tables(p);
      final y = chairs.map((t) => number(t['y'])).toList()..sort();
      expect(y.last - y.first, closeTo(5 * .75, .000001));
      for (var n = 1; n < chairs.length; n++) {
        expect(rotatedOverlap(chairs[n - 1], chairs[n]), false);
      }
      if (previous != null) {
        for (var n = 0; n < chairs.length; n++) {
          expect(
            number(chairs[n]['x']) - number(chairs.first['x']),
            number(previous[n]['x']) - number(previous.first['x']),
          );
          expect(chairs[n]['y'], previous[n]['y']);
        }
      }
      previous = chairs.map(clone).toList();
    }
  });

  test('An area keeps all seats by offsetting the seated edge', () {
    final p = fixture();
    p['comfort']['seatWidth'] = .6;
    final sector = area('Dining', 5, 5, 8, 6);
    final piece = table('T1', 7, 7)..['type'] = 'meals';
    rows(p, 'items').addAll([sector, piece]);
    p['arrangementMode'] = 'Standard';
    p['layoutSelection'] = {
      'area': 'Dining',
      'models': ['meals'],
      'wallSupport': 'Mur haut',
    };
    int? localCapacity;
    expect(
      arrangeSelection(
        p,
        run: (local) {
          final failed = arrange(local);
          localCapacity = effectiveCapacity(local, tables(local).single);
          return failed;
        },
      ),
      0,
    );
    expect(
      number(piece['y']),
      closeTo(5 + number(p['comfort']['seatDepth']), .000001),
    );
    expect(sector['layoutSettings']['wallSupport'], 'Mur haut');
    expect(wallEdges(p, piece), isEmpty);
    expect(effectiveCapacity(p, piece), 6);
    expect(RoomScene(p, {}).chairs, 6);
    expect(effectiveCapacity(p, piece), localCapacity);
    expect(fits(p, piece, physicalPlanItems(p)), true);
  });
  test('A tight area removes only the chairs against its boundary', () {
    final p = fixture();
    p['comfort']['seatWidth'] = .6;
    final sector = area('Dining', 5, 5, 8, 1.5);
    final piece = table('T1', 7, 5.2)..['type'] = 'meals';
    rows(p, 'items').addAll([sector, piece]);
    p['arrangementMode'] = 'Standard';
    p['layoutSelection'] = {
      'area': 'Dining',
      'models': ['meals'],
      'wallSupport': 'Haut + bas',
    };
    expect(arrangeSelection(p), 0);
    expect(wallEdges(p, piece), contains('top'));
    expect(effectiveCapacity(p, piece), 3);
    expect(RoomScene(p, {}).chairs, 3);
  });
  test('Invalid sector calculation is atomic', () {
    final p = fixture(),
        a = area('A', 28, 0, 8, 8),
        t = table('T', 29, 1)..['type'] = 't';
    rows(p, 'items').addAll([a, t]);
    p['layoutSelection'] = {
      'area': 'A',
      'models': ['t'],
    };
    final saved = jsonEncode(p);
    expect(() => arrangeSelection(p), throwsFormatException);
    expect(jsonEncode(p), saved);
  });
}
