import 'dart:isolate';
import 'dart:math';

import 'domain.dart';
import 'parcours.dart';
import 'seat_mix.dart';

const goalKinds = ['Tables avec assises', 'Chaises et bancs', 'Stands'];
int goalKind(Json p, Json model) {
  if (['autre', 'chaise enfant', 'emplacement PMR'].contains(model['shape']) ||
      model['usage'] == 'Service') {
    return -1;
  }
  if (['chaise', 'banc'].contains(model['shape'])) return 1;
  return (model['usage'] ??
              (eventAssignmentMode(p) == assignmentModes[1]
                  ? furnitureUses[1]
                  : furnitureUses.first)) ==
          furnitureUses[1]
      ? 2
      : 0;
}

int placedKind(Json item) => furnitureUse(item) == 'Service'
    ? -1
    : furnitureUse(item) == furnitureUses[1]
    ? 2
    : item['kind'] == 'table'
    ? 0
    : 1;

Future<Json> calculateGoals(Json original, List<Json> requests) =>
    Isolate.run(() => planGoals(original, requests));

Json planGoals(Json original, List<Json> requests) {
  if (original['planLocked'] == true || original['eventLocked'] == true) {
    throw const FormatException('Plan verrouillé.');
  }
  var working = clone(original);
  final reports = <Json>[];
  final selected = rows(working, 'items')
      .where(
        (a) => isLayoutArea(a) && requests.any((r) => r['scope'] == a['id']),
      )
      .toList();
  for (var i = 0; i < selected.length; i++) {
    if (selected
        .skip(i + 1)
        .any(
          (b) => overlaps(
            {...selected[i], 'zoneExclusion': 'Oui'},
            {...b, 'zoneExclusion': 'Oui'},
          ),
        )) {
      throw const FormatException(
        'Les zones à traiter ensemble doivent être séparées.',
      );
    }
  }
  // Finite requests reserve stock before maximum-capacity searches.
  for (final r in [
    ...requests.where((r) => r['max'] != true),
    ...requests.where((r) => r['max'] == true),
  ]) {
    final models = rows(working, 'types')
        .where(
          (t) =>
              t['enabled'] == true &&
              goalKind(working, t) == r['kind'] &&
              (r['models'] as List).contains(t['id']),
        )
        .toList();
    if (models.isEmpty) {
      throw FormatException(
        "${r['label']} · Aucun modèle autorisé pour cet usage.",
      );
    }
    final attempts = <List<Json>>[models];
    if (models.length > 1) {
      final sorted = [...models]
        ..sort((a, b) => (_density(b)).compareTo(_density(a)));
      for (final model in sorted.take(4)) {
        attempts.add([model]);
      }
    }
    Json? best;
    for (final choice in attempts) {
      if (best != null && r['max'] != true && best['actual'] == r['goal']) {
        break;
      }
      final trial = _attempt(working, r, models, choice);
      if (r['max'] != true && best != null) {
        final target = r['goal'] as int;
        final was = best['actual'] as int, now = trial['actual'] as int;
        if (was >= target && now != was) {
          if (now >= target && now < was) {
            best = trial;
          }
          continue;
        }
      }
      if (best == null ||
          trial['actual'] > best['actual'] ||
          trial['actual'] == best['actual'] &&
              trial['returned'] < best['returned']) {
        best = trial;
      }
    }
    working = best!.remove('project') as Json;
    reports.add(best);
  }
  validateProject(working);
  return {'project': working, 'reports': reports};
}

double _density(Json m) =>
    max(1, number(m['capacity'])) / (number(m['w']) * number(m['h']));

Json _attempt(Json original, Json req, List<Json> models, List<Json> choice) {
  final p = clone(original);
  final scope = req['scope'] as String,
      kind = req['kind'] as int,
      mode = req['mode'] as String;
  final area = rows(
    p,
    'items',
  ).where((i) => isLayoutArea(i) && i['id'] == scope).firstOrNull;
  if (scope != '' && scope != layoutOutside && area == null) {
    throw const FormatException('Zone introuvable.');
  }
  final room = area ?? p['room'] as Json;
  final target = (req['goal'] as int).clamp(
    0,
    req['metres'] == true ? 1000000 : 10000,
  );
  final maximum = req['max'] == true;
  final ids = models.map((m) => m['id']).toSet();
  final metres = req['metres'] == true && kind == 2;
  int contribution(Json t, PlanGeometry g) => kind == 2
      ? (metres ? (standLength(t) * 100).round() : 1)
      : max(0, g.capacity(t) - (t['blockedSlots'] as List? ?? []).length);
  bool here(Json t) => layoutInScope(p, scope, t) && placedKind(t) == kind;
  final linked = <dynamic>{
    for (final g in rows(p, 'groups')) ...[
      g['reserved'],
      for (final key in ['alloc', 'standAlloc', 'seats'])
        for (final a in (g[key] as List? ?? [])) a['table'],
    ],
  };
  bool keep(Json t) =>
      t['fixed'] == true ||
      linked.contains(t['id']) ||
      t['numberLocked'] == true ||
      (t['blockedSlots'] as List? ?? []).isNotEmpty ||
      adaptedPlaces(t).isNotEmpty ||
      !ids.contains(t['type']) ||
      ['pmr', 'chaise enfant'].contains(t['shape']);
  final geometry = PlanGeometry(p, rows(p, 'items'));
  final existing = tables(p).where(here).toList();
  var required =
      target +
      (kind == 0 && scope == '' && target > 0 ? pendingTableAllowance(p) : 0);
  for (final t in existing.where(keep)) {
    if (!tableOutsideRoom(p, t)) required -= contribution(t, geometry);
  }
  final sizes = <String, int>{}, stock = <String, int>{};
  final free = existing.where((t) => !keep(t)).toList();
  final active = <String>{};
  for (final model in choice) {
    final id = model['id'] as String;
    final probe = newProject('Essai')
      ..['room'] = {'width': 200.0, 'height': 200.0}
      ..['types'] = [model]
      ..['comfort'] = eventComfort(p)
      ..['assignmentMode'] = eventAssignmentMode(p)
      ..['defaultSides'] = eventSeatingSides(p);
    addFurniture(probe, [model], stageForArrangement: true);
    if (tables(probe).isEmpty) continue;
    final piece = tables(probe).single
      ..['x'] = 1.0
      ..['y'] = 1.0;
    final size = contribution(piece, PlanGeometry(probe, [piece]));
    if (size <= 0) continue;
    final left =
        min(model['quantity'] as int, model['limit'] as int) -
        tables(p).where((t) => t['type'] == id && !free.contains(t)).length;
    final bound =
        (number(room['width'] ?? room['w']) *
                number(room['height'] ?? room['h']) /
                (number(piece['w']) *
                    number(piece['h']) *
                    (piece['shape'] == 'cercle' ? pi / 4 : 1)))
            .ceil();
    sizes[id] = size;
    stock[id] = max(0, min(left, bound));
  }
  final counts = maximum ? stock : seatMix(max(0, required), stock, sizes);
  final remove = <String>{};
  final add = <String, int>{};
  for (final model in models) {
    final id = model['id'] as String;
    final current = free.where((t) => t['type'] == id).toList();
    final wanted = counts[id] ?? 0;
    remove.addAll(current.skip(wanted).map((t) => t['id'] as String));
    if (wanted > current.length) add[id] = wanted - current.length;
    if (wanted > 0 ||
        existing.any((t) => t['type'] == id && keep(t) && t['fixed'] != true)) {
      active.add(id);
    }
  }
  if (add.values.fold(0, (a, b) => a + b) > 3000) {
    throw const FormatException(
      'Plus de 3 000 ajouts à calculer. Réduisez le stock autorisé ou travaillez par zone.',
    );
  }
  if (remove.isNotEmpty) clearRoom(p, {'tables'}, furnitureIds: remove);
  final before = rows(p, 'items').map((i) => i['id']).toSet();
  for (final m in choice) {
    final count = add[m['id']] ?? 0;
    if (count > 0) {
      addFurniture(
        p,
        [m],
        requestedCount: count,
        layoutDestination: scope,
        stageForArrangement: true,
      );
    }
  }
  final previous = p['arrangementMode'] ?? 'Standard';
  final saved = layoutSavedSettings(p, {'area': scope});
  final wall = saved['wallSupport'] ?? p['wallSupport'] ?? 'Aucun';
  if (active.isNotEmpty) {
    p['arrangementMode'] = mode;
    if (req['lotoDirection'] != null) p['lotoDirection'] = req['lotoDirection'];
    p['layoutSelection'] = {
      'area': scope,
      'models': active.toList(),
      'previousMode': previous,
      'wallSupport': wall,
    };
    if (mode == 'Scène') {
      p['audienceSettings'] = {
        ...?(saved['audienceSettings'] as Map?),
        'scene': req['scene'],
        'layout': req['style'] ?? audienceLayouts.first,
        'side': req['side'] ?? 'Bas',
        'aisles': req['aisles'] ?? 0,
      };
    } else if (mode == 'Oblique') {
      p['obliqueSettings'] = {
        'reference': '',
        'side': 'Bas',
        'angle': req['angle'] ?? 45,
        'layout': req['style'] ?? obliqueLayouts.first,
        'wall': wall,
      };
    } else if (mode == 'Parcours') {
      p['parcoursSettings'] = {
        'orientation': parcoursOrientations.first,
        'closure': parcoursClosures.first,
        'wallLayout': parcoursWallLayouts.first,
        'circulation': req['style'] ?? 'Ouvert',
        'imposedLoop': req['style'] == 'Fermé',
        'exhibitorGap': eventExhibitorGap(p),
      };
    }
    arrangeSelection(p);
  }
  final excess = tables(p)
      .where((t) => !before.contains(t['id']) && tableOutsideRoom(p, t))
      .map((t) => t['id'] as String)
      .toSet();
  if (excess.isNotEmpty) clearRoom(p, {'tables'}, furnitureIds: excess);
  final finalGeometry = PlanGeometry(p, rows(p, 'items'));
  final installed = tables(p)
      .where((t) => here(t) && !tableOutsideRoom(p, t))
      .toList();
  final actual = installed.fold<int>(
    0,
    (n, t) => n + contribution(t, finalGeometry),
  );
  (area ?? p)['layoutGoal'] = clone(req);
  if (area == null && scope == '' && !maximum) {
    final goal = Map<String, dynamic>.from(p['preparationGoal'] as Map? ?? {});
    final needs = p['planningNeeds'] as List? ?? [];
    final split = needs.contains('tables') && needs.contains('audience');
    if (kind == 2) {
      goal[metres ? 'metres' : 'stands'] = metres ? target / 100 : target;
    } else {
      goal[split && kind == 1 ? 'audience' : 'people'] = target;
      if (!split) p['attendanceTarget'] = target;
    }
    p['preparationGoal'] = goal;
  }
  return {
    'project': p,
    'actual': actual,
    'target': target,
    'maximum': maximum,
    'returned': remove.length,
    'unused': excess.length,
    'pieces': installed.length,
    'label': req['label'],
    'unit': kind == 2 ? (metres ? 'm' : 'stands') : 'places',
  };
}

Json simulateTables(
  Json source,
  double length,
  double width,
  int seats,
  int? target, {
  int? available,
}) {
  if (available != null && available < 1) {
    throw const FormatException("Stock épuisé.");
  }
  if (!length.isFinite ||
      !width.isFinite ||
      width < .3 ||
      length < width ||
      seats < 1 ||
      seats > 100 ||
      (target != null && target < 1)) {
    throw const FormatException(
      'Vérifiez les dimensions, les places et l’objectif.',
    );
  }
  final p = clone(source)..['arrangementMode'] = 'Classique';
  if (target != null) target += pendingTableAllowance(p);
  final room = p['room'] as Json;
  final rw = number(room['width']), rh = number(room['height']);
  final base = rows(p, 'items')
      .where(
        (t) =>
            !isPlanAnnotation(t) &&
            (available != null ||
                !isSeatingFurniture(t) ||
                t['fixed'] == true ||
                furnitureUse(t) == 'Service'),
      )
      .map((t) => isLayoutArea(t) ? {...t, 'zoneExclusion': 'Oui'} : t)
      .toList();
  p['items'] = base;
  final best = <Json>[];
  var total = 0;
  final direction = lotoVertical(p);
  for (final vertical in direction == null ? [false, true] : [direction]) {
    placementProgress?.call(
      'Comparaison des orientations',
      direction == null && vertical ? 1 : 0,
      direction == null ? 2 : 1,
    );
    final w = vertical ? width : length, h = vertical ? length : width;
    final model = <String, dynamic>{
      'kind': 'table',
      'shape': 'rectangle',
      'capacity': seats,
      'w': w,
      'h': h,
      'x': 0.0,
      'y': 0.0,
      'usage': furnitureUses.first,
      'sides': 'Longs côtés',
      'seating': 'Chaises',
      'fixed': false,
    };
    final allowed = tableWallSides(p, model);
    double margin(String edge, bool seated) {
      if (allowed.contains(edge)) return 0;
      if (seated && compactChairWall(p, model)) return chairWallDistance(p);
      return max(
        eventWallGap(p),
        seated && p['comfort'] != null
            ? number(eventComfort(p)['seatDepth']) + eventCirculation(p)
            : 0.0,
      );
    }

    final shared = sharedTableClearance(p, model, model);
    final side = shared
        ? 2 * number(eventComfort(p)['seatDepth']) + sharedFreeSpace(p, false)
        : eventTableGap(p);
    final end = ['Petits côtés', 'Les deux'].contains(p['joining'])
        ? tableJoinDistance(
            p,
            model,
            vertical ? 'bottom' : 'right',
            model,
            vertical ? 'top' : 'left',
          )
        : shared
        ? max(number(p['comfort']['tableGap']), eventCirculation(p))
        : eventTableGap(p);
    final dx = w + (vertical ? side : end), dy = h + (vertical ? end : side);
    if (rw * rh / (dx * dy) > 1200) {
      throw const FormatException(
        'Trop de tables à comparer. Essayez des dimensions plus grandes.',
      );
    }
    for (final right in [false, true]) {
      for (final bottom in [false, true]) {
        final placed = <Json>[];
        final x0 = right
            ? rw - w - margin('right', vertical)
            : margin('left', vertical);
        final y0 = bottom
            ? rh - h - margin('bottom', !vertical)
            : margin('top', !vertical);
        var count = 0;
        outer:
        for (
          var row = 0;
          row * (vertical ? dx : dy) <= (vertical ? rw : rh);
          row++
        ) {
          for (
            var col = 0;
            col * (vertical ? dy : dx) <= (vertical ? rh : rw);
            col++
          ) {
            final x = x0 + (right ? -1 : 1) * dx * (vertical ? row : col);
            final y = y0 + (bottom ? -1 : 1) * dy * (vertical ? col : row);
            if (x < -.000001 ||
                y < -.000001 ||
                x + w > rw + .000001 ||
                y + h > rh + .000001) {
              continue;
            }
            final t = <String, dynamic>{
              ...model,
              'id': 'trial-$row-$col',
              'label': 'T${placed.length + 1}',
              'x': x,
              'y': y,
            };
            final nearby = placed
                .where(
                  (b) =>
                      (number(b['x']) - x).abs() <=
                          w + eventTableGap(p) + side + .01 &&
                      (number(b['y']) - y).abs() <=
                          h + eventTableGap(p) + side + .01,
                )
                .toList();
            final geo = PlanGeometry(p, [...nearby, t]);
            if (!fits(p, t, [...base, ...nearby], geometry: geo)) continue;
            final n = geo.capacity(t);
            if (n <= 0) continue;
            placed.add(t);
            count += n;
            if (placed.length == available) break outer;
            if (target != null && count >= target) break outer;
          }
        }
        final geometry = PlanGeometry(p, [...base, ...placed]);
        count = placed.fold<int>(0, (n, t) => n + geometry.capacity(t));
        if (count > total) {
          best
            ..clear()
            ..addAll(placed);
          total = count;
        }
        if (target != null && total >= target) break;
      }
      if (target != null && total >= target) break;
    }
    if (target != null && total >= target) break;
  }
  if (direction != null && best.isNotEmpty) {
    final items = <Json>[
      for (final t in base) {...t, 'fixed': true},
      ...best,
    ];
    final trial = {...p, 'items': items};
    compactLotoRows(trial, direction);
    final geometry = PlanGeometry(trial, items);
    total = best.fold<int>(0, (n, t) => n + geometry.capacity(t));
  }
  if (eventHasPmr(p)) {
    final current = <Json>[...base, ...best];
    p['items'] = current;
    reconcileMobility(p, {for (final t in best) t['id'] as String});
    final geometry = PlanGeometry(p, current);
    total = best.fold<int>(0, (n, t) => n + geometry.capacity(t));
  }
  return {
    'tables': best,
    'places': total,
    'base': base,
    'room': room,
    'pendingMobility': pendingMobility(p),
  };
}

Future<Json> previewTables(
  Json p,
  double l,
  double w,
  int n,
  int? goal,
  int available,
) => Isolate.run(() => simulateTables(p, l, w, n, goal, available: available));
