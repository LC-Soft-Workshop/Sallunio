import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/event_setup.dart';
import 'package:tableo/comfort_profiles.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'contextual_comfort_test.dart' show openComfort;
import 'mixed_furniture_ui_test.dart' show choose, save;
import 'joining_test.dart' show table;
import 'layout_areas_test.dart' show fixture, area;

void main() {
  test(
    'Personalized activities filter comfort without removing advanced uses',
    () {
      final p = newProject('Essai')
        ..['activities'] = ['Personnalisé']
        ..['planningNeeds'] = ['audience'];
      expect(relevantComfortField(p, 'seatWidth'), false);
      expect(relevantComfortField(p, 'exhibitorGap'), false);
      expect(relevantComfortField(p, 'rowGap'), true);
      p['planningNeeds'] = ['tables', 'stands'];
      expect(relevantComfortField(p, 'seatWidth'), true);
      expect(relevantComfortField(p, 'exhibitorGap'), true);
      expect(relevantComfortField(p, 'rowGap'), false);
      for (final name in comfortProfileNames) {
        p['comfort'] = comfortPreset(p, name);
        validateProject(p);
      }
    },
  );
  testWidgets('Profiles, manual overrides, cancel and hidden values', (
    t,
  ) async {
    desktop(t);
    final p = newProject('Test')..['activities'] = ['Loto'];
    p['comfort'] = {...comfortableDefaults(p), 'exhibitorGap': 2.7};
    final store = SnapshotStore()..saved = p;
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    await openComfort(t);
    await t.tap(find.byKey(const ValueKey('comfort-Compact')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('comfort-sharedGap')), findsOneWidget);
    expect(find.byType(ComfortSketch), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('comfort-Spacieux')));
    await t.pumpAndSettle();
    expect(find.textContaining('PMR · 1,80 m'), findsOneWidget);
    final width = find.byKey(const ValueKey('comfort-seatWidth'));
    await t.ensureVisible(width);
    await t.enterText(width, '0,62');
    await t.pumpAndSettle();
    expect(find.widgetWithText(Chip, 'Personnalisé'), findsOneWidget);
    expect(find.textContaining('Par personne · 0,62 m'), findsOneWidget);
    await save(t);
    expect(store.saved['comfort']['exhibitorGap'], 2.7);
    expect(store.saved['comfort']['seatWidth'], .62);
    expect(store.saved['comfort']['aisleWidth'], 1.5);
    await openComfort(t);
    await t.tap(find.byKey(const ValueKey('comfort-Compact')));
    await t.pumpAndSettle();
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    expect(store.saved['comfort']['sharedClearance'], false);
  });
  testWidgets(
    'Only movable models and modes inside the active area are offered',
    (t) async {
      desktop(t);
      final p = fixture();
      p['items'] = <Json>[
        area('Public', 0, 0, 8, 8),
        {
          ...table('C1', 3, 3, w: .5, h: .5, capacity: 1),
          'kind': 'chair',
          'shape': 'chaise',
          'type': 'chairs',
        },
        table('T1', 18, 12)
          ..addAll({'type': 'stands', 'usage': 'Stand / exposition'}),
        table('T2', 4, 4)..addAll({'type': 'meal', 'fixed': true}),
      ];
      await t.pumpWidget(Tableo(store: SnapshotStore()..saved = p));
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await choose(t, 'Zone à aménager', 'Public');
      expect(
        find.byKey(const ValueKey('layout-shared-clearance')),
        findsNothing,
      );
      Future<void> check(List<String> labels) async {
        expect(find.text('Standard'), findsOneWidget);
        for (final name in [
          'Sièges face à une scène',
          'Tables en oblique',
          'Parcours des exposants en S',
        ]) {
          expect(
            find.text(name),
            labels.contains(name) ? findsWidgets : findsNothing,
          );
        }
      }

      await check(['Sièges face à une scène']);
      await choose(t, 'Zone à aménager', 'Hors zones d’aménagement');
      await check(['Tables en oblique', 'Parcours des exposants en S']);
    },
  );
}
