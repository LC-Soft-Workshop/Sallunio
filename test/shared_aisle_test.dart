import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:tableo/domain.dart';
import 'package:tableo/main.dart';

import 'attributions_test.dart' show desktop, SnapshotStore;
import 'joining_test.dart' show table;
import 'pmr_group_cohesion_test.dart' show group;

void main() {
  testWidgets(
    'Existing Loto aisle: the preview and the actual PMR column gap agree',
    (t) async {
      desktop(t);
      final p = newProject('Essai');
      p['room'] = {'name': 'Salle printemps', 'width': 16.0, 'height': 9.0};
      p['joining'] = 'Petits côtés';
      p['wallSupport'] = 'Haut + bas';
      p['arrangementAisle'] = 'centre';
      p['arrangementCorner'] = 'Haut gauche';
      p['arrangementMode'] = 'Standard';
      final g = group('G', 12, pmr: true);
      g['seats'][1]['need'] = 'Fauteuil';
      g['alloc'] = [
        {'table': 'T2', 'count': 6},
        {'table': 'T3', 'count': 6},
      ];
      p['groups'] = [g];
      for (final s in g['seats']) {
        s['meal'] = 'Normal';
        s['allergy'] = '';
        s['companion'] = '';
      }
      Json block(
        String id,
        String kind,
        double x,
        double y,
        double w,
        double h,
      ) => {
        'id': id,
        'kind': kind,
        'label': id,
        'shape': 'rectangle',
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'fixed': true,
      };
      p['items'] = [
        block('centre', 'zone', 2.5, 4, 12.5, 1.2),
        block('piste', 'zone', 0, 0, 2.5, 9),
        block('bar', 'zone', 9.5, 0, 6.5, 1.25),
        block('entrée', 'entry', 15, 4, 1, 1.2),
        block('porte', 'door', 6, 0, 1, 1),
        block('sapin', 'obstacle', 15, 8, 1, 1)..['shape'] = 'cercle',
        for (var i = 1; i <= 18; i++)
          table('T$i', 0, 0, w: .8, h: 1.8)..['rotation'] = 90,
      ];
      final store = SnapshotStore()..saved = p;
      Json? computed;
      await t.pumpWidget(
        Tableo(
          store: store,
          arrangementRunner: (draft) async {
            final result = arrangeProject(draft);
            computed = result;
            return result;
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Aménager la salle'));
      await t.pumpAndSettle();
      await t.tap(find.text('Réorganiser le mobilier existant'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Réglages avancés'));
      await t.tap(find.text('Réglages avancés'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Fauteuil face à une chaise · 2,35 m'),
        findsOneWidget,
      );
      final reduce = find.byTooltip('Réduire de 5 cm');
      await t.ensureVisible(reduce);
      await t.pumpAndSettle();
      await t.tap(reduce);
      await t.pumpAndSettle();
      expect(
        find.textContaining('Fauteuil face à une chaise · 2,30 m'),
        findsOneWidget,
      );
      await t.tap(find.text('Disposer').last);
      await t.pumpAndSettle();
      final result = computed!;
      expect(result['comfort']['sharedClearance'], true);
      final ts = tables(result);
      final t2 = ts.firstWhere((v) => v['id'] == 'T2');
      final next =
          ts
              .where(
                (v) =>
                    number(v['x']) > number(t2['x']) &&
                    (number(v['y']) - number(t2['y'])).abs() < .0001,
              )
              .toList()
            ..sort((a, b) => number(a['x']).compareTo(number(b['x'])));
      expect(
        number(next.first['x']) - number(t2['x']) - number(t2['w']),
        closeTo(2.30, .0001),
      );
      expect(t.takeException(), isNull);
    },
  );
}
