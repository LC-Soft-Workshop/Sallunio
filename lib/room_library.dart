import 'dart:convert';
import 'dart:math';

import 'domain.dart';

const permanentKinds = {'door', 'entry', 'exit', 'obstacle', 'zone'};
Json _pickFields(Json value, String fields) => {
  for (final key in fields.split(' '))
    if (value.containsKey(key)) key: value[key],
};

List<Json> roomFeatures(
  Json event, {
  Set<String>? included,
  bool includeAreas = false,
}) => <Json>[
  for (final item in rows(event, 'items'))
    if (permanentKinds.contains(item['kind']) &&
        (included == null
            ? includeAreas || !isLayoutArea(item)
            : included.contains(item['id'])))
      _pickFields(
        item,
        'id kind label x y w h angle shape fixed zoneColor zoneFill baseZ zoneHeight obstacleHeight stageGap mainAisle stage opening doorPmr doorSign accessAudience zoneExclusion proximityEnabled',
      ),
];

// The room owns the whole stock, regardless of an event's limits or placements.
int theoreticalRoomSeats(Iterable<Json> models) {
  var seats = 0;
  for (final m in models) {
    if (m['source'] != 'Salle' ||
        furnitureUse(m) != furnitureUses.first ||
        ['autre', 'chaise enfant', 'emplacement PMR'].contains(m['shape'])) {
      continue;
    }
    seats += (m['quantity'] as int) * (m['capacity'] as int);
  }
  return seats;
}

Json eventRoomOption(Json project) => {
  ...project['room'] as Json,
  '_from': project['name'],
  '_features': roomFeatures(project, includeAreas: true),
  '_models': rows(
    project,
    'types',
  ).where((m) => m['source'] == 'Salle').toList(),
};

/// Only physical room features and explicitly room-owned inventory may travel.
Json roomTemplate(
  Json event, {
  Set<String>? included,
  bool stock = true,
  String? id,
}) {
  final room = _pickFields(
    event['room'],
    'name width height alias address polygon',
  );
  final items = roomFeatures(event, included: included);
  final models = <Json>[
    if (stock)
      for (final t in rows(event, 'types'))
        if (t['source'] == 'Salle')
          _pickFields(
            t,
            'id name shape w h capacity sides seatSide quantity limit source enabled seating usage joinGap joinGapSides',
          ),
  ];
  final template = clone({
    'id': id ?? uid(),
    'room': room,
    'items': items,
    'types': models,
  });
  final check = newProject('Vérification de la salle')..addAll(template);
  validateProject(check);
  if ((room['name'] as String).trim().isEmpty ||
      items.any((i) => !obliqueInsideRoom(check, i))) {
    throw const FormatException(
      'Vérifiez le nom et les éléments dépassant des limites de la salle.',
    );
  }
  return template;
}

// Display only. Never transfer furniture positions to a new event or a room export.
List<Json> roomSilhouettes(Json room, Iterable<Json> items) => [
  for (final i in items)
    if (isSeatingFurniture(i) && !tableOutsideRoom({'room': room}, i))
      _pickFields(i, 'kind shape x y w h angle'),
];

List<Json> checkedRooms(dynamic data, {bool local = false}) {
  if (data is! List || data.length > 1000) {
    throw const FormatException('Liste de salles invalide.');
  }
  final ids = <String>{};
  return [
    for (final entry in data)
      (() {
        if (entry is! Json ||
            entry['room'] is! Json ||
            entry['id'] is! String ||
            !ids.add(entry['id']) ||
            entry['items'] is! List ||
            entry['types'] is! List ||
            (entry['items'] as List).length > 5000 ||
            (entry['types'] as List).length > 1000 ||
            rows(
              entry,
              'items',
            ).any((i) => !permanentKinds.contains(i['kind'])) ||
            rows(entry, 'types').any((t) => t['source'] != 'Salle')) {
          throw const FormatException('Fiche de salle invalide.');
        }
        final clean = roomTemplate(
          entry,
          id: entry['id'],
          included: rows(entry, 'items').map((i) => i['id'] as String).toSet(),
        );
        if (local && entry['preview'] is List) {
          clean['preview'] = roomSilhouettes(
            clean['room'],
            rows(entry, 'preview'),
          );
        }
        return clean;
      })(),
  ];
}

String encodeRoom(Json room) => jsonEncode({
  'format': 'sallunio-room',
  'version': 1,
  'template': checkedRooms([room]).single,
});
Json decodeRoom(String text) {
  final data = jsonDecode(text);
  if (data is! Json ||
      data['format'] != 'sallunio-room' ||
      data['version'] != 1) {
    throw const FormatException('Fichier de salle Sallunio attendu.');
  }
  return checkedRooms([data['template']]).single;
}

List<Json> mergeRooms(List<Json> current, List<Json> incoming) {
  final result = [...current];
  String signature(Json r) => jsonEncode([r['room'], r['items'], r['types']]);
  final known = current.map(signature).toSet();
  final names = current.map((r) => r['room']['name']).toSet();
  for (final fresh in incoming) {
    if (!known.add(signature(fresh))) continue;
    final copy = clone(fresh);
    if (result.any((r) => r['id'] == copy['id'])) copy['id'] = uid();
    final base = copy['room']['name'];
    var n = 2;
    while (!names.add(copy['room']['name'])) {
      copy['room']['name'] = '$base (${n++})';
    }
    result.add(copy);
  }
  return result;
}

// The event has its own IDs, permissions and bookings. Only these references
// identify the source of a stock entry across renames and subsequent copies.
Json eventRoomModel(
  Json model,
  String? roomId, {
  int? allowed,
  bool stands = false,
}) {
  final quantity = model['quantity'] as int;
  final n = allowed ?? quantity;
  if (n < 0 || n > quantity) {
    throw const FormatException('Quantité hors stock.');
  }
  final t = clone(model)
    ..['id'] = uid()
    ..['enabled'] = n > 0
    ..['limit'] = n == 0 ? quantity : n;
  if (roomId != null) {
    t['roomLibraryId'] = roomId;
    t['roomModelId'] = model['id'];
  }
  if (stands &&
      ['carré', 'rectangle', 'cercle'].contains(t['shape']) &&
      t['usage'] != 'Service') {
    t['usage'] = furnitureUses[1];
  }
  return t;
}

bool sameRoomModel(Json a, Json b) =>
    ['name', 'shape', 'w', 'h'].every((k) => a[k] == b[k]);

class RoomInventoryUpdate {
  final Json draft;
  final changes = <String>[];
  final warnings = <String>[];
  RoomInventoryUpdate(Json event, Json room) : draft = clone(event) {
    if (event['eventLocked'] == true || event['planLocked'] == true) {
      throw const FormatException('Déverrouillez le plan.');
    }
    final rid = room['id'] as String;
    final types = rows(draft, 'types');
    final linked = types
        .where((t) => t['source'] == 'Salle' && t['roomLibraryId'] == rid)
        .toList();
    final unmatched = types
        .where((t) => t['source'] == 'Salle' && t['roomLibraryId'] == null)
        .toList();
    final placed = <String, int>{};
    for (final i in rows(event, 'items')) {
      if (i['type'] is String) {
        placed.update(i['type'], (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final childNeeds = rows(
      event,
      'groups',
    ).any((g) => number(g['childChairs']) > 0);
    final source = rows(room, 'types');
    for (final model in source) {
      final label = model['name'];
      final qty = model['quantity'] as int;
      Json? local = linked
          .where((t) => t['roomModelId'] == model['id'])
          .firstOrNull;
      local ??= unmatched
          .where((t) => t['id'] == model['id'] || sameRoomModel(t, model))
          .firstOrNull;
      if (local == null) {
        types.add(
          eventRoomModel(
            model,
            rid,
            stands: eventAssignmentMode(draft) == assignmentModes[1],
          ),
        );
        changes.add('Ajouter $label · $qty');
        continue;
      }
      linked.remove(local);
      unmatched.remove(local);
      final used = placed[local['id']] ?? 0;
      if (qty < used ||
          (childNeeds &&
              local['shape'] == 'chaise enfant' &&
              qty < local['quantity'])) {
        warnings.add(
          '$label · $qty disponibles dans la salle, ${used > 0 ? "$used déjà sur le plan" : "chaises enfant réservées"}. Stock précédent conservé.',
        );
        continue;
      }
      final old = local['quantity'] as int;
      final ceiling = local['limit'] as int;
      final limit = ceiling == old ? qty : min(ceiling, qty);
      final modified = <String>[];
      if (old != qty) modified.add('$old → $qty');
      if (limit != ceiling) modified.add('limite $ceiling → $limit');
      if (local['name'] != label) {
        modified.add('ancien nom « ${local["name"]} »');
      }
      final geometry = [
        'w',
        'h',
        'shape',
        'capacity',
        'sides',
        'seatSide',
        'seating',
      ];
      if (geometry.any((k) => model.containsKey(k) && model[k] != local![k])) {
        if (used > 0 || local['shape'] == 'chaise enfant' && childNeeds) {
          warnings.add(
            '$label · caractéristiques conservées pour les meubles déjà utilisés.',
          );
        } else {
          for (final k in geometry) {
            if (model.containsKey(k)) local[k] = model[k];
          }
          if (model['usage'] != null &&
              model['shape'] != 'rectangle' &&
              model['shape'] != 'carré' &&
              model['shape'] != 'cercle') {
            local['usage'] = model['usage'];
          }
          modified.add('caractéristiques du modèle');
        }
      }
      if (local['roomLibraryId'] != rid) modified.add('relier à cette salle');
      local
        ..['quantity'] = qty
        ..['limit'] = limit
        ..['name'] = label
        ..['roomLibraryId'] = rid
        ..['roomModelId'] = model['id'];
      if (modified.isNotEmpty) changes.add('$label · ${modified.join(" · ")}');
    }
    for (final missing in linked) {
      if ((placed[missing['id']] ?? 0) > 0 ||
          missing['shape'] == 'chaise enfant' && childNeeds) {
        warnings.add(
          '${missing["name"]} · retiré de la salle mais toujours utilisé. Modèle conservé.',
        );
      } else {
        changes.add(
          'Retirer du stock de cet événement · ${missing["name"]} (non utilisé)',
        );
        types.remove(missing);
      }
    }
    if (draft['roomLibraryId'] != rid) {
      changes.add('Associer le stock à « ${room["room"]["name"]} »');
    }
    draft['roomLibraryId'] = rid;
    validateProject(draft);
  }
}

Json roomFromEvent(
  Json event, {
  Json? previous,
  required Set<String> included,
  required bool dimensions,
  required bool features,
  required bool stock,
}) {
  final id = previous?['id'] ?? uid();
  final base = clone(event);
  if (previous != null) {
    if (!dimensions) base['room'] = clone(previous['room']);
    if (!features) base['items'] = rows(previous, 'items').map(clone).toList();
    if (!stock) base['types'] = rows(previous, 'types').map(clone).toList();
  }
  final template = roomTemplate(
    base,
    id: id,
    stock: stock || previous != null,
    included: features
        ? included
        : rows(base, 'items').map((i) => i['id'] as String).toSet(),
  );
  if (stock) {
    final original = rows(event, 'types');
    final old = previous == null ? <Json>[] : rows(previous, 'types').toList();
    final ids = <String>{};
    for (final model in rows(template, 'types')) {
      final item = original.firstWhere((t) => t['id'] == model['id']);
      final match =
          old
              .where(
                (t) =>
                    item['roomLibraryId'] == id &&
                    item['roomModelId'] == t['id'],
              )
              .firstOrNull ??
          old
              .where((t) => t['id'] == item['id'] || sameRoomModel(t, item))
              .firstOrNull;
      old.remove(match);
      model['id'] = match?['id'] ?? item['id'];
      if (!ids.add(model['id'])) {
        throw const FormatException(
          'Deux modèles correspondent au même meuble. Vérifiez les noms.',
        );
      }
      model['limit'] = model['quantity'];
      model['enabled'] = true;
    }
  }
  if (previous?['preview'] is List) {
    template['preview'] = roomSilhouettes(
      template['room'],
      rows(previous!, 'preview'),
    );
  }
  return template;
}

Json roomOption(Json template, String origin) => {
  ...template['room'] as Json,
  '_from': origin,
  '_libraryId': template['id'],
  '_models': template['types'],
  '_features': template['items'],
};

Json applyRoomCopy(Json event, Json template, {required bool includeStock}) {
  if (event['eventLocked'] == true || event['planLocked'] == true) {
    throw const FormatException('Le plan est verrouillé.');
  }
  final clean = checkedRooms([template]).single;
  final draft = clone(event);
  final existing = rows(draft, 'items');
  final models = rows(draft, 'types');
  rows(draft, 'rooms').add(clone(draft['room']));
  draft['room'] = clean['room'];
  draft['roomLibraryId'] = clean['id'];
  for (final item in rows(clean, 'items')) {
    if (existing.any(
      (old) => ['kind', 'x', 'y', 'w', 'h', 'angle'].every(
        (k) =>
            k == 'kind' ? old[k] == item[k] : number(old[k]) == number(item[k]),
      ),
    )) {
      continue;
    }
    existing.add(item..['id'] = uid());
  }
  if (includeStock) {
    for (final model in rows(clean, 'types')) {
      final existingModel = models
          .where(
            (old) =>
                old['source'] == 'Salle' &&
                ((old['roomLibraryId'] == clean['id'] &&
                        old['roomModelId'] == model['id']) ||
                    sameRoomModel(old, model)),
          )
          .firstOrNull;
      if (existingModel != null) {
        if (existingModel['roomLibraryId'] == null) {
          existingModel['roomLibraryId'] = clean['id'];
          existingModel['roomModelId'] = model['id'];
        }
        continue;
      }
      models.add(
        eventRoomModel(
          model,
          clean['id'],
          stands: eventAssignmentMode(event) == assignmentModes[1],
        ),
      );
    }
  }
  draft.remove('planView');
  validateProject(draft);
  return draft;
}
