import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_3d.dart';

import 'ui_test.dart' show MemoryStore;
import 'attributions_test.dart' show desktop;
import 'door_plan_test.dart' show door;

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('QA3D')) return;
  final paint = find
      .descendant(
        of: find.byKey(const ValueKey('scene-3d')),
        matching: find.byType(RepaintBoundary),
      )
      .first;
  final box = t.renderObject<RenderRepaintBoundary>(paint);
  await t.runAsync(() async {
    final img = await box.toImage(pixelRatio: 1);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    await Directory('tmp').create(recursive: true);
    await File('tmp/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

Json bigRoom() {
  final p = demoProject();
  final table = clone(tables(p).first);
  p['room'] = {'name': 'Grande salle', 'width': 28.0, 'height': 26.0};
  p['groups'] = <Json>[];
  p['items'] = [
    for (var i = 0; i < 100; i++)
      {
        ...table,
        'id': 'id$i',
        'label': 'T$i',
        'x': .8 + i % 10 * 2.7,
        'y': 1.0 + i ~/ 10 * 2.5,
        'sides': 'Longs côtés',
        'capacity': 6,
      },
  ];
  return p;
}

void main() {
  if (const bool.fromEnvironment('QA3D') && Platform.isWindows) {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUpAll(() async {
      final loader = FontLoader('Roboto')
        ..addFont(
          File('C:/Windows/Fonts/segoeui.ttf')
              .readAsBytes()
              .then((b) => ByteData.sublistView(b)),
        );
      await loader.load();
    });
  }

  testWidgets(
    '3D respects plan colours, hatch density, outlines and hidden objects',
    (t) async {
      desktop(t);
      final p = demoProject();
      p['groups'] = <Json>[];
      Json item(
        String kind,
        String label,
        double x,
        double y,
        String color,
        String fill,
      ) => {
        'kind': kind,
        'label': label,
        'id': label,
        'shape': 'rectangle',
        'w': 2.5,
        'h': 1.7,
        'x': x,
        'y': y,
        'zoneColor': color,
        'zoneFill': fill,
      };
      final zone = item('zone', 'Repas', 1, 1, 'Rose', 'Plein');
      final obstacle = item('obstacle', 'Pilier', 5, 1, 'Vert', 'Plein');
      p['items'] = [
        zone,
        obstacle,
        item('zone', 'Scène', 8, 4, 'Orange', 'Hachures'),
        item('zone', 'Contour', 1, 5, 'Violet', 'Contour seul')
          ..['shape'] = 'cercle',
        item('zone', 'Masquée', 2, 3, 'Jaune', 'Invisible'),
        item('obstacle', 'Réserve', 5, 5, 'Bleu', 'Hachures croisées')
          ..['shape'] = 'triangle',
      ];
      expect(RoomScene(p, {}).objects.length, 5);
      Future<(int, int)> pixels(String style) async {
        zone['zoneFill'] = obstacle['zoneFill'] = style;
        await t.pumpWidget(
          MaterialApp(
            home: RoomViewer(
              key: ValueKey(style),
              project: p,
              conflicts: const {},
            ),
          ),
        );
        await t.pumpAndSettle();
        if (style == 'Hachures croisées') await capture(t, 'room3d-styles');
        final box = t.renderObject<RenderRepaintBoundary>(
          find
              .descendant(
                of: find.byKey(const ValueKey('scene-3d')),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        return (await t.runAsync(() async {
          final image = await box.toImage();
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          image.dispose();
          int pink = 0, green = 0;
          for (var i = 0; i < bytes.lengthInBytes; i += 4) {
            final rgba = bytes.getUint32(i);
            if (rgba == 0xf3c4d6ff) pink++;
            if (rgba == 0xa9d8bfff) green++;
            if (rgba == 0xf6dc96ff) fail('Invisible zone painted');
          }
          return (pink, green);
        }))!;
      }

      final full = await pixels('Plein');
      final hatch = await pixels('Hachures');
      final cross = await pixels('Hachures croisées');
      expect(full.$1, greaterThan(hatch.$1));
      expect(full.$2, greaterThan(hatch.$2));
      expect(hatch.$1, greaterThan(cross.$1));
      expect(hatch.$2, greaterThan(cross.$2));
      expect(cross.$1, greaterThan(100));
      expect(cross.$2, greaterThan(100));
      expect(await pixels('Contour seul'), (0, 0));
      expect(t.takeException(), isNull);
    },
  );

  test('Scene respects seating and never adds visitor chairs to stands', () {
    final p = demoProject();
    final t = tables(p).first;
    p['items'] = [t];
    p['groups'] = <Json>[];
    expect(RoomScene(p, {}).chairs, 6);
    t['usage'] = furnitureUses[1];
    expect(RoomScene(p, {}).chairs, 0);
    t['usage'] = furnitureUses.first;
    t['seating'] = 'Bancs';
    expect(RoomScene(p, {}).chairs, 0);
    t['seating'] = 'Chaises';
    t['angle'] = 35.0;
    expect(RoomScene(p, {}).chairs, 6);
    expect(RoomScene(bigRoom(), {}).chairs, 600);
  });
  testWidgets(
    'Inspection and double click keep the table in view and respect independent display choices',
    (t) async {
      desktop(t);
      final p = demoProject();
      allocate(p);
      final table = tables(p).first;
      p['items'] = [table];
      table['x'] = (number(p['room']['width']) - number(table['w'])) / 2;
      table['y'] = (number(p['room']['height']) - number(table['h'])) / 2;
      final group =
          tablePeople(p, table).nonNulls.first['group']['name'] as String;
      final person = tablePeople(p, table).nonNulls.first;
      final index = person['index'] as int;
      person['group']['seats'] = [
        for (var i = 0; i <= index; i++)
          <String, dynamic>{if (i == index) 'name': 'TestMarion'},
      ];
      await t.pumpWidget(
        MaterialApp(
          home: RoomViewer(project: p, conflicts: const {}),
        ),
      );
      await t.pumpAndSettle();
      final scene = find.byKey(const ValueKey('scene-3d'));
      await t.tap(scene);
      await t.pump();
      expect(find.textContaining(group), findsOneWidget);
      expect(find.textContaining('TestMarion'), findsOneWidget);
      expect(find.text('Présentation'), findsNothing);
      await t.tap(scene);
      await t.pumpAndSettle();
      expect(find.text('100 %'), findsNothing);
      await t.tap(find.text('Affichage'));
      await t.pumpAndSettle();
      await t.tap(find.text('Noms des participants'));
      await t.pumpAndSettle();
      expect(find.textContaining('TestMarion'), findsNothing);
      expect(find.textContaining(group), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Pivoter à droite'));
      await t.pumpAndSettle();
      await t.tap(scene);
      await t.pumpAndSettle();
      expect(find.text('Centrer et zoomer'), findsOneWidget);
      expect(find.textContaining(group), findsOneWidget);
      expect(find.textContaining('TestMarion'), findsNothing);
      await t.tap(find.text('Affichage'));
      await t.pumpAndSettle();
      await t.tap(find.text('Noms des réservations'));
      await t.pumpAndSettle();
      await t.tap(find.text('Noms des participants'));
      await t.pumpAndSettle();
      expect(find.textContaining(group), findsNothing);
      expect(find.textContaining('TestMarion'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tap(find.text('Affichage'));
      await t.pumpAndSettle();
      await t.tap(find.text('Noms des participants'));
      await t.pumpAndSettle();
      expect(find.textContaining('TestMarion'), findsNothing);
      expect(find.textContaining(group), findsNothing);
      expect(find.text('Besoin particulier'), findsOneWidget);
      await t.tap(find.text('Besoins particuliers'));
      await t.pumpAndSettle();
      expect(find.text('Besoin particulier'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  test(
    '3D handles oppose the 2D hinge on every wall in both winding orders',
    () {
      final p = newProject('Portes');
      for (final outline in ['', '0,0;0,9;12,9;12,0']) {
        p['room']['polygon'] = outline;
        for (var wall = 0; wall < 4; wall++) {
          for (final opening in doorOpenings.skip(1)) {
            final item = door(wall, opening);
            p['items'] = <Json>[item];
            final swing = doorPlanGeometry(p, item)!.swing!;
            final hinge = Offset(swing.hinge.x, swing.hinge.y);
            final scene = RoomScene(p, {});
            final expected = hinge + (scene.doorCenters.single - hinge) * 1.58;
            expect(
              (scene.doorHandles.single - expected).distance,
              lessThan(1e-6),
              reason: '$outline / $wall / $opening',
            );
          }
        }
      }
    },
  );
  testWidgets('Two doors on the same wall have mirrored handles', (t) async {
    desktop(t);
    final p = newProject('Portes');
    p['items'] = <Json>[
      door(0, 'Intérieur gauche')..addAll({'x': 3.0, 'label': 'Gauche'}),
      door(0, 'Intérieur droite')
        ..addAll({'x': 7.0, 'label': 'Droite', 'id': 'right'}),
    ];
    final scene = RoomScene(p, {});
    expect(scene.doorHandles.first.dx, closeTo(3.79, 1e-6));
    expect(scene.doorHandles.last.dx, closeTo(7.21, 1e-6));
    await t.pumpWidget(
      MaterialApp(
        home: RoomViewer(project: p, conflicts: const {}),
      ),
    );
    await t.pumpAndSettle();
    await capture(t, 'room3d-hinges');
    expect(t.takeException(), isNull);
  });
  testWidgets('Doors attach to a wall and only table seating can be hidden', (
    t,
  ) async {
    desktop(t);
    final p = demoProject();
    final door = <String, dynamic>{
      'kind': 'door',
      'id': 'door',
      'label': 'Porte',
      'x': 5.0,
      'y': 1.0,
      'w': 1.0,
      'h': 1.0,
    };
    final chair = <String, dynamic>{
      ...tables(p).first,
      'id': 'solo',
      'kind': 'chair',
      'label': 'C1',
      'shape': 'chaise',
      'w': .5,
      'h': .5,
      'x': 4.0,
      'y': 7.0,
      'capacity': 1,
    };
    rows(p, 'items').addAll([door, chair]);
    final before = clone(p);
    final scene = RoomScene(p, {});
    expect(scene.doorCenters.single, const Offset(5.5, 0));
    expect(scene.doorHandles.single.dx, closeTo(5.79, 1e-6));
    expect(scene.hasTableSeats, isTrue);
    await t.pumpWidget(
      MaterialApp(
        home: RoomViewer(project: p, conflicts: const {}),
      ),
    );
    await t.pumpAndSettle();
    final toggle = find.widgetWithText(
      CheckboxMenuButton,
      'Assises des tables',
    );
    await t.tap(find.text('Affichage'));
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(t.widget<CheckboxMenuButton>(toggle).value, isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(toggle, findsNothing);
    await capture(t, 'room3d-doors');
    expect(p, before);
    await t.tap(find.text('Affichage'));
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(t.widget<CheckboxMenuButton>(toggle).value, isTrue);
    p['items'] = [door, chair];
    expect(RoomScene(p, {}).hasTableSeats, isFalse);
    expect(t.takeException(), isNull);
  });
  for (final locked in [false, true]) {
    testWidgets(
      '3D navigation leaves 2D and bookings untouched, locked=$locked',
      (t) async {
        desktop(t);
        final p = demoProject();
        allocate(p);
        p['eventLocked'] = locked;
        final before = clone(p);
        await t.pumpWidget(Tableo(store: MemoryStore([p])));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('open-3d')));
        await t.pumpAndSettle();
        expect(find.text('Lecture seule'), findsOneWidget);
        final canvas = find.byKey(const ValueKey('scene-3d'));
        await capture(t, 'room3d');
        await t.drag(canvas, const Offset(135, -16));
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.delete);
        await t.sendEventToBinding(
          PointerScrollEvent(
            position: t.getCenter(canvas),
            scrollDelta: const Offset(0, -510),
          ),
        );
        await t.pumpAndSettle();
        await capture(t, 'room3d-close');
        expect(find.text('Masquer les données personnelles'), findsNothing);
        await t.tap(find.text('Affichage'));
        await t.pumpAndSettle();
        for (final name in [
          'Noms des réservations',
          'Noms des participants',
          'Besoins particuliers',
        ]) {
          await t.tap(find.text(name));
          await t.pumpAndSettle();
        }
        await t.tap(find.text('Mobilier en couleurs naturelles'));
        await t.pumpAndSettle();
        await t.tap(find.text('Couleurs d’occupation'));
        await t.pumpAndSettle();
        expect(find.text('Complet'), findsNothing);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Vue d’ensemble'));
        await t.pumpAndSettle();
        await capture(t, 'room3d-show');
        await t.tap(find.byKey(const ValueKey('return-2d')));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('open-3d')), findsOneWidget);
        expect(p, before);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Large hall with 600 chairs renders and orbits in a short window',
    (t) async {
      desktop(t);
      t.view.physicalSize = const Size(1024, 650);
      await t.pumpWidget(
        MaterialApp(
          home: RoomViewer(project: bigRoom(), conflicts: const {}),
        ),
      );
      await t.pumpAndSettle();
      final viewer = find.byKey(const ValueKey('scene-3d'));
      await t.drag(viewer, const Offset(180, 20));
      await t.pumpAndSettle();
      await capture(t, 'room3d-many');
      expect(t.takeException(), isNull);
    },
  );
}
