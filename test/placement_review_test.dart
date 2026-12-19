import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'joining_test.dart' show table;
import 'pmr_group_cohesion_test.dart' show group, fixture;
import 'attributions_test.dart' show desktop, SnapshotStore;
import 'guided_helpers.dart' show waitForText;

Json narrow() {
  final a = table('A', 5, 4)..['fixed'] = true;
  final b = table('B', 5, 6);
  return fixture([a, b], [])
    ..['joining'] = 'Aucun'
    ..['room'] = <String, dynamic>{
      'name': 'Salle fictive',
      'width': 30.0,
      'height': 20.0,
    };
}

void main() {
  test('A partial locked booking stays partial on a numbered plan', () {
    final g = group('Family', 2)
      ..['locked'] = true
      ..['alloc'] = [
        {'table': 'A', 'count': 1},
      ];
    g['seats'][0].addAll({'table': 'A', 'slot': 2});
    final a = table('A', 4, 4)..['blockedSlots'] = [5];
    final p = fixture([a], [g]);
    allocate(p);
    expect(occupancy(p, 'A'), 1);
    expect(g['seats'][0]['slot'], 2);
    expect(g['seats'][1]['table'], isNull);
  });
  test('A split group keeps a companion with the person they assist', () {
    final g = group('Family', 8, pmr: true)
      ..['alloc'] = [
        {'table': 'A', 'count': 4},
        {'table': 'B', 'count': 4},
      ];
    g['seats'][7]['companion'] = '1';
    expect(groupTablePeople(g)['A'], containsAll([0, 7]));
    g['seats'][7]['table'] = 'B';
    expect(groupTablePeople(g)['B'], containsAll([0, 7]));
  });
  test('A numbered seat pinned on a table survives automatic allocation', () {
    final g = group('Family', 2);
    g['seats'][0].addAll({'table': 'B', 'slot': 2, 'fixed': true});
    final b = table('B', 10, 4);
    final p = fixture([table('A', 4, 4), b], [g]);
    allocate(p);
    expect(tablePeople(p, b)[2]?['index'], 0);
    expect(occupancy(p, 'B'), 2);
  });
  test('Checks flag new conflicts before applying without flagging an unchanged draft', () {
    final draft = narrow(), p = clone(draft);
    tables(p).last['y'] = 9.0;
    expect(newCriticalFindings(p, draft).single.itemIds, ['A', 'B']);
    expect(newCriticalFindings(draft, clone(draft)), isEmpty);
    expect(
      proposeCorrection(draft..['planLocked'] = true, ['A', 'B'], 'move'),
      isNull,
    );
  });
  test('A linked row moves together, or stays put if one member is fixed', () {
    final a = table('A', 5, 4)..['fixed'] = true;
    final b = table('B', 5, 6), c = table('C', 6.8, 6);
    final p = fixture([a, b, c], []);
    final proposal = proposeCorrection(p, ['A', 'B'], 'move')!;
    final after = tables(proposal['project']);
    expect(after[1]['y'], after[2]['y']);
    expect(joinedEdges(p, after[1], after[2]), isNotNull);
    c['fixed'] = true;
    expect(proposeCorrection(p, ['A', 'B'], 'move'), isNull);
  });
  test('Eight people prefer a continuous row over an isolated empty table', () {
    final g = group('Family', 8);
    final p = fixture(
      [table('Isolated', 2, 3), table('B', 8, 7), table('C', 9.8, 7)],
      [g],
    )..['activities'] = ['Loto'];
    allocate(p);
    expect(occupancy(p, 'Isolated'), 0);
    expect(occupancy(p, 'B') + occupancy(p, 'C'), 8);
  });
  test(
    'A linked companion sits next to their wheelchair, before other guests',
    () {
      final g = group('Family', 4, pmr: true)
        ..['alloc'] = [
          {'table': 'A', 'count': 4},
        ];
      g['seats'][3]['companion'] = '1';
      final a = table('A', 5, 5)
        ..['adaptedPlaces'] = [
          {'slot': 0, 'width': .9, 'depth': 1.3},
        ];
      final p = fixture([a], [g]);
      final people = tablePeople(p, a);
      expect(people[0]?['index'], 0);
      expect(people[1]?['index'], 3);
    },
  );
  test('Separation is respected on a mixed numbered plan', () {
    final a = group('A', 2)..['separate'] = 'B';
    final b = group('B', 2);
    final p = fixture(
      [
        table('T1', 3, 4),
        table('T2', 10, 4),
        {...table('chair', 20, 8, w: .5, h: .5, capacity: 1), 'kind': 'chair'},
      ],
      [a, b],
    );
    allocate(p);
    expect(assignedTables(p, a), isNotEmpty);
    expect(assignedTables(p, b), isNotEmpty);
    expect(
      assignedTables(p, a).toSet().intersection(assignedTables(p, b).toSet()),
      isEmpty,
    );
  });
  test('Measured gap and correction keep fixed items intact', () {
    final p = narrow(), before = clone(p);
    final f = preparationFindings(p).single;
    expect(f.measured, closeTo(1.2, .001));
    expect(f.requiredGap, eventTableGap(p));
    final fixed =
        proposeCorrection(p, f.itemIds, f.repair!)!['project'] as Json;
    expect(p, before);
    expect(tables(fixed).first, tables(p).first);
    expect(issues(fixed), isEmpty);
    expect(
      number(tables(fixed).last['y']),
      closeTo(4.8 + eventTableGap(p), .001),
    );
    tables(p).last['fixed'] = true;
    expect(proposeCorrection(p, f.itemIds, f.repair!), isNull);
  });
  test('Moving away from a barrier cannot displace the barrier', () {
    final zone = {
      'id': 'Z',
      'label': 'Cuisine',
      'kind': 'zone',
      'zoneExclusion': 'Oui',
      'x': 3.0,
      'y': 1.0,
      'w': 6.0,
      'h': 3.0,
    };
    final p = fixture([zone, table('A', 5, 4.2)], []);
    final f = preparationFindings(p).single;
    final draft = proposeCorrection(p, f.itemIds, 'move')!['project'] as Json;
    expect(rows(draft, 'items').first, zone);
    expect(issues(draft), isEmpty);
  });
  test(
    'A full reallocation keeps unrelated bookings and avoids overcapacity',
    () {
      final a = group('A', 7)
        ..['alloc'] = [
          {'table': 'T1', 'count': 7},
        ];
      final b = group('B', 2)
        ..['alloc'] = [
          {'table': 'T2', 'count': 2},
        ];
      final p = fixture([table('T1', 3, 4), table('T2', 9, 4)], [a, b]);
      final fixed =
          proposeCorrection(p, ['T1'], 'allocation')!['project'] as Json;
      expect(rows(fixed, 'groups').last, b);
      expect(issues(fixed), isEmpty);
      expect(occupancy(p, 'T1'), 7);
      a['locked'] = true;
      expect(proposeCorrection(p, ['T1'], 'allocation'), isNull);
    },
  );
  testWidgets('Review, cancel, then apply one repair and undo', (t) async {
    desktop(t);
    final store = SnapshotStore()..saved = narrow();
    final before = clone(store.saved);
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    await t.tap(find.text('Contrôles').first);
    await t.pumpAndSettle();
    for (final action in ['Annuler', 'Appliquer']) {
      expect(find.textContaining('Écart actuel'), findsOneWidget);
      await t.tap(find.text('Proposer une correction'));
      await waitForText(t, 'Correction proposée');
      expect(store.saved, before);
      await t.tap(find.text(action).last);
      await t.pumpAndSettle();
    }
    expect(issues(store.saved), isEmpty);
    await t.tap(find.byTooltip('Annuler').first);
    await t.pumpAndSettle();
    expect(issues(store.saved), isNotEmpty);
    expect(t.takeException(), isNull);
  });
}
