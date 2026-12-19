import 'dart:math';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/door_plan_painter.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;

Json door(int wall, String opening) => {
  'id': 'd$wall',
  'label': 'P$wall',
  'kind': 'door',
  'shape': 'rectangle',
  'fixed': false,
  'x': [5.0, 11.6, 5.0, 0.0][wall],
  'y': [0.0, 4.0, 8.6, 4.0][wall],
  'w': wall.isEven ? 1.0 : .4,
  'h': wall.isEven ? .4 : 1.0,
  'opening': opening,
  'doorPmr': wall == 2 ? 'Oui' : 'Non',
};

void main() {
  test('Door swings use the correct hinge from inside on every wall', () {
    final p = newProject('Essai');
    for (final poly in ['', '0,0;0,9;12,9;12,0']) {
      p['room']['polygon'] = poly;
      for (var wall = 0; wall < 4; wall++) {
        final along = Offset.fromDirection(wall * pi / 2);
        final inward = Offset(-along.dy, along.dx);
        final mid = [
          const Offset(5.5, 0),
          const Offset(12, 4.5),
          const Offset(5.5, 9),
          const Offset(0, 4.5),
        ][wall];
        for (final opening in doorOpenings.skip(1)) {
          final d = door(wall, opening);
          final mark = doorPlanGeometry(p, d)!;
          expect(mark.clearance, doorAccessSpace(p, d));
          final arc = mark.swing!;
          final hinge = Offset(arc.hinge.x, arc.hinge.y);
          expect(
            (hinge - mid - along * (opening.endsWith('gauche') ? -.5 : .5))
                .distance,
            lessThan(1e-6),
          );
          expect(arc.radius, closeTo(1, 1e-6));
          final opened = Offset.fromDirection(
            arc.start + arc.sweep,
            arc.radius,
          );
          expect(
            (opened - inward * (opening.startsWith('Intérieur') ? 1 : -1))
                .distance,
            lessThan(1e-6),
          );
        }
      }
    }
    expect(doorPlanGeometry(p, door(0, 'Non précisé')), isNull);
    expect(doorPlanGeometry(p, door(2, 'Non précisé'))!.swing, isNull);
  });
  testWidgets('Display controls independently switch the two door overlays', (
    t,
  ) async {
    desktop(t);
    final store = SnapshotStore()..saved = newProject('Essai');
    store.saved['items'] = [
      for (int i = 0; i < 4; i++) door(i, doorOpenings[i + 1]),
    ];
    final before = clone(store.saved);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: Tableo(store: store),
      ),
    );
    await t.pumpAndSettle();
    DoorPlanPainter layer() =>
        t
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('door-plan-overlay')),
                )
                .painter!
            as DoorPlanPainter;
    expect(layer().swings, true);
    expect(layer().clearance, false);
    Future<void> toggle(String label) async {
      final btn = find.byKey(const ValueKey('plan-tool-display'));
      await t.ensureVisible(btn);
      await t.pumpAndSettle();
      await t.tap(btn);
      await t.pumpAndSettle();
      await t.tap(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(CheckedPopupMenuItem<String>),
        ),
      );
      await t.pumpAndSettle();
    }

    await toggle('Dégagements des portes');
    expect(layer().clearance, true);
    if (const bool.fromEnvironment('QA_DOORS')) {
      await t.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('tmp/door-plan.png')
            .writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }
    await toggle('Sens d’ouverture des portes');
    expect(layer().swings, false);
    expect(layer().clearance, true);
    expect(store.saved['planView']['doorSwings'], false);
    expect(store.saved['planView']['doorClearance'], true);
    expect(store.saved['items'], before['items']);
    expect(t.takeException(), isNull);
  });
}
