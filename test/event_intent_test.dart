import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_intent.dart';
import 'package:tableo/event_setup.dart';

import 'guided_helpers.dart';

void main() {
  for (final activity in ['Repas', 'Loto', 'Concert / spectacle', 'Soirée']) {
    test('$activity only needs seated reservations', () {
      final intent = EventIntent([activity]);
      expect(intent.bookingModes, [assignmentModes.first]);
      expect(intent.meals, activity == 'Repas');
      expect(intent.defaultBooking, assignmentModes.first);
    });
    testWidgets('$activity never asks about exhibitors', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Json? result;
      await tester.pumpWidget(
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
      await tester.tap(find.text('Créer'));
      await tester.pumpAndSettle();
      expect(find.text('Concert / spectacle / conférence'), findsOneWidget);
      for (final option in eventActivityChoices) {
        final tile = find.widgetWithText(
          RadioListTile<String>,
          activityLabel(option),
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.byIcon(activityIcon(option)),
          ),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(
        find.widgetWithText(RadioListTile<String>, activityLabel(activity)),
      );
      await tester.tap(
        find.widgetWithText(RadioListTile<String>, activityLabel(activity)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      expect(
        find.text('Comment sont attribuées les places assises ?'),
        findsOneWidget,
      );
      expect(find.text('Exposants / stands'), findsNothing);
      expect(find.text('Comment les exposants réservent-ils ?'), findsNothing);
      expect(
        find.text('Quel type de réservation ajouterez-vous le plus souvent ?'),
        findsNothing,
      );
      if (activity == 'Repas') {
        expect(find.text('Prévoir aussi des repas'), findsNothing);
      }
      await finishQuestionnaire(tester);
      await tester.tap(find.text('Définir la salle'));
      await tester.pumpAndSettle();
      expect(result!['name'], activityLabel(activity));
      expect(result!['activity'], activity);
      expect(result!['assignmentMode'], assignmentModes.first);
      expect(result!['mealService'], activity == 'Repas' ? 'Oui' : 'Non');
    });
  }
  test('Every combination combines needs, not labels or bookings', () {
    for (final a in eventActivityChoices.where((a) => a != 'Personnalisé')) {
      for (final b in eventActivityChoices.where((a) => a != 'Personnalisé')) {
        final combo = EventIntent([a, b]);
        expect(
          combo.stands,
          EventIntent([a]).stands || EventIntent([b]).stands,
        );
        expect(
          combo.seating,
          EventIntent([a]).seating || EventIntent([b]).seating,
        );
        expect(combo.meals, a == 'Repas' || b == 'Repas');
      }
    }
    expect(EventIntent(['Brocante', 'Repas']).seatingSides, 'Longs côtés');
  });
  test('Existing mixed bookings stay accessible after changing activities', () {
    final p = newProject('Repas')..['activities'] = ['Repas'];
    expect(eventBookingModes(p), [assignmentModes.first]);
    p['groups'] = [
      <String, dynamic>{'bookingKind': assignmentModes[1]},
    ];
    expect(eventBookingModes(p), assignmentModes);
    expect(EventIntent(['Personnalisé']).bookingModes, assignmentModes);
  });
}
