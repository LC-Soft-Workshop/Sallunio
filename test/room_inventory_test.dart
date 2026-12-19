import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/room_library.dart';
import 'package:tableo/event_setup.dart';

import 'attributions_test.dart' show desktop;
import 'guided_helpers.dart' show finishQuestionnaire, input;
import 'ui_test.dart' show MemoryStore;

Json hall() => roomTemplate(demoProject());
Json linkedEvent(Json room, {int? cap}) {
  final event = newProject('Fictif');
  event['roomLibraryId'] = room['id'];
  rows(
    event,
    'types',
  ).add(eventRoomModel(rows(room, 'types').first, room['id'], allowed: cap));
  return event;
}

void main() {
  test('Limits, IDs and private stock survive a manual refresh and a renamed model', () {
    final room = hall();
    final event = linkedEvent(room, cap: 7);
    final private = clone(rows(room, 'types').first)
      ..['source'] = 'Loué'
      ..['id'] = 'rental';
    rows(event, 'types').add(private);
    final before = clone(event);
    final model = rows(room, 'types').first
      ..['name'] = 'Grands plateaux'
      ..['quantity'] = 24
      ..['limit'] = 24;
    final next = RoomInventoryUpdate(event, room);
    expect(event, before);
    final types = rows(next.draft, 'types');
    expect(types, hasLength(2));
    expect(types.last, private);
    expect(types.first['name'], model['name']);
    expect(types.first['quantity'], 24);
    expect(types.first['limit'], 7);
    expect(types.first['id'], rows(before, 'types').first['id']);
    expect(RoomInventoryUpdate(next.draft, room).changes, isEmpty);
  });
  test(
    'Stock shortage and deleted occupied models never change assignments',
    () {
      final room = hall(), event = linkedEvent(room);
      final model = rows(event, 'types').first;
      addFurniture(event, [model], requestedCount: 3);
      expect(tables(event), hasLength(3));
      event['groups'] = [clone(rows(demoProject(), 'groups').last)];
      allocate(event);
      final original = clone(event);
      rows(room, 'types').first
        ..['quantity'] = 1
        ..['limit'] = 1;
      for (final deleted in [false, true]) {
        if (deleted) rows(room, 'types').clear();
        final result = RoomInventoryUpdate(event, room);
        expect(result.warnings, isNotEmpty);
        expect(result.draft, original);
      }
    },
  );
  test('Only selected parts are updated and an event cap never replaces physical stock', () {
    final room = hall(), event = linkedEvent(room, cap: 2);
    final m = rows(event, 'types').first;
    m['quantity'] = 30;
    event['room']['width'] = 24.0;
    final next = roomFromEvent(
      event,
      previous: room,
      dimensions: false,
      features: false,
      stock: true,
      included: {},
    );
    expect(next['room'], room['room']);
    expect(next['items'], room['items']);
    expect(rows(next, 'types').first['id'], rows(room, 'types').first['id']);
    expect(rows(next, 'types').first['limit'], 30);
    expect(m['limit'], 2);
    expect(rows(room, 'types').first['quantity'], 12);
  });
  test('Disabled, added and removed models are handled individually', () {
    final room = hall(), event = linkedEvent(room, cap: 0);
    final extra = clone(rows(room, 'types').first)
      ..['id'] = 'new'
      ..['name'] = 'Autre table';
    rows(room, 'types').add(extra);
    final updated = RoomInventoryUpdate(event, room).draft;
    expect(rows(updated, 'types'), hasLength(2));
    expect(rows(updated, 'types').first['enabled'], false);
    rows(room, 'types').removeLast();
    expect(
      rows(RoomInventoryUpdate(updated, room).draft, 'types'),
      hasLength(1),
    );
    expect(
      () => RoomInventoryUpdate(event..['planLocked'] = true, room),
      throwsFormatException,
    );
  });
  testWidgets('Manage a saved room without editing the open event', (t) async {
    desktop(t);
    final p = demoProject(),
        original = clone(p),
        store = MemoryStore([p])..roomLibrary = [hall()];
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Mes salles').first);
    await tap(find.text('Gérer le mobilier'));
    await tap(find.byTooltip('Modifier le modèle'));
    await t.enterText(input('Quantité disponible'), '21');
    await tap(find.text('Enregistrer').last);
    await tap(find.text('Enregistrer le stock'));
    expect(rows(store.roomLibrary.single, 'types').first['quantity'], 21);
    expect(p, original);
    await tap(find.text('Mobilier').first);
    await tap(find.text('Actualiser depuis la salle'));
    await tap(find.text('Salle principale').last);
    expect(find.textContaining('12 → 21'), findsWidgets);
    await tap(find.text('Annuler').last);
    expect(p, original);
    await tap(find.text('Actualiser depuis la salle'));
    await tap(find.text('Salle principale').last);
    await tap(find.text('Appliquer'));
    expect(rows(p, 'types').first['quantity'], 21);
    expect(p['items'], original['items']);
    expect(p['groups'], original['groups']);
    await tap(find.byTooltip('Annuler').first);
    expect(p, original);
    expect(t.takeException(), isNull);
  });
  testWidgets('Update only the library stock, then add and remove a model', (
    t,
  ) async {
    desktop(t);
    final p = demoProject(), room = hall();
    rows(p, 'types').first['quantity'] = 25;
    p['room']['width'] = 17.0;
    final original = clone(p), store = MemoryStore([p])..roomLibrary = [room];
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Mes salles').first);
    await tap(find.text('Enregistrer la salle actuelle'));
    await tap(find.byType(DropdownButtonFormField<Json>));
    await tap(find.textContaining('Mettre à jour ·').last);
    await tap(find.text('Inclure le mobilier de la salle'));
    await tap(find.text('Enregistrer').last);
    expect(find.textContaining('12 → 25'), findsOneWidget);
    await tap(find.text('Confirmer'));
    expect(store.roomLibrary.single['room'], room['room']);
    expect(store.roomLibrary.single['items'], room['items']);
    expect(rows(store.roomLibrary.single, 'types').first['quantity'], 25);
    await tap(find.text('Gérer le mobilier'));
    await tap(find.text('Ajouter du mobilier'));
    await t.enterText(input('Nom du type'), 'Test table');
    await tap(find.text('Enregistrer').last);
    await tap(find.text('Enregistrer le stock'));
    expect(rows(store.roomLibrary.single, 'types'), hasLength(2));
    await tap(find.text('Gérer le mobilier'));
    await tap(find.byTooltip('Retirer du stock de la salle').last);
    await tap(find.text('Confirmer'));
    await tap(find.text('Enregistrer le stock'));
    expect(rows(store.roomLibrary.single, 'types'), hasLength(1));
    expect(p, original);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Creation defaults to room stock and validates the event ceiling',
    (t) async {
      desktop(t);
      final room = hall(), option = roomOption(room, 'Mes salles');
      Json? output;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  output = await showDialog<Json>(
                    context: c,
                    builder: (_) => EventSetupDialog(
                      rooms: [option],
                      initialRoom: option,
                      defineRoom: (_) async => clone(room['room']),
                    ),
                  );
                },
                child: const Text('Créer'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Créer'));
      await t.pumpAndSettle();
      final meal = find.widgetWithText(RadioListTile<String>, 'Repas');
      await t.ensureVisible(meal);
      await t.pumpAndSettle();
      await t.tap(meal);
      await t.pumpAndSettle();
      await finishQuestionnaire(t);
      final f = find.byType(TextFormField);
      await t.ensureVisible(f);
      await t.enterText(f, '13');
      await t.tap(find.text('Définir la salle'));
      await t.pumpAndSettle();
      expect(output, isNull);
      expect(find.text('De 0 à 12'), findsOneWidget);
      await t.enterText(f, '5');
      await t.tap(find.text('Définir la salle'));
      await t.pumpAndSettle();
      expect(output!['roomLibraryId'], room['id']);
      expect(rows(output!, 'types').single['limit'], 5);
      expect(rows(room, 'types').single['limit'], 12);
      expect(
        rows(output!, 'types').single['roomModelId'],
        rows(room, 'types').single['id'],
      );
    },
  );
}
