import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';
import 'package:tableo/event_setup.dart';
import 'package:tableo/room_3d.dart';

import 'event_setup_test.dart' show stockProject;
import 'ui_test.dart' show MemoryStore, immediateArrangement;
import 'attributions_test.dart' show desktop;
import 'guided_helpers.dart' show waitForText;

Future<void> openHub(WidgetTester t, Json p) async {
  desktop(t);
  await t.pumpWidget(
    Tableo(store: MemoryStore([p]), arrangementRunner: immediateArrangement),
  );
  await t.pumpAndSettle();
  expect(find.text('Aménager la salle'), findsOneWidget);
  await t.tap(find.text('Aménager la salle'));
  await t.pumpAndSettle();
  expect(find.text('Réorganiser le mobilier existant'), findsOneWidget);
  expect(find.text('Atteindre un objectif'), findsOneWidget);
  expect(find.text('Rechercher la capacité maximale'), findsOneWidget);
}

void main() {
  testWidgets(
    'Without a target, ask before calculating instead of filling the room',
    (t) async {
      final p = stockProject()
        ..remove('attendanceTarget')
        ..remove('preparationGoal');
      final before = clone(p);
      await openHub(t, p);
      await t.tap(find.text('Atteindre un objectif'));
      await t.pumpAndSettle();
      expect(find.text('Objectif de préparation'), findsOneWidget);
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      expect(p, before);
      expect(find.text('Proposition de mobilier'), findsNothing);
    },
  );
  test(
    'Contextual settings distinguish table seating, stands and audience',
    () {
      final p = stockProject();
      expect(usesSeatedTables(p), isTrue);
      for (final type in ['Concert / spectacle', 'Brocante']) {
        final q = newProject('Contexte')
          ..['activities'] = [type]
          ..['types'] = <Json>[];
        expect(usesSeatedTables(q), isFalse);
        expect(relevantComfortField(q, 'sharedGap'), isFalse);
        expect(relevantComfortField(q, 'exhibitorGap'), type == 'Brocante');
      }
    },
  );
  testWidgets('Maximum uses permitted stock even with a smaller objective', (
    t,
  ) async {
    final p = stockProject()..['attendanceTarget'] = 4;
    final old = clone(p);
    await openHub(t, p);
    await t.tap(find.text('Rechercher la capacité maximale'));
    await waitForText(t, 'Proposition de mobilier');
    expect(
      t.widget<TextField>(find.byType(TextField).first).controller!.text,
      '2',
    );
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    expect(p, old);
  });
  testWidgets(
    'Compare actual drafts in 2D and 3D without applying until approved',
    (t) async {
      final p = stockProject()..['attendanceTarget'] = 4;
      final old = clone(p);
      await openHub(t, p);
      await t.tap(find.text('Atteindre un objectif'));
      await waitForText(t, 'Proposition de mobilier');
      await t.tap(find.text('Calculer la proposition'));
      await waitForText(t, 'Vérifier la proposition');
      final compare = find.text('Comparer les dispositions');
      await t.ensureVisible(compare);
      await t.tap(compare);
      await waitForText(t, 'Choisir cet essai');
      expect(find.text('Stock autorisé'), findsOneWidget);
      expect(
        find.text('Choisir cet essai').evaluate().length,
        inInclusiveRange(2, 3),
      );
      await t.tap(find.text('Vue 2D').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Fermer').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Vue 3D').last);
      await t.pumpAndSettle();
      expect(find.byType(RoomViewer), findsOneWidget);
      Navigator.pop(t.element(find.byType(RoomViewer)));
      await t.pumpAndSettle();
      await t.tap(find.text('Choisir cet essai').at(1));
      await t.pumpAndSettle();
      expect(p, old);
      await t.tap(find.text('Appliquer'));
      await t.pumpAndSettle();
      expect(tables(p).length, 2);
      expect(p['attendanceTarget'], 4);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Guide exposes documents and progress from the plan', (t) async {
    final p = stockProject();
    await openHub(t, p);
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('guide-progress')));
    await t.pumpAndSettle();
    expect(find.text('Événement créé'), findsOneWidget);
    expect(find.text('Préparer les documents PDF'), findsOneWidget);
    expect(find.text('Attribuer les places'), findsOneWidget);
  });
}
