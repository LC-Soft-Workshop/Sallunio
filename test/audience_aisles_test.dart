import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/import_jobs.dart';

import 'mixed_furniture_test.dart' show audiencePlan;

void main() {
  for (final layout in audienceLayouts) {
    test(
      '$layout preserves zero aisles inside a zone without moving outside furniture',
      () {
        final p = audiencePlan(count: 24);
        for (final seat in tables(p)) {
          seat['x'] = 3.0;
          seat['y'] = 3.0;
        }
        final outside = {
          ...clone(tables(p).first),
          'id': 'outside-chair',
          'label': 'C99',
          'x': 14.0,
          'y': 12.0,
        };
        final area = <String, dynamic>{
          'id': 'audience-area',
          'kind': 'zone',
          'shape': 'rectangle',
          'label': 'Spectacle',
          'x': 2.0,
          'y': 2.0,
          'w': 12.0,
          'h': 10.0,
          'fixed': false,
          'zoneExclusion': 'Non',
        };
        rows(p, 'items').addAll([outside, area]);
        final original = clone(outside);
        p['arrangementMode'] = 'Scène';
        p['audienceSettings'] = {
          'scene': 'scene',
          'side': 'Bas',
          'layout': layout,
          'aisles': 0,
          'opening': 90.0,
          'leftAngle': 45.0,
          'rightAngle': 45.0,
        };
        p['layoutSelection'] = {
          'area': 'audience-area',
          'models': tables(p).map(layoutModelKey).toSet().toList(),
        };
        arrangeSelection(p);
        expect(outside, original);
        expect(area['layoutSettings']['audienceSettings']['aisles'], 0);
        final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
        expect(
          rows(restored, 'items').firstWhere(
            (i) => i['id'] == 'audience-area',
          )['layoutSettings']['audienceSettings']['aisles'],
          0,
        );
      },
    );
    for (final count in [0, 1, 2, 3]) {
      test(
        '$layout supports $count interior aisles without overlapping seats',
        () {
          final p = audiencePlan(count: 100);
          arrangeAudience(p, {
            'scene': 'scene',
            'side': 'Bas',
            'layout': layout,
            'aisles': count,
            'opening': 90.0,
            'leftAngle': 45.0,
            'rightAngle': 45.0,
          });
          validateProject(p);
          final seats = tables(p).where((t) => !unplacedTable(p, t)).toList();
          expect(seats, isNotEmpty);
          for (var i = 0; i < seats.length; i++) {
            for (var j = i + 1; j < seats.length; j++) {
              expect(
                rotatedOverlap(seats[i], seats[j]),
                false,
                reason: '${seats[i]['id']} / ${seats[j]['id']}',
              );
            }
          }
          final restored = readEventBackup(jsonEncode(eventBackup([p]))).single;
          expect(restored['audienceSettings']['aisles'], count);
        },
      );
    }
  }
  test(
    'Zero aisles allows the middle seats while preserving row clearances',
    () {
      final zero = audiencePlan(count: 200), one = clone(zero);
      final settings = {
        'scene': 'scene',
        'side': 'Bas',
        'layout': audienceLayouts.first,
      };
      arrangeAudience(zero, {...settings, 'aisles': 0});
      arrangeAudience(one, {...settings, 'aisles': 1});
      final seats = tables(zero).where((t) => !unplacedTable(zero, t)).toList();
      expect(
        seats.any((t) => (number(t['x']) + number(t['w']) / 2 - 8).abs() < .5),
        true,
      );
      expect(
        seats.length,
        greaterThan(tables(one).where((t) => !unplacedTable(one, t)).length),
      );
    },
  );
  test('Invalid aisle count is rejected without modifying seats', () {
    final p = audiencePlan(), original = clone(p);
    expect(
      () => arrangeAudience(p, {
        'scene': 'scene',
        'layout': audienceLayouts.first,
        'aisles': -1,
      }),
      throwsFormatException,
    );
    expect(p, original);
    rows(p, 'items').add({
      'id': 'audience-area',
      'kind': 'zone',
      'shape': 'rectangle',
      'label': 'Spectacle',
      'x': 1.0,
      'y': 2.0,
      'w': 4.0,
      'h': 4.0,
      'fixed': false,
      'layoutSettings': {
        'mode': 'Scène',
        'models': <String>[],
        'audienceSettings': {'aisles': 11},
      },
    });
    expect(
      () => readEventBackup(jsonEncode(eventBackup([p]))),
      throwsFormatException,
    );
  });
  test('Import worker parses a backup and cancellation stops an active read', () async {
    final dir = await Directory('tmp/import-cancel-${uid()}')
        .create(recursive: true);
    final file = File('${dir.path}/backup.json');
    await file.writeAsString(jsonEncode(eventBackup([audiencePlan()])));
    final job = ImportJob(file.path);
    expect((await job.result)!.single['name'], audiencePlan()['name']);
    await file.writeAsString(
      '${' ' * (16 * 1024 * 1024)}${jsonEncode(eventBackup([audiencePlan()]))}',
    );
    final cancel = ImportJob(file.path);
    await cancel.started;
    cancel.cancel();
    expect(await cancel.result, isNull);
  });
}
