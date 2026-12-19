import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/main.dart';
import 'package:tableo/domain.dart';

import 'ui_test.dart' show MemoryStore;

void main() {
  for (final size in [const Size(1024, 650), const Size(1440, 1000)]) {
    testWidgets('Event and room actions remain under the cursor at $size', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(Tableo(store: MemoryStore([demoProject()])));
      await t.pumpAndSettle();
      await t.tap(find.text('Événement'));
      await t.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Suivant');
      final anchor = t.getRect(button);
      final dialog = find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.type == MaterialType.card,
            ),
          )
          .first;
      final bounds = t.getRect(dialog);
      await t.ensureVisible(find.text('Loto').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Loto').last);
      await t.pumpAndSettle();
      for (var step = 0; step < 9; step++) {
        final save = find.widgetWithText(FilledButton, 'Enregistrer');
        final next = button.evaluate().isNotEmpty
            ? button
            : find.widgetWithText(FilledButton, 'Définir la salle');
        expect(t.getRect(dialog), bounds);
        if (save.evaluate().isNotEmpty) {
          expect(t.getRect(save.last), anchor);
          break;
        }
        expect(t.getRect(next), anchor);
        await t.tapAt(anchor.center);
        await t.pumpAndSettle();
      }
      expect(find.text('Créer la salle'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
