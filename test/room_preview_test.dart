import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_setup.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_library.dart';
import 'package:tableo/room_preview.dart';
import 'package:tableo/storage.dart';

import 'attributions_test.dart' show desktop;
import 'guided_helpers.dart' show finishQuestionnaire;
import 'ui_test.dart' show MemoryStore;

Json sampleRoom() {
  final event = demoProject();
  tables(event).last['x'] = 100.0;
  tables(event).first['label'] = 'Private name';
  rows(event, 'types').first['limit'] = 8;
  return roomTemplate(event)
    ..['preview'] = roomSilhouettes(event['room'], tables(event));
}

void main() {
  test(
    'Only ordinary seated room stock contributes to theoretical capacity',
    () {
      final table = rows(sampleRoom(), 'types').single;
      expect(theoreticalRoomSeats([]), 0);
      expect(
        theoreticalRoomSeats([
          table,
          {...table, 'shape': 'chaise', 'capacity': 1, 'quantity': 3},
          for (final shape in ['chaise enfant', 'emplacement PMR', 'autre'])
            {...table, 'shape': shape},
          for (final usage in ['Stand / exposition', 'Service'])
            {...table, 'usage': usage},
          {...table, 'source': 'Loué'},
        ]),
        75,
      );
    },
  );
  test('Floor area follows a non-rectangular room outline', () {
    final room = <String, dynamic>{'width': 10.0, 'height': 8.0};
    expect(roomFloorArea(room), 80);
    room['polygon'] = '0,0;10,0;10,4;5,4;5,8;0,8';
    expect(roomFloorArea(room), 60);
  });
  test('Only anonymous in-room shapes survive a local restart and stay out of exports and copies', () async {
    final r = sampleRoom();
    expect(rows(r, 'preview'), hasLength(5));
    expect(jsonEncode(r), isNot(contains('Private name')));
    expect(encodeRoom(r), isNot(contains('preview')));
    final dir = await Directory('tmp').createTemp('room-preview-');
    final store = Store();
    await store.open(path: dir.absolute.path);
    await store.saveLibrary([r]);
    await store.close();
    final reopened = Store();
    await reopened.open(path: dir.absolute.path);
    addTearDown(reopened.close);
    final restored = reopened.roomLibrary.single;
    expect(restored, r);
    final event = applyRoomCopy(
      newProject('Essai'),
      restored,
      includeStock: true,
    );
    expect(tables(event), isEmpty);
    expect(event['types'], hasLength(1));
    expect(event['groups'], isEmpty);
  });
  testWidgets('Library opens zoomable plan and wizard shows the same stock', (
    t,
  ) async {
    desktop(t);
    final r = sampleRoom();
    final store = MemoryStore()..roomLibrary = [r];
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Mes salles').first);
    expect(find.textContaining('Sur le plan'), findsNothing);
    expect(find.text('Mobilier disponible · 12 tables'), findsOneWidget);
    expect(find.text('72 places assises théoriques'), findsOneWidget);
    await tap(find.byTooltip('Agrandir le plan de Salle principale'));
    expect(find.text('72 places assises théoriques'), findsWidgets);
    expect(find.textContaining('les passages peuvent réduire'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.textContaining('Sur le plan'), findsNothing);
    expect(find.text('12 × Table 180'), findsWidgets);
    await tap(find.text('Fermer'));
    await tap(find.text('Créer un événement ici'));
    await tap(find.widgetWithText(RadioListTile<String>, 'Loto'));
    await finishQuestionnaire(t);
    expect(
      find.descendant(
        of: find.byType(EventSetupDialog),
        matching: find.text('Mobilier disponible · 12 tables'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Reprendre le mobilier appartenant à la salle'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Room totals combine owned models only, independently of placement',
    (t) async {
      final event = demoProject();
      rows(event, 'types').last['source'] = 'Salle';
      final option = eventRoomOption(event);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RoomPreview(option: option)),
        ),
      );
      expect(
        find.text('Mobilier disponible · 12 tables · 8 bancs'),
        findsOneWidget,
      );
      expect(find.text('96 places assises théoriques'), findsOneWidget);
      expect(find.textContaining('Table ronde'), findsNothing);
      expect(find.textContaining('Sur le plan'), findsNothing);
    },
  );
  testWidgets('Room without optional stock or plan geometry remains usable', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 330,
            child: RoomPreview(option: newProject('Test')['room']),
          ),
        ),
      ),
    );
    expect(
      find.text('Aucun mobilier enregistré pour cette salle'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
