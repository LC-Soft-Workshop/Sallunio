import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'parcours_ui_test.dart' show desktop;
import 'ui_test.dart' show MemoryStore;

void main() {
  testWidgets(
    'Arrangement result can be closed and expires with Details intact',
    (tester) async {
      desktop(tester);
      await tester.pumpWidget(
        Tableo(
          store: MemoryStore([demoProject()]),
          arrangementRunner: (draft) async => arrangeProject(draft),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> arrange() async {
        await tester.tap(find.text('Aménager la salle'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Réorganiser le mobilier existant'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Disposer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Appliquer'));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsOneWidget);
      }

      await arrange();
      await tester.tap(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(IconButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      await arrange();
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      await arrange();
      await tester.tap(find.widgetWithText(SnackBarAction, 'Détails'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
