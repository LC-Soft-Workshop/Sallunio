import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tableo/atomic_file.dart';
import 'package:tableo/backup_merge.dart';
import 'package:tableo/domain.dart';
import 'package:tableo/event_backup.dart';
import 'package:tableo/main.dart';
import 'package:tableo/external_links.dart';
import 'package:tableo/storage.dart';

import 'attributions_test.dart' show SnapshotStore, desktop;
import 'plan_toolbar_test.dart' show clickTool;

class AuditLinks implements LinkOpener {
  Uri? opened;
  @override
  Future<void> open(Uri uri) async {
    validateExternalLink(uri);
    opened = uri;
  }
}

class FailingStore extends SnapshotStore {
  bool fail = true;
  @override
  Future<void> save(Json p) async {
    if (fail) throw const FileSystemException('Simulated full disk');
    await super.save(p);
  }
}

class DelayedStore extends SnapshotStore {
  final write = Completer<void>();
  @override
  Future<void> save(Json p) async {
    await write.future;
    await super.save(p);
  }
}

class BrokenBytes extends ListBase<int> {
  @override
  int get length => 1;
  @override
  set length(int value) => throw StateError('Write fault');
  @override
  int operator [](int index) => throw StateError('Write fault');
  @override
  void operator []=(int index, int value) => throw StateError('Write fault');
}

void main() {
  for (final factor in [1.25, 1.5]) {
    testWidgets(
      'Small-screen navigation remains usable with text scale $factor',
      (t) async {
        t.view.physicalSize = const Size(1024, 768);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = factor;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpWidget(Tableo(store: SnapshotStore()));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('plan-focus')));
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-arrange-button')),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
  test('History copies isolate mutable data and share immutable embedded image text', () {
    final bytes = base64Encode(List.filled(1024 * 1024, 42));
    final source = <String, dynamic>{
      'items': [
        {
          'imageData': bytes,
          'position': [1, 2],
        },
      ],
    };
    final snapshot = clone(source);
    expect(identical(snapshot['items'][0]['imageData'], bytes), true);
    snapshot['items'][0]['position'][0] = 99;
    expect(source['items'][0]['position'][0], 1);
    expect(
      () => clone({'bad': double.nan}),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );
    final cycle = <String, dynamic>{};
    cycle['cycle'] = cycle;
    expect(() => clone(cycle), throwsA(isA<JsonCyclicError>()));
  });
  test(
    'Partial import includes every furniture kind and respects a locked plan',
    () {
      final source = demoProject();
      source['groups'] = <Json>[];
      source['items'] = [
        for (final (n, kind) in furnitureKinds.indexed)
          {
            ...clone(tables(source).first),
            'id': 'piece-$n',
            'label': 'Pièce $n',
            'kind': kind,
            if (kind == 'other') 'capacity': 0,
            if (kind == 'other') 'usage': 'Service',
          },
      ];
      final target = demoProject()
        ..['items'] = <Json>[]
        ..['types'] = <Json>[]
        ..['groups'] = <Json>[];
      Json merge({bool furniture = true}) => BackupMergePlan(
        target,
        [source],
        rooms: false,
        furniture: furniture,
        reservations: !furniture,
      ).apply({});
      final merged = merge();
      expect(rows(merged, 'items').map((i) => i['kind']), furnitureKinds);
      target['planLocked'] = true;
      expect(merge, throwsFormatException);
      expect(() => merge(furniture: false), returnsNormally);
      target['eventLocked'] = true;
      expect(() => merge(furniture: false), throwsFormatException);
    },
  );

  test('Backups reject non-finite and excessive geometry before importing', () {
    for (final invalid in ['NaN', 'Infinity', '-Infinity', 201, 0]) {
      final p = demoProject();
      rows(p, 'types').first['w'] = invalid;
      expect(
        () => readEventBackup(jsonEncode(eventBackup([p]))),
        throwsFormatException,
        reason: 'model $invalid',
      );
      final room = demoProject();
      room['rooms'] = [
        {'name': 'Invalid', 'width': invalid, 'height': 10.0},
      ];
      expect(
        () => readEventBackup(jsonEncode(eventBackup([room]))),
        throwsFormatException,
        reason: 'room $invalid',
      );
    }
  });

  test('Backups reject truncated images and oversized image headers', () {
    final valid = File('test/fixtures/logo-fiches.png').readAsBytesSync();
    final huge = Uint8List.fromList(valid);
    ByteData.sublistView(huge).setUint32(16, 100000);
    for (final bytes in [
      Uint8List.fromList([137, 80, 78, 71, 0, 0, 0, 0]),
      valid.sublist(0, 33),
      huge,
    ]) {
      final p = demoProject();
      rows(p, 'items').add({
        'id': 'bad',
        'kind': 'image',
        'shape': 'rectangle',
        'label': 'Bad',
        'x': 1.0,
        'y': 1.0,
        'w': 1.0,
        'h': 1.0,
        'fixed': false,
        'imageData': base64Encode(bytes),
      });
      expect(
        () => readEventBackup(jsonEncode(eventBackup([p]))),
        throwsFormatException,
      );
    }
  });

  test('Safe replacement preserves previous file on write failure and cleans temporary files', () async {
    final dir = await Directory('tmp/atomic-${uid()}').create(recursive: true);
    final file = File('${dir.path}/backup.json');
    await writeTextSafely(file.path, 'previous');
    await expectLater(
      writeFileSafely(file.path, BrokenBytes()),
      throwsStateError,
    );
    expect(await file.readAsString(), 'previous');
    expect((await dir.list().toList()).length, 1);
    await writeTextSafely(file.path, 'next');
    expect(await file.readAsString(), 'next');
  });

  test('Recovery retains previous content, recovers deleted events and isolates damaged rows', () async {
    final store = Store();
    final folder = Directory('tmp/recovery-${uid()}').absolute;
    await store.open(path: folder.path);
    addTearDown(store.close);
    final p = demoProject();
    await store.save(p);
    p['name'] = 'Changed';
    await store.save(p);
    expect(
      (await store.recoveryCopies()).single['event']['name'],
      isNot('Changed'),
    );
    p['name'] = 'Changed again';
    await store.save(p);
    final index = await store.recoveryIndex();
    expect(index.single.containsKey('event'), false);
    expect(
      (await store.recoveryEvent(index.single['id']))['name'],
      index.single['name'],
    );
    expect(
      (await store.recoveryCopies()).length,
      1,
      reason: 'Frequent saves do not duplicate all images',
    );
    await store.db.insert('projects', {
      'id': 'broken',
      'data': '{invalid',
      'updated': DateTime.now().toIso8601String(),
    });
    expect((await store.load()).single['name'], 'Changed again');
    expect(store.loadIssues, ['broken']);
    await store.delete(p['id']);
    expect(
      (await store.recoveryCopies()).first['event']['name'],
      'Changed again',
    );
    expect(
      await store.db.query('projects', where: 'id = ?', whereArgs: ['broken']),
      hasLength(1),
    );
    await store.clearRecoveryCopies();
    expect(await store.recoveryIndex(), isEmpty);
  });

  testWidgets('Navigation release reaches the plan while a menu has focus', (
    t,
  ) async {
    desktop(t);
    await t.pumpWidget(Tableo(store: SnapshotStore()));
    await t.pumpAndSettle();
    await t.sendKeyDownEvent(LogicalKeyboardKey.space);
    await clickTool(t, 'display');
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    final blocker = t.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byType(InteractiveViewer),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(blocker.ignoring, false);
  });

  testWidgets('Window close waits until pending writes finish', (t) async {
    desktop(t);
    final store = DelayedStore();
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Modifier l’objectif'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '28');
    await t.tap(find.text('Enregistrer').last);
    await t.pumpAndSettle();
    final response = Completer<ByteData?>();
    const codec = StandardMethodCodec();
    // Simulate the Windows host request without closing the test application.
    // ignore: deprecated_member_use
    unawaited(
      t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'sallunio/window',
        codec.encodeMethodCall(const MethodCall('requestClose')),
        response.complete,
      ),
    );
    await t.pump();
    expect(response.isCompleted, false);
    store.write.complete();
    await t.pumpAndSettle();
    expect(codec.decodeEnvelope((await response.future)!), true);
    expect(store.saved['attendanceTarget'], 28);
  });

  testWidgets('Wiki link and plan focus are available on small screens', (
    t,
  ) async {
    t.view.physicalSize = const Size(1024, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final links = AuditLinks();
    await t.pumpWidget(Tableo(store: SnapshotStore(), linkOpener: links));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('help-wiki')));
    await t.pumpAndSettle();
    expect(
      links.opened.toString(),
      'https://github.com/LC-Soft-Workshop/Sallunio/wiki',
    );
    expect(
      find.byKey(const ValueKey('workspace-Personnes réservées')),
      findsOneWidget,
    );
    final before = t.getSize(find.byType(InteractiveViewer));
    await t.tap(find.byKey(const ValueKey('plan-focus')));
    await t.pumpAndSettle();
    final after = t.getSize(find.byType(InteractiveViewer));
    expect(
      find.byKey(const ValueKey('workspace-Personnes réservées')),
      findsNothing,
    );
    expect(after.width, greaterThan(before.width));
    expect(after.height, greaterThan(before.height));
    expect(find.byKey(const ValueKey('plan-arrange-button')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Failed save remains visible and retry saves the edited plan', (
    t,
  ) async {
    desktop(t);
    final store = FailingStore();
    await t.pumpWidget(Tableo(store: store));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Modifier l’objectif'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '27');
    await t.tap(find.text('Enregistrer').last);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error-banner')), findsOneWidget);
    expect(store.saved['attendanceTarget'], isNull);
    store.fail = false;
    await t.tap(find.text('Réessayer'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error-banner')), findsNothing);
    expect(store.saved['attendanceTarget'], 27);
  });
}
