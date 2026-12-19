import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'join_gap_ui_test.dart' show save;
import 'mixed_furniture_ui_test.dart' show field;

Future<void> openComfort(WidgetTester t) async {
  final settings = find.byKey(const ValueKey('plan-tool-settings'));
  await t.ensureVisible(settings);
  await t.tap(settings);
  await t.pumpAndSettle();
  await t.tap(find.text('Confort').last);
  await t.pumpAndSettle();
}

void main() {
  final gap = find.byKey(const ValueKey('comfort-stageGap'));
  final seats = find.byKey(const ValueKey('comfort-sceneGap'));
  for (final type in ['Loto', 'Brocante', 'Concert / spectacle']) {
    testWidgets('Contextual settings for $type with and without a stage', (
      t,
    ) async {
      desktop(t);
      final store = SnapshotStore()
        ..saved = newProject('Essai')
        ..saved['activities'] = [type];
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await openComfort(t);
      expect(
        find.text('Tables et assises'),
        type == 'Loto' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Stands et exposants'),
        type == 'Brocante' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Rangées de chaises et bancs'),
        type == 'Concert / spectacle' ? findsOneWidget : findsNothing,
      );
      final all = find.text('Afficher tous les réglages');
      await t.ensureVisible(all);
      await t.pumpAndSettle();
      await t.tap(all);
      await t.pumpAndSettle();
      expect(find.text('Scène'), findsNothing);
      expect(gap, findsNothing);
      expect(seats, findsNothing);
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      store.saved['items'] = [
        <String, dynamic>{
          'id': 'platform',
          'kind': 'zone',
          'shape': 'rectangle',
          'x': 1.0,
          'y': 1.0,
          'w': 2.0,
          'h': 5.0,
          'label': 'Podium',
          'stage': 'Oui',
          'stageGap': .8,
          'fixed': false,
        },
      ];
      await t.pumpWidget(Tableo(key: UniqueKey(), store: store));
      await t.pumpAndSettle();
      await openComfort(t);
      expect(find.text('Scène · Podium'), findsOneWidget);
      expect(
        seats,
        type == 'Concert / spectacle' ? findsOneWidget : findsNothing,
      );
      expect(
        gap,
        type == 'Concert / spectacle' ? findsNothing : findsOneWidget,
      );
      if (type != 'Loto') return;
      expect(t.widget<TextField>(gap).controller!.text, '0.8');
      for (final width in [0.9, 1.2, 1.4]) {
        final chip = find.byKey(ValueKey('stage-gap-$width'));
        await t.ensureVisible(chip);
        await t.pumpAndSettle();
        await t.tap(chip);
        await t.pumpAndSettle();
        expect(number(t.widget<TextField>(gap).controller!.text), width);
      }
      await t.enterText(gap, '1,25');
      await save(t);
      expect(stagePassage(preferredStage(store.saved)!), 1.25);
      await openComfort(t);
      await t.enterText(gap, '2');
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      expect(stagePassage(preferredStage(store.saved)!), 1.25);
      final point = t.getCenter(
        find.byKey(const ValueKey('plan-item-platform')),
      );
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 90));
      await t.tapAt(point);
      await t.pumpAndSettle();
      final prop = field('Passage devant la scène (m, 0 = contact possible)');
      expect(t.widget<TextField>(prop).controller!.text, '1.25');
      final zero = find.byKey(const ValueKey('stage-gap-0.0'));
      await t.ensureVisible(zero);
      await t.pumpAndSettle();
      await t.tap(zero);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(prop).controller!.text, '0');
      await save(t);
      await openComfort(t);
      expect(t.widget<TextField>(gap).controller!.text, '0.0');
    });
  }
}
