import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/main.dart';

import 'dart:convert';

import 'joining_test.dart' show table;
import 'attributions_test.dart' show SnapshotStore, desktop;

Json object(String kind, String id, double x, double y) => {
  'id': id,
  'kind': kind,
  'label': id,
  'shape': 'rectangle',
  'x': x,
  'y': y,
  'w': 2.0,
  'h': 2.0,
  'fixed': false,
};
Json fixture() {
  final p = newProject('Contrôles fictifs');
  p['room'] = {'name': 'Salle fictive', 'width': 20.0, 'height': 12.0};
  p['groups'] = <Json>[];
  p['comfort'] = comfortableDefaults(p);
  p['items'] = [
    object('zone', 'Cuisine', 1, 1),
    object('door', 'Porte', 2, 2),
    table('A', 8, 4),
    table('B', 8.3, 4),
    table('C', 2, 8),
    table('D', 5, 8),
  ];
  return p;
}

void main() {
  test('Only non-furniture overlaps are ignorable; geometry is untouched and backup preserves the choice', () {
    final p = fixture();
    final items = clone(p)['items'];
    final soft = preparationFindings(p).singleWhere((f) => f.canIgnore);
    final hard = preparationFindings(p)
        .where((f) => !f.canIgnore)
        .map((f) => f.title)
        .toList();
    expect(hard.any((s) => s.startsWith('A / B')), true);
    expect(hard.any((s) => s.contains('passage inférieur')), true);
    setPreparationIgnored(p, soft.ignoreKey!, true);
    expect(issues(p), hard);
    expect(p['items'], items);
    final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
    expect(
      preparationFindings(restored).singleWhere((f) => f.ignored).ignoreKey,
      soft.ignoreKey,
    );
    setPreparationIgnored(restored, soft.ignoreKey!, false);
    expect(issues(restored), contains(soft.title));
  });

  test('Moved geometry requires a new review, and critical checks cannot be suppressed by a forged key', () {
    final p = fixture();
    final soft = preparationFindings(p).singleWhere((f) => f.canIgnore);
    setPreparationIgnored(p, soft.ignoreKey!, true);
    rows(p, 'items')[1]['x'] = 2.1;
    expect(preparationFindings(p).where((f) => f.ignored), isEmpty);
    expect(issues(p), contains(soft.title));
    expect(
      () => setPreparationIgnored(p, 'A / B', true),
      throwsFormatException,
    );
    (p['ignoredPreparationChecks'] as List).add('A / B');
    expect(issues(p).any((s) => s.startsWith('A / B')), true);
  });

  test('Identical labels never make a furniture collision ignorable', () {
    final p = fixture();
    rows(p, 'items')[2]['label'] = 'Cuisine';
    rows(p, 'items')[3]['label'] = 'Porte';
    final soft = preparationFindings(p).singleWhere((f) => f.canIgnore);
    setPreparationIgnored(p, soft.ignoreKey!, true);
    expect(issues(p), contains(soft.title));
    expect(
      preparationFindings(p)
          .where((f) => f.title == soft.title && !f.ignored)
          .single
          .canIgnore,
      false,
    );
  });

  test('An obstacle blocking a door is not an ignorable box overlap', () {
    final p = fixture();
    p['items'] = [
      object('door', 'Entrée', 2, 2),
      object('obstacle', 'Mur', 2.5, 2),
    ];
    expect(preparationFindings(p).single.canIgnore, false);
    expect(issues(p), isNotEmpty);
  });

  testWidgets(
    'Controls offer Ignore only for advisory overlaps and restore them reversibly',
    (t) async {
      desktop(t);
      final store = SnapshotStore()..saved = fixture();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tap(find.text('Contrôles').first);
      await t.pumpAndSettle();
      expect(find.text('Ignorer'), findsOneWidget);
      final hard = preparationFindings(store.saved)
          .firstWhere((f) => f.title.startsWith('A / B'));
      final tile = t.widget<ListTile>(
        find.widgetWithText(ListTile, hard.title),
      );
      expect(tile.trailing, isNull);
      expect(tile.onTap, isNotNull);
      expect(hard.itemIds.length, 2);
      expect((tile.leading as Icon).color, Colors.red);
      await t.tap(find.text('Ignorer'));
      await t.pumpAndSettle();
      expect(find.text('Ignorer'), findsNothing);
      expect(issues(store.saved), contains(hard.title));
      await t.ensureVisible(find.text('Remarques ignorées (1)'));
      await t.tap(find.text('Remarques ignorées (1)'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Rétablir'));
      await t.tap(find.text('Rétablir'));
      await t.pumpAndSettle();
      expect(preparationFindings(store.saved).where((f) => f.ignored), isEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
