import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/event_setup.dart';
import 'package:tableo/domain.dart';

import 'attributions_test.dart' show desktop;
import 'guided_helpers.dart' show input;

void main() {
  for (final kind in ['Loto', 'Repas', 'Brocante']) {
    testWidgets(
      '$kind groups short questions and retains edits across the recap',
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
        Future<void> tap(String label) async {
          final btn = find.text(label).last;
          await t.ensureVisible(btn);
          await t.pumpAndSettle();
          await t.tap(btn);
          await t.pumpAndSettle();
        }

        await tap('Créer');
        await tap(kind);
        await tap('Suivant');
        expect(find.textContaining('étape 2 sur 3'), findsOneWidget);
        if (kind != 'Repas') {
          await tap('Prévoir aussi des repas');
        } else {
          expect(find.text('Prévoir aussi des repas'), findsNothing);
        }
        if (kind == 'Brocante') await tap('Tables');
        final goal = input(
          kind == 'Brocante'
              ? 'Nombre de stands attendu (facultatif)'
              : 'Nombre de personnes attendu (facultatif)',
        );
        await t.enterText(goal, '35');
        await t.pumpAndSettle();
        await tap('Suivant');
        expect(find.textContaining('étape 3 sur 3'), findsOneWidget);
        expect(find.text('Repas prévus'), findsOneWidget);
        expect(find.textContaining('35 '), findsOneWidget);
        await tap('Modifier');
        await tap(kind);
        await tap('Suivant');
        expect(t.widget<TextField>(goal).controller!.text, '35');
        await tap('Suivant');
        await tap('Définir la salle');
        expect(result!['mealService'], 'Oui');
        expect(
          result!['preparationGoal'][kind == 'Brocante' ? 'stands' : 'people'],
          35,
        );
      },
    );
  }
}
