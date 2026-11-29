import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'domain.dart';
import 'storage.dart';

/// Only called by --smoke-test with an isolated fictional directory.
Future<void> interruptedStorageWorker(String directory) async {
  final store = Store();
  await store.open(path: directory);
  final event = newProject('Avant interruption fictive');
  await store.save(event);
  await store.db.transaction((transaction) async {
    event['name'] = 'Écriture non validée';
    await transaction.update(
      'projects',
      {'data': jsonEncode(event)},
      where: 'id = ?',
      whereArgs: [event['id']],
    );
    await File('$directory/transaction-ready')
        .writeAsString('ready', flush: true);
    await Completer<void>().future;
  });
}

Future<void> verifyInterruptedStorage(String testDirectory) async {
  final directory = Directory('$testDirectory/${uid()}/transaction-worker')
      .absolute;
  await directory.create(recursive: true);
  final worker = await Process.start(Platform.resolvedExecutable, [
    '--smoke-test',
    directory.path,
  ]);
  unawaited(worker.stdout.drain<void>());
  unawaited(worker.stderr.drain<void>());
  try {
    final ready = File('${directory.path}/transaction-ready');
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!await ready.exists()) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('Test interruption : délai dépassé.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    final terminated = worker.kill();
    await worker.exitCode;
    if (!terminated) {
      throw StateError(
        'Le processus fictif n’a pas pu être interrompu pendant l’écriture.',
      );
    }
    final restored = Store();
    await restored.open(path: directory.path);
    try {
      final events = await restored.load();
      if (events.length != 1 ||
          events.single['name'] != 'Avant interruption fictive') {
        throw StateError('Transaction interrompue non récupérée.');
      }
    } finally {
      await restored.close();
    }
  } finally {
    worker.kill();
  }
}
