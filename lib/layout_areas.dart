part of 'domain.dart';

bool isLayoutArea(Json item) =>
    item['kind'] == 'zone' && item['zoneExclusion'] == 'Non';
const layoutOutside = '@outside';
bool layoutInScope(Json p, String scope, Json item) {
  final areas = rows(p, 'items').where(isLayoutArea);
  if (scope == '') return true;
  bool belongsTo(Json area) =>
      layoutContains(area, item) ||
      (item['unplacedByArrangement'] == true &&
          item['layoutAreaId'] == area['id']);
  if (scope == layoutOutside) return !areas.any(belongsTo);
  return areas.any((a) => a['id'] == scope && belongsTo(a));
}

Set<String> layoutModelsForMode(Json p, String scope, String mode) => tables(p)
    .where(
      (t) =>
          layoutInScope(p, scope, t) &&
          t['fixed'] != true &&
          furnitureUse(t) != 'Service' &&
          (mode != 'Oblique' || t['kind'] == 'table') &&
          (mode != 'Scène' || ['chair', 'bench', 'pmr'].contains(t['kind'])) &&
          (mode != 'Parcours' ||
              (t['kind'] == 'table' && t['usage'] != 'Places assises')),
    )
    .map(layoutModelKey)
    .toSet();

String layoutModelKey(Json item) =>
    item['type'] as String? ?? '@${item['kind']}';
bool layoutContains(Json area, Json item) {
  final b = furnitureAabb(item);
  final x = number(b['x']) + number(b['w']) / 2;
  final y = number(b['y']) + number(b['h']) / 2;
  return x >= number(area['x']) &&
      x < number(area['x']) + number(area['w']) &&
      y >= number(area['y']) &&
      y < number(area['y']) + number(area['h']);
}

String layoutFingerprint(Json p, Json area) => jsonEncode([
  for (final key in ['x', 'y', 'w', 'h', 'angle', 'zoneExclusion']) area[key],
  p['comfort'],
  p['joining'],
  p['wallSupport'],
  for (final item in physicalPlanItems(p).where((i) => layoutContains(area, i)))
    [
      item['id'],
      item['x'],
      item['y'],
      item['w'],
      item['h'],
      item['angle'],
      item['fixed'],
      item['usage'],
    ],
]);

/// Calculate in an isolated copy, and apply only the selected furniture.
/// Preserve inventory and non-selected objects. Reconcile mobile reservations
/// only after the final room coordinates are known.
int arrangeSelection(Json p, {int Function(Json)? run}) {
  final failed = _arrangeSelection(p, run: run);
  if (p['arrangementMode'] != 'Parcours' && eventHasPmr(p)) {
    final scope = p['layoutSelection']?['area'] ?? '';
    final models = p['layoutSelection']?['models'] as List?;
    reconcileMobility(p, {
      for (final t in tables(p))
        if (furnitureUse(t) == furnitureUses.first &&
            layoutInScope(p, scope, t) &&
            (models == null || models.contains(layoutModelKey(t))))
          t['id'] as String,
    });
  }
  return failed;
}

int _arrangeSelection(Json p, {int Function(Json)? run}) {
  final selection = p['layoutSelection'] as Map?;
  if (selection == null) {
    final failed = (run ?? arrange)(p);
    parkUnplacedTables(p);
    return failed;
  }
  final areaId = selection['area'] ?? '';
  final area = rows(
    p,
    'items',
  ).where((i) => isLayoutArea(i) && i['id'] == areaId).firstOrNull;
  if (areaId != '' && areaId != layoutOutside && area == null) {
    throw const FormatException(
      'La zone d’aménagement a été retirée ou est excluante.',
    );
  }
  if (area != null &&
      (!['rectangle', 'carré'].contains(area['shape']) ||
          number(area['angle']) % 360 != 0)) {
    throw const FormatException(
      'La disposition par zone nécessite une zone rectangulaire non pivotée.',
    );
  }
  if (area != null && !obliqueInsideRoom(p, area)) {
    throw const FormatException(
      'La zone d’aménagement doit rester entièrement dans la salle.',
    );
  }
  final models = (selection['models'] as List? ?? []).cast<String>().toSet();
  final reservedAreas = areaId == ''
      ? rows(p, 'items').where(isLayoutArea).where((zone) {
          final savedModels = zone['layoutSettings']?['models'] as List?;
          final assignedModels = savedModels != null && savedModels.isNotEmpty
              ? savedModels.cast<String>().toSet()
              : tables(p)
                    .where((t) => layoutContains(zone, t))
                    .map(layoutModelKey)
                    .toSet();
          return assignedModels.isNotEmpty &&
              assignedModels.every((model) => !models.contains(model));
        }).toList()
      : <Json>[];
  final targets = tables(p)
      .where(
        (t) =>
            models.contains(layoutModelKey(t)) &&
            layoutInScope(p, areaId, t) &&
            t['fixed'] != true &&
            (t['kind'] == 'other' || furnitureUse(t) != 'Service') &&
            (t['kind'] == 'other' ||
                p['arrangementMode'] != 'Scène' ||
                ['chair', 'bench', 'pmr'].contains(t['kind'])) &&
            (t['kind'] == 'other' ||
                p['arrangementMode'] != 'Oblique' ||
                t['kind'] == 'table') &&
            (t['kind'] == 'other' ||
                p['arrangementMode'] != 'Parcours' ||
                (t['kind'] == 'table' && t['usage'] != 'Places assises')),
      )
      .toList();
  if (targets.isEmpty) {
    throw FormatException(
      area == null
          ? 'Aucun mobilier mobile compatible avec ce mode dans le périmètre choisi. Vérifier les modèles cochés, leur usage et leur verrouillage.'
          : 'Aucun mobilier mobile compatible dans la zone « ${area['label']} ». Vérifier les modèles cochés ou choisir Toute la salle.',
    );
  }
  final natural = tables(p)
      .where(
        (t) =>
            t['fixed'] != true &&
            t['kind'] != 'other' &&
            furnitureUse(t) != 'Service' &&
            (p['arrangementMode'] != 'Scène' ||
                ['chair', 'bench', 'pmr'].contains(t['kind'])) &&
            (p['arrangementMode'] != 'Oblique' || t['kind'] == 'table') &&
            (p['arrangementMode'] != 'Parcours' ||
                (t['kind'] == 'table' && t['usage'] != 'Places assises')),
      )
      .toList();
  if (areaId == '' &&
      reservedAreas.isEmpty &&
      !targets.any((t) => t['kind'] == 'other') &&
      targets.length == natural.length) {
    if (selection['wallSupport'] is String) {
      p['wallSupport'] = selection['wallSupport'];
    }
    final failed = (run ?? arrange)(p);
    parkUnplacedTables(p);
    p['layoutUnplacedCount'] = failed;
    for (final t in targets) {
      t.remove('layoutAreaId');
    }
    p.remove('layoutRoutes');
    p['layoutGeneralSettings'] = {
      'mode': p['arrangementMode'] ?? 'Standard',
      'models': models.toList(),
      for (final key in [
        'audienceSettings',
        'obliqueSettings',
        'parcoursSettings',
        'arrangementCorner',
        'arrangementAisle',
        'wallSupport',
      ])
        key: p[key],
    };
    return failed;
  }
  final ids = targets.map((t) => t['id']).toSet();
  final ox = area == null ? 0.0 : number(area['x']);
  final oy = area == null ? 0.0 : number(area['y']);
  final width = area == null ? number(p['room']['width']) : number(area['w']);
  final height = area == null ? number(p['room']['height']) : number(area['h']);
  final q = clone(p);
  // Resolve before cropping the room to the selected area.
  q['_lotoVertical'] = lotoVertical(p);
  q.remove('layoutSelection');
  q.remove('layoutRoutes');
  if (area != null) {
    _localDoorSpaces(p, q, ox, oy);
    q['_localLayoutArea'] = true;
    q['room'] = {'name': area['label'], 'width': width, 'height': height};
  }
  if (selection['wallSupport'] is String) {
    q['wallSupport'] = selection['wallSupport'];
  }
  if (q['arrangementMode'] == 'Oblique' && q['obliqueSettings'] is Map) {
    q['wallSupport'] = q['obliqueSettings']['wall'] ?? q['wallSupport'];
  }
  if (area != null && q['arrangementMode'] == 'Scène') {
    final insets = audienceWallInsets(p, allowSupport: true);
    final allowed = wallSides(q);
    q['_audienceWallInsets'] = {
      'left': allowed.contains('left') ? 0.0 : max(0.0, insets['left']! - ox),
      'top': allowed.contains('top') ? 0.0 : max(0.0, insets['top']! - oy),
      'right': allowed.contains('right')
          ? 0.0
          : max(
              0.0,
              insets['right']! - (number(p['room']['width']) - ox - width),
            ),
      'bottom': allowed.contains('bottom')
          ? 0.0
          : max(
              0.0,
              insets['bottom']! - (number(p['room']['height']) - oy - height),
            ),
    };
  }
  final localItems = <Json>[];
  for (final original in rows(p, 'items')) {
    if (isLayoutArea(original)) {
      if (areaId == layoutOutside || reservedAreas.contains(original)) {
        localItems.add({...clone(original), 'zoneExclusion': 'Oui'});
      }
      continue;
    }
    final t = clone(original);
    if (ids.contains(t['id'])) t.remove('layoutAreaId');
    t['x'] = number(t['x']) - ox;
    t['y'] = number(t['y']) - oy;
    if (!ids.contains(t['id']) && isSeatingFurniture(t)) {
      // Fixed collision geometry, not a participant in another layout engine.
      final b = furnitureAabb(t);
      if (number(b['x']) >= width ||
          number(b['y']) >= height ||
          number(b['x']) + number(b['w']) <= 0 ||
          number(b['y']) + number(b['h']) <= 0) {
        continue;
      }
      if (number(b['x']) >= 0 &&
          number(b['y']) >= 0 &&
          number(b['x']) + number(b['w']) <= width &&
          number(b['y']) + number(b['h']) <= height) {
        t['fixed'] = true;
        localItems.add(t);
        continue;
      }
      t.addAll({
        'kind': 'obstacle',
        'capacity': 0,
        'fixed': true,
        'angle': 0.0,
        'x': max(0.0, number(b['x'])),
        'y': max(0.0, number(b['y'])),
        'w':
            min(width, number(b['x']) + number(b['w'])) -
            max(0.0, number(b['x'])),
        'h':
            min(height, number(b['y']) + number(b['h'])) -
            max(0.0, number(b['y'])),
      });
    }
    if (t['kind'] == 'other') t['fixed'] = true;
    localItems.add(t);
  }
  final otherTargets = localItems
      .where((t) => ids.contains(t['id']) && t['kind'] == 'other')
      .toList();
  localItems.removeWhere((t) => otherTargets.contains(t));
  q['items'] = localItems;
  if (area != null && q['arrangementMode'] == 'Parcours') {
    localItems.removeWhere(
      (i) =>
          (i['kind'] == 'entry' || i['kind'] == 'exit') &&
          !layoutContains({'x': 0.0, 'y': 0.0, 'w': width, 'h': height}, i),
    );
    if (!localItems.any((i) => i['kind'] == 'entry' || i['kind'] == 'exit')) {
      final gateW = min(.1, width / 4), gateH = min(.6, height / 4);
      for (final kind in ['entry', 'exit']) {
        localItems.add({
          'id': '@layout-$kind-$areaId',
          'kind': kind,
          'label': 'Accès de la zone',
          'shape': 'rectangle',
          'fixed': true,
          'x': kind == 'entry' ? 0.0 : width - gateW,
          'y': height / 2 - gateH / 2,
          'w': gateW,
          'h': gateH,
        });
      }
    }
  }

  // Other furniture has no seats or stand assignments. It is explicitly opt-in.
  for (final t in otherTargets) {
    rows(q, 'items').add(t);
    t['fixed'] = false;
    final position = findPosition(
      q,
      t,
      physicalPlanItems(q)
          .where(
            (i) => i['id'] != t['id'] && i['unplacedByArrangement'] != true,
          )
          .toList(),
    );
    if (position == null) {
      t['x'] = width + 1.0;
      t['y'] = 0.0;
      t['unplacedByArrangement'] = true;
    } else {
      t.addAll(position);
      t.remove('unplacedByArrangement');
    }
    t['fixed'] = true;
  }
  final regular = targets.where((t) => t['kind'] != 'other').toList();
  if (regular.isNotEmpty) (run ?? arrange)(q);
  var failed = 0;
  final computed = {for (final t in tables(q)) t['id']: t};
  final proposals = <String, Json>{};
  for (final original in targets) {
    final t = computed[original['id']]!;
    final outside =
        t['unplacedByArrangement'] == true || !obliqueInsideRoom(q, t);
    final result = Map<String, dynamic>.from(t);
    if (outside) {
      result['x'] =
          number(p['room']['width']) +
          1.0 +
          (failed % 4) * (targets.map((t) => number(t['w'])).reduce(max) + .5);
      result['y'] =
          (failed ~/ 4) *
          (targets.map((t) => number(t['h'])).reduce(max) + 1.0);
      result['unplacedByArrangement'] = true;
      failed++;
    } else {
      result['x'] = number(t['x']) + ox;
      result['y'] = number(t['y']) + oy;
      result.remove('unplacedByArrangement');
    }
    result['fixed'] = original['fixed'];
    if (area != null) {
      result['layoutAreaId'] = areaId;
    } else {
      result.remove('layoutAreaId');
    }
    proposals[original['id']] = result;
  }
  // Commit after all calculations succeeded.
  for (final original in targets) {
    final result = proposals[original['id']]!;
    original.clear();
    original.addAll(result);
  }
  parkUnplacedTables(p);
  if (q['obliqueWarnings'] is List) {
    p['obliqueWarnings'] = q['obliqueWarnings'];
  }
  if (area != null) {
    area['layoutSettings'] = {
      'mode': q['arrangementMode'] ?? 'Standard',
      'warnings': q['arrangementMode'] == 'Parcours'
          ? parcoursWarnings(q)
          : (q['obliqueWarnings'] as List? ?? []),
      'models': models.toList(),
      for (final key in [
        'audienceSettings',
        'obliqueSettings',
        'parcoursSettings',
        'arrangementCorner',
        'arrangementAisle',
        'wallSupport',
      ])
        key: q[key],
    };
    final routes = Map<String, dynamic>.from(p['layoutRoutes'] as Map? ?? {});
    routes.remove(areaId);
    if (q['arrangementMode'] == 'Parcours' && q['parcoursPlan'] is Map) {
      routes[areaId] = {
        'paths': [
          for (final path in (q['parcoursPlan']['paths'] as List? ?? []))
            [
              for (final point in path as List)
                [number(point[0]) + ox, number(point[1]) + oy],
            ],
        ],
        'fingerprint': layoutFingerprint(p, area),
      };
    }
    p['layoutRoutes'] = routes;
    p['arrangementMode'] = selection['previousMode'] ?? 'Standard';
  } else {
    for (final key in ['parcoursPlan', 'obliqueWarnings']) {
      if (q.containsKey(key)) {
        p[key] = q[key];
      } else {
        p.remove(key);
      }
    }
    if (areaId != layoutOutside) {
      final routes = p['layoutRoutes'] as Map?;
      routes?.removeWhere(
        (key, value) => targets.any((t) => layoutInScope(p, key as String, t)),
      );
    }
    p['layoutGeneralSettings'] = {
      'mode': q['arrangementMode'] ?? 'Standard',
      'models': models.toList(),
      for (final key in [
        'audienceSettings',
        'obliqueSettings',
        'parcoursSettings',
        'arrangementCorner',
        'arrangementAisle',
        'wallSupport',
      ])
        key: q[key],
    };
    if (p['parcoursPlan'] is Map) {
      p['parcoursPlan']['selectedIds'] = ids.toList();
      p['parcoursPlan']['signature'] = parcoursSignature(p);
    }
  }
  p['layoutUnplacedCount'] = failed;
  return failed;
}

List<List<Point<double>>> layoutParcoursPaths(
  Json p, {
  bool allowStale = false,
}) => [
  for (final entry in (p['layoutRoutes'] as Map? ?? {}).entries)
    if (entry.value is Map)
      for (final area in rows(
        p,
        'items',
      ).where((i) => isLayoutArea(i) && i['id'] == entry.key))
        if (allowStale ||
            entry.value['fingerprint'] == layoutFingerprint(p, area))
          for (final path in entry.value['paths'] as List? ?? [])
            [
              for (final point in path as List)
                Point(number(point[0]), number(point[1])),
            ],
];

bool layoutRoutesCurrent(Json p) {
  final all = layoutParcoursPaths(p, allowStale: true);
  return all.isNotEmpty && layoutParcoursPaths(p).length == all.length;
}

void pruneLayoutConfiguration(Json p) {
  _layoutIndexes[p] = null;
  final ids = rows(p, 'items').where(isLayoutArea).map((i) => i['id']).toSet();
  for (final area in rows(p, 'items').where(isLayoutArea)) {
    final settings = area['layoutSettings'];
    if (settings is! Map) continue;
    if (settings['audienceSettings'] is Map &&
        !rows(p, 'items').any(
          (i) =>
              i['kind'] == 'zone' &&
              !isLayoutArea(i) &&
              i['id'] == settings['audienceSettings']['scene'],
        )) {
      settings.remove('audienceSettings');
    }
    if (settings['obliqueSettings'] is Map &&
        settings['obliqueSettings']['reference'] != '' &&
        !rows(p, 'items').any(
          (i) =>
              i['kind'] == 'zone' &&
              i['id'] == settings['obliqueSettings']['reference'],
        )) {
      settings['obliqueSettings']['reference'] = '';
    }
  }

  (p['layoutRoutes'] as Map?)?.removeWhere((key, value) => !ids.contains(key));
  if (ids.isEmpty && p['layoutSelection']?['area'] == layoutOutside) {
    p.remove('layoutSelection');
  }
  if (p['layoutSelection'] is Map &&
      p['layoutSelection']['area'] != '' &&
      p['layoutSelection']['area'] != layoutOutside &&
      !ids.contains(p['layoutSelection']['area'])) {
    p.remove('layoutSelection');
  }
}

void validateLayoutConfiguration(Json p) {
  final selection = p['layoutSelection'];
  if (selection != null &&
      (selection is! Map ||
          selection['area'] is! String ||
          selection['models'] is! List ||
          (selection['models'] as List).any((v) => v is! String))) {
    throw const FormatException('Choix de disposition par zone invalide.');
  }
  final routes = p['layoutRoutes'];
  if (routes == null) return;
  if (routes is! Map) {
    throw const FormatException('Parcours par zone invalides.');
  }
  for (final entry in routes.entries) {
    final route = entry.value;
    if (entry.key is! String ||
        route is! Map ||
        route['fingerprint'] is! String ||
        route['paths'] is! List) {
      throw const FormatException('Parcours de zone invalide.');
    }
    for (final path in route['paths'] as List) {
      if (path is! List || path.length > 40000) {
        throw const FormatException('Tracé de zone invalide.');
      }
      for (final point in path) {
        if (point is! List ||
            point.length != 2 ||
            point.any((v) => v is! num || !v.isFinite)) {
          throw const FormatException('Point de parcours de zone invalide.');
        }
      }
    }
  }
}

Json layoutSavedSettings(Json p, Json? selection) {
  final areaId = selection?['area'] ?? (p['layoutSelection'] as Map?)?['area'];
  final area = rows(
    p,
    'items',
  ).where((i) => isLayoutArea(i) && i['id'] == areaId).firstOrNull;
  if ((areaId == '' || areaId == layoutOutside) &&
      p['layoutGeneralSettings'] is Map) {
    return Map<String, dynamic>.from(p['layoutGeneralSettings']);
  }
  return area?['layoutSettings'] is Map
      ? Map<String, dynamic>.from(area!['layoutSettings'])
      : p;
}

List<String> layoutAreaWarnings(Json p) => [
  for (final area in rows(p, 'items').where(isLayoutArea))
    for (final warning in (area['layoutSettings']?['warnings'] as List? ?? []))
      'Zone ${area['label']} : $warning',
];

final _layoutIndexes = Expando<(List, int, Map<dynamic, Json>)>();
Json? layoutItem(Json p, dynamic id) {
  final items = p['items'] as List;
  var cached = _layoutIndexes[p];
  if (cached == null ||
      !identical(cached.$1, items) ||
      cached.$2 != items.length) {
    cached = (
      items,
      items.length,
      {for (final item in rows(p, 'items')) item['id']: item},
    );
    _layoutIndexes[p] = cached;
  }
  return cached.$3[id];
}

/// Move an entire joined row off a seated boundary when that restores seats
/// without losing another table, its joins, or clearance elsewhere.
void _recoverAreaSeats(Json p) {
  final items = rows(p, 'items');
  final inside = tables(p).where((t) => !unplacedTable(p, t)).toList();
  var geo = PlanGeometry(p, items);
  final groups = <String, List<Json>>{};
  for (final t in inside) {
    (groups[geo.root(t['id'])] ??= []).add(t);
  }
  for (final row in groups.values) {
    if (row.any(
      (t) =>
          t['fixed'] == true ||
          t['kind'] != 'table' ||
          furnitureUse(t) != furnitureUses.first,
    )) {
      continue;
    }
    final edges = <String>{};
    for (final t in row) {
      edges.addAll(wallEdges(p, t).intersection(seatedEdges(t).keys.toSet()));
    }
    if (edges.isEmpty) continue;
    final step = row.map((t) => seatEnvelope(comfortTable(p, t))).reduce(max);
    for (final edge in edges) {
      final axis = edge == 'left' || edge == 'right' ? 'x' : 'y';
      final delta = edge == 'left' || edge == 'top' ? step : -step;
      final before = [for (final t in row) t[axis]];
      final oldCapacity = row.fold<int>(0, (n, t) => n + geo.capacity(t));
      for (final t in row) {
        t[axis] = number(t[axis]) + delta;
      }
      final next = PlanGeometry(p, items);
      if (row.every((t) => fits(p, t, items, geometry: next)) &&
          row.fold<int>(0, (n, t) => n + next.capacity(t)) > oldCapacity &&
          !inside.any(
            (t) => !row.contains(t) && next.sameAssembly(t, row.first),
          )) {
        geo = next;
      } else {
        for (var j = 0; j < row.length; j++) {
          row[j][axis] = before[j];
        }
      }
    }
  }
}

Json layoutContext(Json p, Json item) {
  if (p['_layoutContext'] == true || item['layoutAreaId'] == null) return p;
  final area = layoutItem(p, item['layoutAreaId']);
  if (area == null || !isLayoutArea(area) || !layoutContains(area, item)) {
    return p;
  }
  final saved = area['layoutSettings'];
  if (saved is! Map ||
      !(saved['models'] as List? ?? []).contains(layoutModelKey(item))) {
    return p;
  }
  if (saved['mode'] == 'Parcours' && item['usage'] == 'Places assises') {
    return p;
  }
  return {
    ...p,
    '_layoutContext': true,
    'arrangementMode': saved['mode'],
    'wallSupport': saved['wallSupport'] ?? 'Aucun',
    '_layoutBounds': area,
    for (final key in [
      'parcoursSettings',
      'audienceSettings',
      'obliqueSettings',
    ])
      if (saved[key] != null) key: saved[key],
  };
}

/// Placement at insertion respects the requested area without moving existing items.
Json? findPositionForLayout(
  Json p,
  Json item,
  List<Json> others,
  String scope, {
  Point<double>? preferredCenter,
}) {
  Json? place(
    Json project,
    Json furniture,
    List<Json> barriers,
    double ox,
    double oy,
  ) {
    final center = preferredCenter;
    if (center != null) {
      final candidate = <String, dynamic>{
        ...furniture,
        'x': center.x - ox - number(furniture['w']) / 2,
        'y': center.y - oy - number(furniture['h']) / 2,
      };
      if (!tableOutsideRoom(project, candidate) &&
          fits(project, candidate, barriers)) {
        return candidate;
      }
    }
    return findPosition(project, furniture, barriers);
  }

  final areas = rows(p, 'items').where(isLayoutArea).toList();
  if (areas.isEmpty && (scope == '' || scope == layoutOutside)) {
    return place(p, item, others, 0, 0);
  }
  final area = areas.where((a) => a['id'] == scope).firstOrNull;
  if (scope != '' && scope != layoutOutside && area == null) return null;
  if (area != null &&
      (!['rectangle', 'carré'].contains(area['shape']) ||
          number(area['angle']) % 360 != 0 ||
          !obliqueInsideRoom(p, area))) {
    return null;
  }

  final q = clone(p);
  q.remove('layoutSelection');
  final ox = area == null ? 0.0 : number(area['x']);
  final oy = area == null ? 0.0 : number(area['y']);
  if (area != null) {
    _localDoorSpaces(p, q, ox, oy);
    q['room'] = {'width': area['w'], 'height': area['h']};
    q['wallSupport'] = 'Aucun';
  }
  q['items'] = <Json>[
    for (final original in others)
      if (!isLayoutArea(original) || area == null)
        {
          ...clone(original),
          'x': number(original['x']) - ox,
          'y': number(original['y']) - oy,
          if (isLayoutArea(original)) 'zoneExclusion': 'Oui',
        },
  ];
  final result = place(q, clone(item), physicalPlanItems(q), ox, oy);
  if (result == null) return null;
  result['x'] = number(result['x']) + ox;
  result['y'] = number(result['y']) + oy;
  return result;
}

void _localDoorSpaces(Json source, Json local, double x, double y) {
  final spaces = <String, Json>{};
  for (final door in rows(source, 'items').where((v) => v['kind'] == 'door')) {
    final space = doorAccessSpace(source, door);
    if (space != null) {
      spaces[door['id']] = {
        ...space,
        'x': number(space['x']) - x,
        'y': number(space['y']) - y,
      };
    }
  }
  local['_doorSpaces'] = spaces;
}
