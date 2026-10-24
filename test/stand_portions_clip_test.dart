import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/main.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/plan_export.dart';

import 'joining_test.dart' show table;

void main() {
  testWidgets(
    'Stand color cannot paint outside a small table even with an oversized saved allocation',
    (tester) async {
      final p = newProject('Fictif');
      final t = table('A', 2, 2, w: 1.2, h: .6)
        ..['usage'] = 'Stand / exposition';
      p['items'] = <Json>[t];
      p['groups'] = <Json>[
        {
          'id': 'G',
          'name': 'Exposant fictif',
          'count': 0,
          'alloc': <Json>[],
          'seats': <Json>[],
          'meal': 'Normal',
          'standAlloc': <Json>[
            {'table': 'A', 'offset': 0.0, 'length': 3.0},
          ],
        },
      ];
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..translate(20, 20);
      StandPortionsPainter(
        p,
        t,
        showNames: false,
      ).paint(canvas, const ui.Size(100, 40));
      final picture = recorder.endRecording();
      final image = (await tester.runAsync(() => picture.toImage(300, 100)))!;
      final bytes = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      expect(bytes!.getUint8((30 * 300 + 150) * 4 + 3), 0);
      expect(bytes.getUint8((30 * 300 + 50) * 4 + 3), greaterThan(0));
      expect(planSvg(p), contains('<g clip-path="url(#clip0)"><rect'));
      expect(p['groups'][0]['standAlloc'][0]['length'], 3.0);
      image.dispose();
      picture.dispose();
    },
  );
}
