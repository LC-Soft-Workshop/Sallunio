import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';

import 'joining_test.dart' show table, plan;

Json booking(int n) => {
  'id': 'g',
  'name': 'Joueurs',
  'count': n,
  'meal': 'Normal',
  'needs': '',
  'allergy': '',
  'alloc': <Json>[],
};

Json fixture(Json t, int n, String activity) {
  final p = plan([t], 'Aucun');
  p['activities'] = [activity];
  p['groups'] = [
    booking(n)
      ..['alloc'] = [
        {'table': 'T', 'count': n},
      ],
  ];
  return p;
}

void main() {
  test(
    'Custom meal uses opposite seats while a stand keeps its original order',
    () {
      final t = table('T', 4, 4);
      final p = fixture(t, 2, 'Personnalisé')..['mealService'] = 'Oui';
      expect(tablePlaceLabels(p, t), [
        'Joueurs',
        null,
        null,
        'Joueurs',
        null,
        null,
      ]);
      t['usage'] = furnitureUses[1];
      expect(tablePlaceLabels(p, t), isEmpty);
    },
  );
  for (final activity in ['Loto', 'Repas', 'Soirée']) {
    for (final rotation in [0, 90, 180, 270]) {
      test(
        '$activity at $rotation degrees seats four in two opposing pairs',
        () {
          final vertical = rotation % 180 != 0;
          final t = table(
            'T',
            4,
            4,
            w: vertical ? 0.8 : 1.8,
            h: vertical ? 1.8 : .8,
          )..['rotation'] = rotation;
          final p = fixture(t, 4, activity);
          final before = clone(p);
          final positions = placeLabelPositions(t, 6, {});
          final labels = tablePlaceLabels(p, t);
          final occupied = [
            for (var i = 0; i < 6; i++)
              if (labels[i] != null) positions[i],
          ];
          expect(occupied.length, 4);
          for (final point in occupied) {
            expect(
              occupied.where(
                (other) =>
                    other != point &&
                    (vertical ? point.y == other.y : point.x == other.x),
              ),
              hasLength(1),
            );
          }
          expect(p, before);
          allocate(p);
          expect(tablePlaceLabels(p, t), labels);
        },
      );
    }
  }
  test('Odd numbers complete a pair first and manual seats stay fixed', () {
    final t = table('T', 4, 4);
    final p = fixture(t, 3, 'Repas');
    final g = rows(p, 'groups').single;
    g['seats'] = [
      {'name': 'Fixe', 'table': 'T', 'slot': 5},
    ];
    final labels = tablePlaceLabels(p, t);
    expect(labels[5], 'Fixe');
    expect(labels[2], 'Joueurs');
    expect(labels.whereType<String>(), hasLength(3));
  });
  test(
    'Numbered seats ignore blocked places and preserve two intact pairs',
    () {
      final t = table('T', 4, 4)..['blockedSlots'] = [3];
      final p = fixture(t, 4, 'Loto');
      allocate(p);
      expect(tablePlaceLabels(p, t), [
        null,
        'Joueurs',
        'Joueurs',
        null,
        'Joueurs',
        'Joueurs',
      ]);
    },
  );
  test('Loto on four sides starts with the long sides', () {
    final t = table('T', 4, 4, sides: 'Tous côtés');
    final p = fixture(t, 4, 'Loto');
    final pts = placeLabelPositions(t, 6, {});
    final labels = tablePlaceLabels(p, t);
    expect([
      for (var i = 0; i < 6; i++)
        if (labels[i] != null && pts[i].y < 0) i,
    ], hasLength(2));
    expect([
      for (var i = 0; i < 6; i++)
        if (labels[i] != null && pts[i].y > .8) i,
    ], hasLength(2));
  });
  test('PMR priority is retained before filling opposite seats', () {
    final t = table('T', 4, 4)
      ..['adaptedPlaces'] = [
        {'slot': 0, 'width': .9, 'depth': 1.2},
      ];
    final p = fixture(t, 2, 'Loto');
    rows(p, 'groups').single['needs'] = 'Fauteuil';
    final people = tablePeople(p, t);
    expect(people[0]?['seat']['need'], 'Fauteuil');
    expect(people.skip(2).whereType<Json>(), hasLength(1));
  });
  test('Market, flea market and single-sided seats retain their order', () {
    for (final activity in ['Marché de Noël', 'Brocante', 'Repas']) {
      final t = table(
        'T',
        4,
        4,
        sides: activity == 'Repas' ? 'Un côté' : 'Longs côtés',
      );
      final p = fixture(t, 2, activity)..['mealService'] = 'Oui';
      expect(tablePlaceLabels(p, t).take(2), ['Joueurs', 'Joueurs']);
    }
  });
}
