import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/storage.dart';
import 'package:tableo/room_3d.dart';

import 'attributions_test.dart' show desktop;
import 'ui_test.dart' show MemoryStore;

class VariantStore extends MemoryStore {
  VariantStore(super.initial);
  final plans = <String, Json>{};
  final snapshots = <String, Json>{};

  @override
  Future<void> saveWithHistory(Json event, Json before, String reason) async {
    snapshots[reason] = clone(before);
  }

  @override
  Future<List<Json>> planVariants(String project) async => [
    for (final name in plans.keys)
      {'name': name, 'id': name, 'created': '2026-01-01'},
  ];
  @override
  Future<void> addVariant(String project, String name, Json plan) async {
    plans[name] = plan;
  }

  @override
  Future<Json> readVariant(String project, String id) async =>
      clone(plans[id]!);
}

void main() {
  testWidgets(
    'Variant caption stays next to the button and actions stay right',
    (t) async {
      desktop(t);
      final p = demoProject();
      await t.pumpWidget(Tableo(store: VariantStore([p])));
      await t.pumpAndSettle();
      for (final name in [
        'A',
        'Grande salle avec scène et allée centrale pour le loto du printemps',
      ]) {
        for (final text in ['Variantes', 'Enregistrer le plan actuel']) {
          await t.tap(find.text(text));
          await t.pumpAndSettle();
        }
        await t.enterText(find.byType(TextField), name);
        await t.tap(find.text('Valider'));
        await t.pumpAndSettle();
        await t.tap(find.text('Fermer'));
        await t.pumpAndSettle();
        for (final width in [1600.0, 800.0, 680.0]) {
          t.view.physicalSize = Size(width, 800);
          await t.pumpAndSettle();
          Rect bounds(String key) => t.getRect(find.byKey(ValueKey(key)));
          expect(
            bounds('open-3d').right,
            closeTo(bounds('room-header').right, .1),
          );
          expect(
            bounds('open-variants').left - bounds('active-variant').right,
            closeTo(8, .1),
          );
          expect(find.byTooltip('Variante · $name'), findsOneWidget);
          expect(t.takeException(), isNull);
        }
      }
    },
  );
  test('A variant cannot discard a proximity preference for an entrance', () {
    final p = demoProject();
    final v = planVariant(p);
    final entry = rows(p, 'items').firstWhere((i) => i['kind'] == 'entry');
    rows(v, 'items').removeWhere((i) => i['id'] == entry['id']);
    rows(p, 'groups').first['placeProximity'] = {entry['id']: 'Proche'};
    final before = clone(p);
    expect(() => applyPlanVariant(p, v), throwsFormatException);
    expect(p, before);
  });
  test(
    'The previous recovery schema upgrades without losing old snapshots',
    () async {
      final dir = await Directory('tmp').createTemp('old-recovery-');
      final db = Store();
      await db.open(path: dir.absolute.path);
      await db.db.execute('DROP TABLE project_recovery');
      await db.db.execute(
        'CREATE TABLE project_recovery (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, data TEXT NOT NULL, created TEXT NOT NULL)',
      );
      final p = demoProject();
      await db.db.insert('project_recovery', {
        'id': 'legacy',
        'project_id': p['id'],
        'data': jsonEncode(p),
        'created': DateTime.now().toIso8601String(),
      });
      await db.close();
      final reopened = Store();
      await reopened.open(path: dir.absolute.path);
      addTearDown(reopened.close);
      expect((await reopened.recoveryIndex()).single['reason'], 'Automatique');
      expect((await reopened.recoveryEvent('legacy'))['name'], p['name']);
    },
  );
  test('Plan variants are isolated and keep current bookings, capacity limits and locks', () {
    final p = demoProject();
    final v = planVariant(p);
    expect(v.containsKey('groups'), false);
    expect(jsonEncode(v), isNot(contains('Camille')));
    final a = tables(p).first;
    final x = a['x'];
    a['x'] = 7.0;
    rows(p, 'groups').first['name'] = 'Réservation actualisée';
    final before = clone(p);
    final draft = applyPlanVariant(p, v);
    expect(tables(draft).first['x'], x);
    expect(draft['groups'], p['groups']);
    expect(p, before);
    p['planLocked'] = true;
    expect(() => applyPlanVariant(p, v), throwsFormatException);
    p.remove('planLocked');
    rows(p, 'types').first['limit'] = 0;
    expect(() => applyPlanVariant(p, v), throwsFormatException);
  });
  test('A later booking cannot be silently detached by restoring a plan', () {
    final p = demoProject();
    final v = planVariant(p);
    final t = tables(p).first;
    rows(v, 'items').removeWhere((i) => i['id'] == t['id']);
    rows(p, 'groups').first['alloc'] = [
      {'table': t['id'], 'count': 1},
    ];
    final before = clone(p);
    expect(() => applyPlanVariant(p, v), throwsFormatException);
    expect(p, before);
  });
  test('Local variants persist and history snapshots bypass the interval in one transaction', () async {
    final dir = await Directory('tmp').createTemp('variants-');
    final db = Store();
    await db.open(path: dir.absolute.path);
    final p = demoProject(), id = p['id'] as String;
    await db.save(p);
    await db.addVariant(id, 'Banquet', planVariant(p));
    await expectLater(
      db.addVariant(id, ' banquet ', planVariant(p)),
      throwsFormatException,
    );
    await db.addVariant('other', 'Banquet', planVariant(p));
    await db.close();
    final next = Store();
    await next.open(path: dir.absolute.path);
    addTearDown(next.close);
    final entry = (await next.planVariants(id)).single;
    expect(
      (await next.activeVariant(p, jsonEncode(planVariant(p))))?['name'],
      'Banquet',
    );
    final edited = clone(p)..['activeVariantId'] = entry['id'];
    tables(edited).first['x'] = 7.25;
    expect(
      (await next.activeVariant(
        edited,
        jsonEncode(planVariant(edited)),
      ))?['name'],
      'Banquet',
    );
    expect(await next.readVariant(id, entry['id']), planVariant(p));
    for (var i = 0; i < 7; i++) {
      final prior = clone(p);
      p['name'] = 'Test $i';
      await next.saveWithHistory(p, prior, 'Étape $i');
    }
    final versions = await next.recoveryIndex();
    expect(versions, hasLength(5));
    expect(versions.first['reason'], 'Étape 6');
    expect((await next.recoveryEvent(versions.first['id']))['name'], 'Test 5');
    await next.saveEvents([clone(p)..['name'] = 'Import']);
    expect((await next.recoveryIndex()).first['reason'], 'Avant import');
    await next.db.execute(
      "CREATE TEMP TRIGGER fail BEFORE INSERT ON projects BEGIN SELECT RAISE(FAIL, 'test'); END",
    );
    final state = await next.recoveryIndex();
    await expectLater(
      next.saveWithHistory(clone(p)..['name'] = 'Failed', p, 'Erreur'),
      throwsException,
    );
    expect(await next.recoveryIndex(), state);
    await next.db.execute('DROP TRIGGER fail');
    await next.delete(id);
    expect(await next.planVariants(id), isEmpty);
    expect(await next.planVariants('other'), hasLength(1));
    expect(
      (await next.recoveryIndex()).first['reason'],
      'Avant suppression de l’événement',
    );
  });
  testWidgets(
    'Previewing, cancelling, applying and undoing a variant preserve current reservations',
    (t) async {
      desktop(t);
      final p = demoProject(), store = VariantStore([p]);
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      expect(find.byTooltip('Variantes du plan'), findsOneWidget);
      await tap(find.text('Variantes'));
      await tap(find.text('Enregistrer le plan actuel'));
      await t.enterText(find.byType(TextField), 'Loto');
      await tap(find.text('Valider'));
      expect(store.plans, contains('Loto'));
      final initial = tables(p).first['x'];
      tables(p).first['x'] = 7.25;
      rows(p, 'groups').first['name'] = 'Nouvelle famille';
      final before = clone(p);
      await tap(find.text('Loto'));
      expect(
        find.widgetWithText(AlertDialog, 'Variante · Loto'),
        findsOneWidget,
      );
      await tap(find.text('Annuler').last);
      expect(p, before);
      expect(store.snapshots, isEmpty);
      await tap(find.text('Loto'));
      await tap(find.text('Appliquer'));
      expect(store.snapshots['Avant changement de variante'], before);
      expect(find.text('Variante · Loto'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.f11);
      await t.pumpAndSettle();
      expect(find.text('Variante · Loto'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(tables(p).first['x'], initial);
      expect(p['groups'], before['groups']);
      await tap(find.byTooltip('Annuler').first);
      expect(p, before);
      expect(find.text('Variante · Loto · modifiée'), findsOneWidget);
    },
  );
  testWidgets(
    'Floating toolbar switches variants and returns from 3D without leaving focus mode',
    (t) async {
      desktop(t);
      final p = demoProject(), store = VariantStore([p]);
      store.plans['Soir'] = planVariant(p);
      await t.pumpWidget(Tableo(store: store));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.f11);
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('Déplacer la barre'));
      await tap(find.byKey(const ValueKey('open-variants')));
      await tap(find.text('Soir'));
      await tap(find.text('Appliquer'));
      expect(find.text('Variante · Soir'), findsOneWidget);
      await tap(find.byKey(const ValueKey('open-3d')));
      expect(find.byType(RoomViewer), findsOneWidget);
      await tap(find.byTooltip('Zoomer'));
      expect(find.text('125 %'), findsOneWidget);
      await tap(find.text('Retour au plan 2D'));
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('Variante · Soir'), findsOneWidget);
      expect(
        t.getCenter(find.byKey(const ValueKey('open-3d'))).dy,
        greaterThan(400),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.f11);
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      await tap(find.byKey(const ValueKey('open-3d')));
      expect(find.text('100 %'), findsOneWidget);
      await tap(find.text('Retour au plan 2D'));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Variante · Soir'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'F11 focuses the whole workspace, Escape restores the original plan',
    (t) async {
      desktop(t);
      final p = demoProject(), before = clone(p);
      await t.pumpWidget(Tableo(store: MemoryStore([p])));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.f11);
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(const ValueKey('plan-toolbar')), findsNothing);
      await t.tap(find.byTooltip('Déplacer la barre'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Outils du plan'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('plan-toolbar')), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(p, before);
      expect(t.takeException(), isNull);
    },
  );
}
