import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_setup.dart';
import 'package:tableo/furniture_preparation.dart';
import 'package:tableo/main.dart';

import 'ui_test.dart' show MemoryStore, immediateArrangement;
import 'attributions_test.dart' show desktop;
import 'guided_helpers.dart';

Json stockProject() => newProject('Essai')
  ..['activities'] = ['Repas']
  ..['planningNeeds'] = ['tables']
  ..['attendanceTarget'] = 13
  ..['types'] = [
    {...rows(demoProject(), 'types').first, 'quantity': 3, 'limit': 2},
  ];

void main() {
  testWidgets('Switch stock mixes without modifying the project', (t) async {
    desktop(t);
    final p = stockProject()..['attendanceTarget'] = 12;
    final model = rows(p, 'types').first;
    p['types'] = [
      model,
      {
        ...model,
        'id': 'four',
        'name': 'Petite',
        'capacity': 4,
        'w': 1.2,
        'quantity': 4,
        'limit': 3,
      },
    ];
    final before = clone(p);
    await t.pumpWidget(
      Tableo(store: MemoryStore([p]), arrangementRunner: immediateArrangement),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Aménager la salle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Atteindre un objectif'));
    await waitForText(t, 'Proposition 2');
    await t.tap(find.text('Proposition 2'));
    await t.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(t.widget<TextField>(fields.first).controller!.text, '0');
    expect(t.widget<TextField>(fields.last).controller!.text, '3');
    await t.tap(find.text('Calculer la proposition'));
    await waitForText(t, 'Vérifier la proposition');
    await t.tap(find.text('Annuler').last);
    await t.pumpAndSettle();
    expect(p, before);
  });
  test('Two exact mixes for 200 with physical and authorized limits', () {
    final model = rows(demoProject(), 'types').first;
    final p = stockProject()
      ..['attendanceTarget'] = 200
      ..['types'] = <Json>[
        {...model, 'id': 'six', 'capacity': 6, 'quantity': 50, 'limit': 30},
        {
          ...model,
          'id': 'four',
          'capacity': 4,
          'w': 1.2,
          'quantity': 20,
          'limit': 40,
        },
      ];
    final before = clone(p);
    final result = proposeFurniture(p);
    expect(result.quantities, {'six': 30, 'four': 5});
    expect(result.alternative, {'six': 20, 'four': 20});
    expect(p, before);
    p['attendanceTarget'] = 300;
    final short = proposeFurniture(p);
    expect(short.remaining['people'], 40);
    expect(short.alternative, isNull);
  });
  test('Mixed seated uses have separate goals without duplicating people', () {
    final project = stockProject()
      ..['planningNeeds'] = ['tables', 'audience']
      ..['attendanceTarget'] = null
      ..['preparationGoal'] = {'people': 6, 'audience': 4};
    final stock = rows(project, 'types');
    project['types'] = [
      stock.first,
      {
        ...stock.first,
        'shape': 'chaise',
        'id': 'chair',
        'name': 'Chaise',
        'quantity': 10,
        'limit': 10,
        'capacity': 1,
        'w': .5,
        'h': .5,
      },
    ];
    final proposal = proposeFurniture(project);
    expect(proposal.quantities['chair'], 4);
    expect(proposal.quantities[stock.first['id']], 1);
    expect(proposal.remaining['people'], 0);
    expect(proposal.remaining['audience'], 0);
    expect(project['attendanceTarget'], isNull);
  });

  test('Preparation respects authorized stock and does not mutate data', () {
    final p = stockProject(), before = clone(stockProject());
    final snapshot = clone(p);
    final proposal = proposeFurniture(p);
    expect(proposal.quantities.values.single, 2);
    expect(proposal.remaining['people'], 1);
    expect(p, snapshot);
    addFurniture(p, rows(p, 'types'));
    final second = proposeFurniture(p);
    expect(second.available.values.single, 1);
    expect(second.quantities.values.single, 1);
    expect(second.remaining['people'], 1);
    expect(rows(before, 'items'), isEmpty);
  });
  test('Historical mixed activities are custom without data conversion', () {
    final p = stockProject()..['activities'] = ['Repas', 'Brocante'];
    final before = clone(p);
    expect(selectedEventType(p), 'Personnalisé');
    expect(p, before);
    p['preparationGoal'] = {'people': -1};
    expect(() => validateProject(p), throwsFormatException);
  });
  test(
    'Prepared zones stay untouched and additions use the remaining room',
    () {
      final p = stockProject();
      addFurniture(p, rows(p, 'types'));
      final inside = tables(p).single
        ..['x'] = 1.0
        ..['y'] = 1.0;
      final zone = <String, dynamic>{
        'id': 'meal-zone',
        'kind': 'zone',
        'label': 'Repas',
        'shape': 'rectangle',
        'x': 0.0,
        'y': 0.0,
        'w': 4.0,
        'h': 4.0,
        'fixed': false,
        'zoneExclusion': 'Non',
      };
      rows(p, 'items').add(zone);
      final before = clone(p), saved = clone(inside);
      final draft = buildFurnitureDraft(p, {
        rows(p, 'types').first['id'] as String: 1,
      });
      expect(draft['layoutSelection']['area'], layoutOutside);
      arrangeSelection(draft);
      expect(tables(draft).firstWhere((i) => i['id'] == inside['id']), saved);
      expect(
        tables(draft)
            .where((i) => i['id'] != inside['id'])
            .every((i) => !layoutContains(zone, i)),
        isTrue,
      );
      expect(p, before);
    },
  );

  testWidgets(
    'Objective is editable from the proposal without adding furniture',
    (t) async {
      desktop(t);
      final p = stockProject(), store = MemoryStore([p]);
      await t.pumpWidget(
        Tableo(store: store, arrangementRunner: immediateArrangement),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Atteindre un objectif'));
      await waitForText(t, 'Proposition de mobilier');
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Modifier l’objectif'),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        input('Personnes à accueillir (0 : aucune place supplémentaire)'),
        '18',
      );
      await t.tap(find.text('Enregistrer'));
      await t.pumpAndSettle();
      await waitForText(t, 'Proposition de mobilier');
      expect(p['attendanceTarget'], 18);
      expect(rows(p, 'items'), isEmpty);
      await t.tap(find.text('Revoir le stock'));
      await t.pumpAndSettle();
      expect(find.text('Ajouter tout le mobilier sélectionné'), findsOneWidget);
      expect(rows(p, 'items'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  test('Proposals keep fixed furniture', () {
    final p = stockProject();
    addFurniture(p, rows(p, 'types'));
    final item = tables(p).single..['fixed'] = true;
    final before = clone(p);
    final draft = buildFurnitureDraft(p, {
      rows(p, 'types').first['id'] as String: 1,
    });
    expect(tables(draft).firstWhere((t) => t['id'] == item['id']), item);
    expect(p, before);
  });

  testWidgets(
    'Single type, automatic names and custom needs preserve all usages',
    (t) async {
      desktop(t);
      Json? result;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<Json>(
                    context: c,
                    builder: (_) => const EventSetupDialog(),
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
      await t.tap(find.text('Suivant'));
      await t.pumpAndSettle();
      expect(
        find.text('Choisissez un type d’événement pour continuer.'),
        findsOneWidget,
      );
      Future<void> choose(String label) async {
        final f = find.widgetWithText(RadioListTile<String>, label);
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await choose('Repas');
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Repas',
      );
      await choose('Loto');
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Loto',
      );
      await t.enterText(find.byType(TextField), 'Fête des voisins');
      await choose('Personnalisé');
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Fête des voisins',
      );
      await t.tap(find.text('Suivant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Stands pour exposants'));
      await t.pumpAndSettle();
      await t.tap(find.text('Suivant'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mètres linéaires'));
      await t.pumpAndSettle();
      await t.tap(find.text('Suivant'));
      await t.pumpAndSettle();
      await t.enterText(
        input('Nombre de personnes attendu (facultatif)'),
        '20',
      );
      await t.enterText(
        input('Mètres linéaires à préparer (facultatif)'),
        '6,5',
      );
      await finishQuestionnaire(t);
      await t.tap(find.text('Définir la salle'));
      await t.pumpAndSettle();
      expect(result!['name'], 'Fête des voisins');
      expect(result!['joining'], 'Petits côtés');
      expect(result!['activities'], ['Personnalisé']);
      expect(result!['planningNeeds'], containsAll(['tables', 'stands']));
      expect(result!['preparationGoal'], {'people': 20, 'metres': 6.5});
      final candidate = newProject('Valider')..addAll(result!);
      validateProject(candidate);
    },
  );
  testWidgets(
    'Suggestion hides and restores; a proposal is previewed before application and can be undone',
    (t) async {
      desktop(t);
      final p = stockProject(), store = MemoryStore([p]);
      final before = clone(p);
      await t.pumpWidget(
        Tableo(store: store, arrangementRunner: immediateArrangement),
      );
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('preparation-suggestion')),
        findsOneWidget,
      );
      await t.tap(find.byTooltip('Masquer les suggestions'));
      await t.pumpAndSettle();
      expect(store.guidanceEnabled, isFalse);
      expect(p, before);
      await t.tap(find.byKey(const ValueKey('beginner-guide')));
      await t.pumpAndSettle();
      await t.tap(find.text('Afficher les suggestions'));
      await t.pumpAndSettle();
      expect(store.guidanceEnabled, isTrue);
      expect(find.text('Afficher les suggestions'), findsNothing);
      await t.tap(find.text('Masquer les suggestions'));
      await t.pumpAndSettle();
      expect(store.guidanceEnabled, isFalse);
      expect(
        find.byKey(const ValueKey('preparation-suggestion')),
        findsNothing,
      );
      await t.tap(find.text('Afficher les suggestions'));
      await t.pumpAndSettle();
      expect(find.text('Masquer les suggestions'), findsOneWidget);
      await t.tap(find.text('Fermer'));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('preparation-suggestion')),
        findsOneWidget,
      );
      expect(p, before);
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Atteindre un objectif'));
      await waitForText(t, 'Proposition de mobilier');
      await t.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        '3',
      );
      await t.tap(find.text('Calculer la proposition'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Quantité attendue entre 0 et 2'),
        findsOneWidget,
      );
      expect(p, before);
      await t.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        '2',
      );
      await t.tap(find.text('Calculer la proposition'));
      await waitForText(t, 'Vérifier la proposition');
      expect(find.text('Vérifier la proposition'), findsOneWidget);
      expect(p, before);
      await t.tap(find.text('Annuler').last);
      await t.pumpAndSettle();
      expect(p, before);
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Atteindre un objectif'));
      await waitForText(t, 'Proposition de mobilier');
      await t.tap(find.text('Calculer la proposition'));
      await waitForText(t, 'Vérifier la proposition');
      await t.tap(find.text('Appliquer'));
      await t.pumpAndSettle();
      expect(tables(p).length, 2);
      expect(rows(p, 'groups'), isEmpty);
      await t.tap(find.byTooltip('Annuler').first);
      await t.pumpAndSettle();
      expect(tables(store.projects.single), isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Advanced tools remain accessible in their menu', (t) async {
    desktop(t);
    await t.pumpWidget(Tableo(store: MemoryStore([demoProject()])));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('plan-tool-measure')), findsNothing);
    await openPlanTool(t, 'measure');
    await t.tap(find.byKey(const ValueKey('plan-more-tools')));
    await t.pumpAndSettle();
    expect(find.byTooltip('Terminer la mesure'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
