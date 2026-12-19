import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_3d.dart';
import 'package:tableo/room_library.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'mixed_furniture_ui_test.dart' show field, save;

void main() {
  test('Stage and aisle start flat, furniture follows highest platform in either order', () {
    final p = demoProject();
    final table = clone(tables(p).first)
      ..['x'] = 2.0
      ..['y'] = 2.0;
    final stage = <String, dynamic>{
      'kind': 'zone',
      'fixed': false,
      'id': 'stage',
      'label': 'Scène',
      'stage': 'Oui',
      'zoneExclusion': 'Non',
      'shape': 'rectangle',
      'x': 1.0,
      'y': 1.0,
      'w': 5.0,
      'h': 4.0,
    };
    final aisle = clone(stage)
      ..['id'] = 'aisle'
      ..['label'] = 'Allée'
      ..['stage'] = 'Non';
    p['groups'] = <Json>[];
    p['items'] = [table, stage, aisle];
    expect(RoomScene(p, {}).objects.last.topZ, 0);
    expect(RoomScene(p, {}).objects[1].topZ, 0);
    stage['zoneHeight'] = .9;
    expect(RoomScene(p, {}).objects.first.baseZ, .9);
    stage['baseZ'] = .3;
    aisle['zoneHeight'] = .1;
    p['items'] = [aisle, stage, table];
    expect(RoomScene(p, {}).objects.last.topZ, closeTo(1.96, .00001));
    table['x'] = 7.0;
    expect(RoomScene(p, {}).objects.last.baseZ, 0);
    stage['zoneExclusion'] = 'Oui';
    table['x'] = 2.0;
    expect(RoomScene(p, {}).objects.last.baseZ, .1);
    final copy = rows(roomTemplate(p), 'items').single;
    expect(copy['baseZ'], .3);
    expect(copy['zoneHeight'], .9);
    validateProject(p);
    for (final key in ['baseZ', 'zoneHeight']) {
      final invalid = clone(p);
      rows(invalid, 'items')[1][key] = -1;
      expect(() => validateProject(invalid), throwsFormatException);
    }
  });
  test(
    'Obstacle rests on the highest platform and recovers its own Z outside',
    () {
      final p = demoProject()..['groups'] = <Json>[];
      final stage = <String, dynamic>{
        'kind': 'zone',
        'shape': 'rectangle',
        'id': 's',
        'label': 'Scène',
        'fixed': false,
        'x': 1,
        'y': 1,
        'w': 4,
        'h': 4,
        'zoneExclusion': 'Non',
        'baseZ': .2,
        'zoneHeight': .7,
      };
      final obstacle = <String, dynamic>{
        'kind': 'obstacle',
        'shape': 'rectangle',
        'id': 'o',
        'label': 'Pilier',
        'fixed': true,
        'x': 2,
        'y': 2,
        'w': 1,
        'h': 1,
        'baseZ': .4,
      };
      p['items'] = [obstacle, stage];
      expect(RoomScene(p, {}).objects.first.height, 1.25);
      obstacle['obstacleHeight'] = 2.0;
      expect(RoomScene(p, {}).objects.first.topZ, closeTo(2.9, .00001));
      stage['zoneHeight'] = .1;
      expect(RoomScene(p, {}).objects.first.topZ, closeTo(2.3, .00001));
      obstacle['x'] = 7;
      expect(RoomScene(p, {}).objects.first.topZ, 2.4);
      expect(rows(roomTemplate(p), 'items').single['obstacleHeight'], 2);
      validateProject(p);
      obstacle['obstacleHeight'] = -1;
      expect(() => validateProject(p), throwsFormatException);
    },
  );
  testWidgets(
    'Zone creation and double click edit accept decimal commas and zero',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      store.saved['items'] = <Json>[];
      store.saved['groups'] = <Json>[];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final add = find.byKey(const ValueKey('plan-tool-add'));
      await t.ensureVisible(add);
      await t.pumpAndSettle();
      await t.tap(add);
      await t.pumpAndSettle();
      await t.tap(find.text('Zone').last);
      await t.pumpAndSettle();
      final base = field('Hauteur de départ Z (m, 0 = sol)');
      final thickness = field('Épaisseur 3D (m, 0 = surface plane)');
      await t.enterText(base, '0,9');
      await t.enterText(thickness, '1,1');
      final passage = field(
        'Passage devant la scène (m, 0 = contact possible)',
      );
      expect(passage, findsNothing);
      await t.enterText(field('Libellé (zone personnalisable)'), 'Scène');
      await t.pumpAndSettle();
      await t.enterText(passage, '1,15');
      await save(t);
      final zone = rows(store.saved, 'items').single;
      expect(zone['stageGap'], 1.15);
      expect(zone['baseZ'], .9);
      expect(zone['zoneHeight'], 1.1);
      final point = t.getCenter(
        find.byKey(ValueKey('plan-item-${zone['id']}')),
      );
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 90));
      await t.tapAt(point);
      await t.pumpAndSettle();
      await t.enterText(base, '0');
      await t.enterText(thickness, '0');
      await t.enterText(passage, '0');
      await save(t);
      expect(rows(store.saved, 'items').single['stageGap'], 0);
      expect(RoomScene(store.saved, {}).objects.single.topZ, 0);
    },
  );
}
