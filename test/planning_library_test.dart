import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/storage.dart';
import 'package:tableo/room_library.dart';
import 'package:tableo/seat_mix.dart';
import 'package:tableo/goal_layout.dart';
import 'package:tableo/main.dart';

import 'layout_areas_test.dart' show area, fixture;
import 'guided_helpers.dart' show waitForText;
import 'ui_test.dart' show MemoryStore;
import 'attributions_test.dart' show desktop;

Json plan() {
  final p = fixture();
  p['activity'] = 'Personnalisé';
  p['joining'] = 'Petits côtés';
  final t = rows(demoProject(), 'types').first;
  p['types'] = [
    {
      ...t,
      'id': 'large',
      'capacity': 6,
      'quantity': 40,
      'limit': 35,
      'sides': 'Longs côtés',
    },
    {
      ...t,
      'id': 'small',
      'w': 1.2,
      'capacity': 4,
      'quantity': 12,
      'limit': 10,
      'sides': 'Longs côtés',
    },
    {
      ...t,
      'id': 'chair',
      'shape': 'chaise',
      'w': .5,
      'h': .5,
      'capacity': 1,
      'quantity': 50,
      'limit': 25,
      'source': 'Loué',
    },
  ];
  return p;
}

Json request(String scope, int goal, {int kind = 0, bool maximum = false}) => {
  'scope': scope,
  'goal': goal,
  'max': maximum,
  'label': scope,
  'kind': kind,
  'models': kind == 1 ? ['chair'] : ['large', 'small'],
  'mode': 'Standard',
};
void main() {
  test(
    'Library only carries room features and owned inventory, not bookings',
    () {
      final p = plan();
      p['items'] = [
        area('Scène', 0, 0, 2, 2)..['zoneExclusion'] = 'Oui',
        area('Public', 3, 4, 10, 12),
      ];
      p['groups'] = [
        {'name': 'Ne pas exporter'},
      ];
      final room = roomTemplate(p);
      expect(rows(room, 'types'), hasLength(2));
      expect(rows(room, 'items'), hasLength(1));
      final encoded = encodeRoom(room);
      expect(encoded, isNot(contains('Ne pas exporter')));
      expect(decodeRoom(encoded), room);
      expect(
        () => decodeRoom(
          jsonEncode({'format': 'sallunio-room', 'version': 1, 'template': p}),
        ),
        throwsFormatException,
      );
      final restored = <Json>[];
      readEventBackup(
        jsonEncode(eventBackup([plan()], library: [room])),
        library: restored,
      );
      expect(restored, [room]);
      expect(mergeRooms([room], restored), hasLength(1));
    },
  );
  test('Saved rooms survive deletion of last event and restart', () async {
    final dir = await Directory('tmp').createTemp('rooms-');
    final store = Store();
    await store.open(path: dir.path);
    final p = plan(), r = roomTemplate(p);
    await store.saveLibrary([r], events: [p]);
    await store.delete(p['id']);
    await store.close();
    final again = Store();
    await again.open(path: dir.path);
    expect(again.roomLibrary, [r]);
    expect(await again.load(), isEmpty);
    await again.close();
    await dir.delete(recursive: true);
  });
  test('Choose exact capacity, indivisible surplus and shortages', () {
    expect(seatMix(200, {'a': 40, 'b': 20}, {'a': 6, 'b': 4}), {
      'a': 32,
      'b': 2,
    });
    expect(seatMix(200, {'a': 40}, {'a': 6}), {'a': 34});
    expect(seatMix(200, {'a': 4}, {'a': 6}), {'a': 4});
  });
  test('Combined objectives use one stock, respect excluded space, leave input unchanged', () {
    final p = plan();
    p['items'] = [
      area('A', 0, 0, 13, 16),
      area('B', 15, 0, 12, 16),
      area('Cuisine', 2, 1, 3, 3)..['zoneExclusion'] = 'Oui',
    ];
    final before = clone(p);
    final result = planGoals(p, [request('A', 16), request('B', 10, kind: 1)]);
    final after = result['project'] as Json;
    expect(p, before);
    expect(rows(result, 'reports').map((r) => r['actual']), [16, 10]);
    for (final t in tables(after)) {
      expect(layoutInScope(after, t['kind'] == 'table' ? 'A' : 'B', t), isTrue);
      expect(overlaps(t, rows(after, 'items')[2]), isFalse);
    }
    validateProject(after);
  });
  test('Capacity trials respect locks, assignments and stock', () {
    final p = plan();
    addFurniture(p, [rows(p, 'types').first], requestedCount: 4);
    final locked = tables(p).first..['fixed'] = true;
    final assigned = tables(p)[1]['id'];
    final g = clone(rows(demoProject(), 'groups').first)
      ..['alloc'] = [
        {'table': assigned, 'count': 1},
      ]
      ..remove('separate')
      ..remove('proximity');
    p['groups'] = [g];
    final result = planGoals(p, [request('', 6)])['project'] as Json;
    expect(
      tables(result).firstWhere((i) => i['id'] == locked['id']),
      equals(locked),
    );
    expect(tables(result).any((t) => t['id'] == assigned), isTrue);
    expect(rows(result, 'groups').first['alloc'], g['alloc']);
    final maxPlan =
        planGoals(plan(), [request('', 0, kind: 1, maximum: true)])['project']
            as Json;
    expect(tables(maxPlan), hasLength(25));
    expect(tables(maxPlan).any((t) => tableOutsideRoom(maxPlan, t)), isFalse);
  });
  test('Same room can be reused without duplicating fixed features or owned models', () {
    final source = plan()
      ..['items'] = [area('bar', 3, 4, 2, 2)..['zoneExclusion'] = 'Oui'];
    final template = roomTemplate(source);
    final empty = newProject('Autre événement');
    final a = applyRoomCopy(empty, template, includeStock: false);
    expect(rows(a, 'types'), isEmpty);
    final b = applyRoomCopy(a, template, includeStock: true);
    final c = applyRoomCopy(b, template, includeStock: true);
    expect(rows(c, 'types'), hasLength(2));
    expect(rows(c, 'items'), hasLength(1));
    expect(rows(empty, 'items'), isEmpty);
    expect(
      () => applyRoomCopy(
        empty..['planLocked'] = true,
        template,
        includeStock: true,
      ),
      throwsFormatException,
    );
  });
  test('Two zones share authorized inventory and retain individual goals', () {
    final p = plan()
      ..['items'] = [area('A', 0, 0, 14, 18), area('B', 16, 0, 14, 18)];
    final output = planGoals(p, [
      request('A', 15, kind: 1),
      request('B', 15, kind: 1),
    ]);
    final project = output['project'] as Json;
    expect(tables(project), hasLength(25));
    expect(rows(output, 'reports').map((r) => r['actual']), [15, 10]);
    expect(rows(project, 'items').first['layoutGoal']['goal'], 15);
  });
  test('Scene and meal seating can be committed together', () {
    final p = plan()
      ..['items'] = [
        area('A', 0, 0, 13, 16),
        area('B', 15, 3, 14, 16),
        area('Stage', 18, 0, 7, 2)..['zoneExclusion'] = 'Oui',
      ];
    final result = planGoals(p, [
      request('A', 12),
      request('B', 8, kind: 1)..addAll({
        'mode': 'Scène',
        'scene': 'Stage',
        'side': 'Bas',
        'aisles': 0,
      }),
    ]);
    expect(rows(result, 'reports').map((r) => r['actual']), [12, 8]);
  });
  test('Overlapping planning scopes cannot consume each other’s furniture', () {
    final p = plan()
      ..['items'] = [area('A', 0, 0, 13, 16), area('B', 12, 0, 13, 16)];
    expect(
      () => planGoals(p, [request('A', 12), request('B', 6)]),
      throwsFormatException,
    );
    expect(tables(p), isEmpty);
  });
  test('Linear goals above one hundred metres use the full request', () {
    expect(
      seatMix(30000, {'big': 200, 'short': 100}, {'big': 180, 'short': 120}),
      {'big': 166, 'short': 1},
    );
  });
  test(
    'A mixed selection obtains 200 usable seats with six and four seat stock',
    () {
      final p = plan()..remove('comfort');
      p['room']['width'] = 80.0;
      p['room']['height'] = 40.0;
      final output = planGoals(p, [request('', 200)]);
      expect(rows(output, 'reports').single['actual'], 200);
      expect(tables(output['project']).length, 34);
    },
  );
  test('Oblique layout can be requested for an area independently', () {
    final p = plan()..['items'] = [area('A', 1, 1, 25, 18)];
    final output = planGoals(p, [
      request(
        'A',
        12,
      )..addAll({'mode': 'Oblique', 'style': obliqueLayouts[2], 'angle': 35.0}),
    ]);
    final after = output['project'] as Json;
    expect(tables(after), isNotEmpty);
    expect(tables(after).every((i) => layoutInScope(after, 'A', i)), isTrue);
    expect(tables(after).every((i) => number(i['angle']) != 0), isTrue);
  });
  for (final size in [const Size(1024, 650), const Size(1920, 1080)]) {
    testWidgets('Library and goal controls at $size', (t) async {
      desktop(t);
      t.view.physicalSize = size;
      final p = plan();
      await t.pumpWidget(Tableo(store: MemoryStore([p])));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Mes salles').first);
      await t.tap(find.text('Mes salles').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer la salle actuelle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      expect(find.text('Créer un événement ici'), findsOneWidget);
      await t.tap(find.text('Plan de salle').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Objectifs et zones'));
      await t.pumpAndSettle();
      expect(find.text('Chercher la capacité maximale'), findsOneWidget);
      if (size.width > 1500) {
        await t.tap(find.text('Chercher la capacité maximale'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).last, '16');
        await t.tap(find.text('Voir le résultat'));
        await waitForText(t, 'Aperçu de la disposition');
        expect(tables(p), isEmpty);
        await t.tap(find.text('Appliquer'));
        await t.pumpAndSettle();
        expect(workspaceStats(p)['capacity'], 16);
        await t.tap(find.byTooltip('Annuler'));
        await t.pumpAndSettle();
      } else {
        await t.tap(find.text('Annuler'));
        await t.pumpAndSettle();
      }
      expect(tables(p), isEmpty);
      expect(t.takeException(), isNull);
    });
  }
}
