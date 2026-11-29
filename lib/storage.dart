import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'domain.dart';

Json _decodeStoredRows(List<Map<String, Object?>> values) {
  final events = <Json>[], issues = <String>[];
  for (final row in values) {
    try {
      final event = jsonDecode(row['data'] as String) as Json;
      validateProject(event);
      events.add({'event': event, 'date': row['created']});
    } catch (_) {
      issues.add('${row['id']}');
    }
  }
  return {'events': events, 'issues': issues};
}

Future<Json> _decodeInBackground(List<Map<String, Object?>> values) =>
    Isolate.run(() => _decodeStoredRows(values));

String defaultDataDirectory({Map<String, String>? environment}) {
  final values = environment ?? Platform.environment;
  final roaming = values['APPDATA'],
      local = values['LOCALAPPDATA'],
      profile = values['USERPROFILE'];
  final root = roaming != null && roaming.isNotEmpty
      ? roaming
      : local != null && local.isNotEmpty
      ? local
      : profile != null && profile.isNotEmpty
      ? '$profile${Platform.pathSeparator}AppData${Platform.pathSeparator}Roaming'
      : null;
  if (root == null) {
    throw const FileSystemException(
      'Dossier personnel Windows introuvable. Aucun fichier de données n’a été remplacé.',
    );
  }
  return '$root${Platform.pathSeparator}Tableo';
}

class Store {
  bool demoOnEmpty = true;
  bool darkMode = false;
  String panShortcut = 'Espace';
  List<String> eventOrder = [];
  final loadIssues = <String>[];
  bool _opened = false;
  late Database db;
  late String directory;
  Future<void> open({String? path}) async {
    sqfliteFfiInit();
    directory = path ?? defaultDataDirectory();
    await Directory(directory).create(recursive: true);
    db = await databaseFactoryFfi.openDatabase(
      '$directory${Platform.pathSeparator}tableo.sqlite',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE projects (id TEXT PRIMARY KEY, data TEXT NOT NULL, updated TEXT NOT NULL)',
          );
        },
      ),
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS app_state (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS project_recovery (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, data TEXT NOT NULL, created TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS recovery_project ON project_recovery (project_id, created)',
    );
    final state = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: ['demo_on_empty'],
    );
    demoOnEmpty = state.isEmpty || state.first['value'] != '0';
    final theme = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: ['dark_mode'],
    );
    darkMode = theme.isNotEmpty && theme.first['value'] == '1';
    final order = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: ['event_order'],
    );
    if (order.isNotEmpty) {
      try {
        final parsed = jsonDecode(order.first['value'] as String);
        if (parsed is List && parsed.every((id) => id is String)) {
          eventOrder = parsed.cast<String>();
        }
      } on FormatException {
        eventOrder = [];
      }
    }
    final navigation = await db.query(
      'app_state',
      where: 'key = ?',
      whereArgs: ['pan_shortcut'],
    );
    if (navigation.isNotEmpty &&
        ['Espace', 'Ctrl', 'Alt', 'Maj'].contains(navigation.first['value'])) {
      panShortcut = navigation.first['value'] as String;
    }
    _opened = true;
  }

  List<Json> orderedEvents(List<Json> events) {
    final ranks = {
      for (var i = 0; i < eventOrder.length; i++) eventOrder[i]: i,
    };
    final original = {
      for (var i = 0; i < events.length; i++) events[i]['id']: i,
    };
    return [...events]..sort((a, b) {
      final rank = (ranks[a['id']] ?? eventOrder.length).compareTo(
        ranks[b['id']] ?? eventOrder.length,
      );
      return rank != 0
          ? rank
          : original[a['id']]!.compareTo(original[b['id']]!);
    });
  }

  Future<void> saveEventOrder(List<String> ids) async {
    if (_opened) {
      await db.insert('app_state', {
        'key': 'event_order',
        'value': jsonEncode(ids),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    eventOrder = [...ids];
  }

  Future<void> savePanShortcut(String value) async {
    if (!['Espace', 'Ctrl', 'Alt', 'Maj'].contains(value)) {
      throw const FormatException('Touche de navigation invalide.');
    }
    if (_opened) {
      await db.insert('app_state', {
        'key': 'pan_shortcut',
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    panShortcut = value;
  }

  Future<void> saveDarkMode(bool value) async {
    if (_opened) {
      await db.insert('app_state', {
        'key': 'dark_mode',
        'value': value ? '1' : '0',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    darkMode = value;
  }

  Future<List<Json>> load() async {
    loadIssues.clear();
    final result = await _decodeInBackground(
      await db.query('projects', orderBy: 'updated DESC'),
    );
    loadIssues.addAll((result['issues'] as List).cast<String>());
    return [for (final entry in rows(result, 'events')) entry['event'] as Json];
  }

  Future<void> _remember(
    DatabaseExecutor executor,
    Map<String, Object?> row, {
    bool force = false,
  }) async {
    final now = DateTime.now();
    final last = await executor.query(
      'project_recovery',
      where: 'project_id = ?',
      whereArgs: [row['id']],
      orderBy: 'created DESC',
      limit: 1,
    );
    if (!force &&
        last.isNotEmpty &&
        now.difference(DateTime.parse(last.first['created'] as String)) <
            const Duration(minutes: 15)) {
      return;
    }
    await executor.insert('project_recovery', {
      'id': uid(),
      'project_id': row['id'],
      'data': row['data'],
      'created': now.toIso8601String(),
    });
    final excess = await executor.query(
      'project_recovery',
      columns: ['id'],
      where: 'project_id = ?',
      whereArgs: [row['id']],
      orderBy: 'created DESC',
      offset: 5,
      limit: 1000,
    );
    for (final entry in excess) {
      await executor.delete(
        'project_recovery',
        where: 'id = ?',
        whereArgs: [entry['id']],
      );
    }
    await executor.execute(
      'DELETE FROM project_recovery WHERE id NOT IN (SELECT id FROM project_recovery ORDER BY created DESC LIMIT 50)',
    );
  }

  Future<void> _save(DatabaseExecutor executor, Json p) async {
    final data = jsonEncode(p);
    final previous = await executor.query(
      'projects',
      where: 'id = ?',
      whereArgs: [p['id']],
    );
    if (previous.isNotEmpty && previous.first['data'] != data) {
      await _remember(executor, previous.first);
    }
    await executor.insert('projects', {
      'id': p['id'],
      'data': data,
      'updated': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> save(Json p) =>
      db.transaction((transaction) => _save(transaction, p));

  Future<List<Json>> recoveryCopies() async {
    if (!_opened) return [];
    final result = await _decodeInBackground(
      await db.query('project_recovery', orderBy: 'created DESC'),
    );
    return rows(result, 'events');
  }

  Future<void> clearRecoveryCopies() async {
    if (_opened) await db.delete('project_recovery');
  }

  Future<List<Json>> recoveryIndex() async {
    if (!_opened) return [];
    return [
      for (final row in await db.rawQuery(
        "SELECT id, created AS date, json_extract(data, '\$.name') AS name FROM project_recovery WHERE json_valid(data) ORDER BY created DESC",
      ))
        Map<String, dynamic>.from(row),
    ];
  }

  Future<Json> recoveryEvent(String id) async {
    final entries = await db.query(
      'project_recovery',
      where: 'id = ?',
      whereArgs: [id],
    );
    final decoded = await _decodeInBackground(entries);
    final copies = rows(decoded, 'events');
    if (copies.isEmpty) {
      throw const FormatException(
        'Cette copie est illisible. Choisir une autre date ou importer une sauvegarde.',
      );
    }
    return copies.single['event'] as Json;
  }

  Future<void> delete(String id) async {
    await db.transaction((transaction) async {
      final previous = await transaction.query(
        'projects',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (previous.isNotEmpty) {
        await _remember(transaction, previous.first, force: true);
      }
      final deleted = await transaction.delete(
        'projects',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted > 0) {
        await transaction.insert('app_state', {
          'key': 'demo_on_empty',
          'value': '0',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        demoOnEmpty = false;
      }
    });
  }

  Future<void> saveEvents(List<Json> events) =>
      db.transaction((transaction) async {
        for (final event in events) {
          await _save(transaction, event);
        }
      });

  Future<void> close() async {
    await db.close();
    _opened = false;
  }

  Future<void> flush() async {
    if (_opened) await db.rawQuery('SELECT 1');
  }
}
