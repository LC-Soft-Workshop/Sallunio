import 'dart:async';
import 'dart:isolate';

import 'domain.dart';
import 'event_backup.dart';
import 'import_safety.dart';

Future<void> _readImport((SendPort, String, bool) request) async {
  try {
    final text = await readImportFile(request.$2);
    final rooms = <Json>[];
    final data = request.$3
        ? parseCsv(text)
        : readEventBackup(text, library: rooms);
    request.$1.send({'data': data, 'rooms': rooms});
  } catch (error) {
    request.$1.send({
      'error': error is FormatException
          ? 'Fichier invalide : ${error.message}'
          : 'Le fichier ne peut pas être lu. Vérifier son emplacement et les droits d’accès.',
    });
  }
}

/// Cancellation terminates the worker; it never receives a store or live event.
class ImportJob {
  final _result = Completer<List<dynamic>?>();
  final _messages = ReceivePort();
  Isolate? _worker;
  final _started = Completer<void>();
  Future<void> get started => _started.future;
  Future<List<dynamic>?> get result => _result.future;
  ImportJob(String path, {bool csv = false, List<Json>? library}) {
    _messages.listen((message) {
      if (_result.isCompleted) return;
      if (message is Map && message['data'] is List) {
        library?.addAll((message['rooms'] as List).cast<Json>());
        _result.complete(message['data'] as List);
      } else {
        _result.completeError(
          FormatException(
            message is Map
                ? '${message['error']}'
                : 'La lecture du fichier a été interrompue.',
          ),
        );
      }
      _dispose();
    });
    _start(path, csv);
  }
  Future<void> _start(String path, bool csv) async {
    try {
      _worker = await Isolate.spawn(
        _readImport,
        (_messages.sendPort, path, csv),
        onError: _messages.sendPort,
        onExit: _messages.sendPort,
      );
      _started.complete();
      if (_result.isCompleted) _dispose();
    } catch (error) {
      if (!_started.isCompleted) _started.complete();
      if (!_result.isCompleted) _result.completeError(error);
      _dispose();
    }
  }

  void cancel() {
    if (!_result.isCompleted) _result.complete(null);
    _dispose();
  }

  void _dispose() {
    _worker?.kill(priority: Isolate.immediate);
    _messages.close();
  }
}
