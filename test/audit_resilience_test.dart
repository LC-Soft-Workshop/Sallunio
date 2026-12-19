import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/storage.dart';

import 'attributions_test.dart' show SnapshotStore;
import 'mixed_furniture_test.dart' show audiencePlan;
import 'mixed_furniture_ui_test.dart' show choose;

void main() {
  test(
    'Storage failure rolls back both event changes and recovery snapshot',
    () async {
      final store = Store();
      await store.open(path: Directory('tmp/fault-${uid()}').absolute.path);
      addTearDown(store.close);
      final event = demoProject();
      await store.save(event);
      final original = clone(event);
      await store.db.execute(
        "CREATE TEMP TRIGGER full_disk BEFORE INSERT ON projects BEGIN SELECT RAISE(FAIL, 'database or disk is full'); END",
      );
      event['name'] = 'Modification fictive';
      await expectLater(store.save(event), throwsA(isA<Exception>()));
      expect((await store.load()).single, original);
      expect(await store.recoveryIndex(), isEmpty);
      await store.db.execute('DROP TRIGGER full_disk');
      await store.save(event);
      expect((await store.load()).single['name'], 'Modification fictive');
    },
  );
  for (final dpi in [1.25, 1.5]) {
    testWidgets('Plan and help semantics remain usable at pixel ratio $dpi', (
      t,
    ) async {
      t.view.physicalSize = Size(1024 * dpi, 768 * dpi);
      t.view.devicePixelRatio = dpi;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final semantics = t.ensureSemantics();
      try {
        await t.pumpWidget(Tableo(store: SnapshotStore()));
        await t.pumpAndSettle();
        expect(
          t
              .getSemantics(find.byKey(const ValueKey('help-wiki')))
              .getSemanticsData()
              .label,
          contains('wiki Sallunio'),
        );
        await t.tap(find.byKey(const ValueKey('plan-focus')));
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(t.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }
  testWidgets('Aisle count zero is saved through the scene editor', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final store = SnapshotStore()..saved = audiencePlan(count: 20);
    await t.pumpWidget(
      Tableo(store: store, arrangementRunner: (p) async => arrangeProject(p)),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Aménager la salle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Réorganiser le mobilier existant'));
    await t.pumpAndSettle();
    await choose(t, 'Mode de disposition', 'Sièges face à une scène');
    await t.tap(find.text('Disposer').last);
    await t.pumpAndSettle();
    await choose(t, 'Nombre d’allées intérieures', '0');
    await t.tap(find.text('Enregistrer').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Appliquer'));
    await t.pumpAndSettle();
    expect(store.saved['audienceSettings']['aisles'], 0);
    expect(t.takeException(), isNull);
  });
}
