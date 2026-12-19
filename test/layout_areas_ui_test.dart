import 'plan_gestures.dart';

import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/main.dart';
import 'package:tableo/domain.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'mixed_furniture_ui_test.dart' show choose, field;
import 'layout_areas_test.dart' show fixture, area;
import 'joining_test.dart' show table, type;

void main() {
  testWidgets('A stage can be marked on a zone named Podium', (t) async {
    desktop(t);
    final p = fixture()
      ..['items'] = <Json>[
        area('Podium', 1, 1, 8, 4)..['zoneExclusion'] = 'Oui',
      ];
    final store = SnapshotStore()..saved = p;
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    final zone = find.byKey(const ValueKey('plan-item-Podium'));
    await tapPlanItem(t, zone);
    await t.pump(const Duration(milliseconds: 70));
    await tapPlanItem(t, zone);
    await t.pumpAndSettle();
    final stage = find.text('Utiliser cette zone comme scène');
    await t.ensureVisible(stage);
    await t.pumpAndSettle();
    await t.tap(stage);
    await t.pumpAndSettle();
    await t.tap(find.text('Enregistrer').last);
    await t.pumpAndSettle();
    expect(rows(store.saved, 'items').first['stage'], 'Oui');
  });
  testWidgets(
    'Other furniture is an inventory category without seating fields',
    (t) async {
      desktop(t);
      final store = SnapshotStore();
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tap(find.text('Mobilier').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Ajouter du mobilier'));
      await t.pumpAndSettle();
      await t.tap(find.text('Autre mobilier').last);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(field('Nom du type')).controller!.text,
        'Nouveau mobilier',
      );
      expect(field('Capacité par défaut (0 = service)'), findsNothing);
      await t.enterText(field('Nom du type'), 'Grille sur pied');
      await t.ensureVisible(find.text('Enregistrer').last);
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      final model = rows(store.saved, 'types').last;
      expect(model['shape'], 'autre');
      expect(model['capacity'], 0);
      expect(model['usage'], 'Service');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Area dropdown and model checkboxes limit arrangement; cancellation is unchanged',
    (t) async {
      desktop(t);
      final p = fixture();
      p['items'] = <Json>[
        area('A', 0, 0, 14, 14),
        area('B', 16, 0, 14, 14),
        table('A1', 6, 6)..['type'] = 'meals',
        table('B1', 20, 6)..['type'] = 'meals',
      ];
      final store = SnapshotStore()..saved = p;
      await t.pumpWidget(
        Tableo(store: store, arrangementRunner: (p) async => arrangeProject(p)),
      );
      await t.pumpAndSettle();
      final original = jsonEncode(store.saved);
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Zone et mobilier à disposer'));
      await t.pumpAndSettle();
      await choose(t, 'Zone à aménager', 'A');
      await t.ensureVisible(find.text('Annuler').last);
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      expect(jsonEncode(store.saved), original);
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Zone et mobilier à disposer'));
      await t.pumpAndSettle();
      await choose(t, 'Zone à aménager', 'A');
      await t.ensureVisible(find.text('Réglages avancés'));
      await t.tap(find.text('Réglages avancés'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Appui sur les limites de la zone'));
      await choose(t, 'Appui sur les limites de la zone', 'Haut + bas');
      await t.ensureVisible(find.text('Disposer').last);
      await t.tap(find.text('Disposer').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Appliquer'));
      await t.pumpAndSettle();
      expect(store.saved['layoutSelection']['area'], 'A');
      expect(
        rows(
          store.saved,
          'items',
        ).firstWhere((i) => i['id'] == 'A')['layoutSettings']['wallSupport'],
        'Haut + bas',
      );
      final a = rows(store.saved, 'items').firstWhere((i) => i['id'] == 'A1'),
          b = rows(store.saved, 'items').firstWhere((i) => i['id'] == 'B1');
      expect(a['x'] != 6 || a['y'] != 6, true);
      expect(b['x'], 20);
      expect(b['y'], 6);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Inventory insertion offers area destination and cancel preserves the plan',
    (t) async {
      desktop(t);
      final p = fixture();
      p['items'] = <Json>[area('Repas', 0, 0, 12, 12)];
      p['types'] = <Json>[type('tables', quantity: 3, limit: 3)];
      final store = SnapshotStore()..saved = p;
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.tap(find.text('Mobilier').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Ajouter au plan').first);
      await t.pumpAndSettle();
      expect(find.text('Ajouter dans'), findsOneWidget);
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      expect(tables(store.saved), isEmpty);
      await t.tap(find.text('Ajouter au plan').first);
      await t.pumpAndSettle();
      await choose(t, 'Ajouter dans', 'Repas');
      await t.tap(find.text('Ajouter').last);
      await t.pumpAndSettle();
      expect(tables(store.saved), hasLength(1));
      expect(
        layoutContains(
          rows(store.saved, 'items').first,
          tables(store.saved).first,
        ),
        true,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Zone properties on double click and area layout on right click',
    (t) async {
      desktop(t);
      final p = fixture();
      p['items'] = <Json>[
        area('Repas', 1, 1, 10, 10)..['zoneExclusion'] = 'Oui',
        table('T1', 2, 2)..['type'] = 'tables',
      ];
      final store = SnapshotStore()..saved = p;
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      final zone = find.byKey(const ValueKey('plan-item-Repas'));
      await tapPlanItem(t, zone);
      await t.pump(const Duration(milliseconds: 70));
      await tapPlanItem(t, zone);
      await t.pumpAndSettle();
      expect(find.text('Modifier Repas'), findsOneWidget);
      await choose(t, 'Zone aménageable', 'Oui');
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      expect(isLayoutArea(rows(store.saved, 'items').first), true);

      final mouse = await t.startGesture(
        t.getCenter(zone),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await mouse.up();
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager cette zone…'));
      await t.pumpAndSettle();
      expect(find.text('Disposition automatique'), findsOneWidget);
      expect(find.byKey(const ValueKey('layout-area-Repas')), findsOneWidget);
    },
  );
  testWidgets(
    'Global oblique arrangement does not inherit a previous chair sector',
    (t) async {
      desktop(t);
      final p = fixture();
      p['items'] = <Json>[
        area('Spectacle', 0, 0, 8, 8),
        {
          ...table('C1', 3, 3, w: .5, h: .5, capacity: 1),
          'kind': 'chair',
          'shape': 'chaise',
          'type': 'chairs',
        },
        table('T1', 18, 12)
          ..addAll({'type': 'stands', 'usage': 'Stand / exposition'}),
      ];
      p['arrangementMode'] = 'Standard';
      p['layoutSelection'] = {
        'area': 'Spectacle',
        'models': ['chairs'],
      };
      rows(p, 'items').first['layoutSettings'] = {
        'mode': 'Scène',
        'models': ['chairs'],
      };
      final store = SnapshotStore()..saved = p;
      Json? submitted;
      await t.pumpWidget(
        Tableo(
          store: store,
          arrangementRunner: (draft) async {
            submitted = clone(draft);
            return arrangeProject(draft);
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await choose(t, 'Mode de disposition', 'Tables en oblique');
      await t.ensureVisible(find.text('Disposer').last);
      await t.tap(find.text('Disposer').last);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('layout-area-')), findsOneWidget);
      await t.ensureVisible(find.text('Enregistrer').last);
      await t.tap(find.text('Enregistrer').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Appliquer'));
      await t.pumpAndSettle();
      expect(submitted, isNotNull);
      expect(submitted!['layoutSelection']['area'], '');
      expect(submitted!['layoutSelection']['models'], ['stands']);
      expect(t.takeException(), isNull);
    },
  );
}
