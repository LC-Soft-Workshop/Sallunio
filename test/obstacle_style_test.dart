import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/plan_export.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'mixed_furniture_ui_test.dart' show field, dropdown, choose, save;

void main() {
  testWidgets(
    'Green obstacle keeps its fill and can be restyled by double click',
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
      await t.tap(find.text('Obstacle').last);
      await t.pumpAndSettle();
      await t.enterText(field('Hauteur de l’obstacle (m)'), '1,75');
      await choose(t, 'Couleur', 'Vert');
      await choose(t, 'Remplissage', 'Hachures');
      await save(t);
      final item = rows(store.saved, 'items').single;
      expect(item['kind'], 'obstacle');
      expect(item['obstacleHeight'], 1.75);
      expect(item['zoneColor'], 'Vert');
      expect(item['zoneFill'], 'Hachures');
      expect(
        (Canvas canvas) =>
            ItemPainter(item, true).paint(canvas, const Size(80, 80)),
        paints
          ..rrect(color: const Color(0xffa9d8bf))
          ..line(),
      );
      expect(planSvg(store.saved, withGrid: false), contains('#a9d8bf'));
      final object = find.byKey(ValueKey('plan-item-${item['id']}'));
      final point = t.getCenter(object);
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 90));
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(dropdown('Couleur'), findsOneWidget);
      expect(dropdown('Remplissage'), findsOneWidget);
      expect(find.text('Vert'), findsOneWidget);
      expect(find.text('Hachures'), findsOneWidget);
      expect(find.text('Zone aménageable'), findsNothing);
      await t.enterText(field('Hauteur de l’obstacle (m)'), '2,5');
      await choose(t, 'Couleur', 'Rose');
      await choose(t, 'Remplissage', 'Contour seul');
      await save(t);
      final edited = rows(store.saved, 'items').single;
      expect(edited['obstacleHeight'], 2.5);
      expect(edited['zoneColor'], 'Rose');
      expect(edited['zoneFill'], 'Contour seul');
      expect(edited['kind'], 'obstacle');
      expect(
        planSvg(store.saved, withGrid: false),
        contains('stroke="#9e7f8b"'),
      );
      expect(t.takeException(), isNull);
    },
  );
  test(
    'Legacy obstacles remain grey and invisible obstacles stay out of exports',
    () {
      final item = <String, dynamic>{'kind': 'obstacle'};
      expect(planColorName(item), 'Gris');
      expect(planFill(item), 'Plein');
      item['zoneFill'] = 'Invisible';
      expect(visibleInPlanPdf(item), isFalse);
    },
  );
}
