part of 'domain.dart';

// Search consecutive seats on a single joined row before splitting a booking
// across unrelated tables. Only consider tables already allowed by allocation.
List<Json> _joinedBookingBlock(
  Json p,
  List<Json> allowed,
  PlanGeometry geo,
  Map<dynamic, int> used,
  int goal,
) {
  if (p['joining'] == 'Aucun' || allowed.length < 2) return [];
  final rank = {for (var i = 0; i < allowed.length; i++) allowed[i]: i};
  final free = {for (final t in allowed) t: geo.capacity(t) - used[t['id']]!};
  final rows = <String, List<Json>>{};
  for (final t in allowed) {
    if (free[t]! <= 0 || t['shape'] != 'rectangle') continue;
    final horizontal = number(t['w']) >= number(t['h']);
    final center = horizontal
        ? number(t['y']) + number(t['h']) / 2
        : number(t['x']) + number(t['w']) / 2;
    (rows['${geo.root(t["id"])}:$horizontal:${center.toStringAsFixed(5)}'] ??=
            [])
        .add(t);
  }
  var best = <Json>[];
  double bestScore = double.infinity;
  for (final line in rows.values) {
    if (line.length < 2) continue;
    final axis = number(line.first['w']) >= number(line.first['h']) ? 'x' : 'y';
    line.sort((a, b) => number(a[axis]).compareTo(number(b[axis])));
    for (var i = 0; i < line.length; i++) {
      var seats = 0, priority = 0;
      for (var j = i; j < line.length; j++) {
        if (j > i && joinedEdges(p, line[j - 1], line[j]) == null) break;
        seats += free[line[j]]!;
        priority += rank[line[j]]!;
        if (seats < goal) continue;
        final count = j - i + 1;
        final score = priority / count + count * 2 + (seats - goal) * .25;
        if (score < bestScore) {
          bestScore = score;
          best = line.sublist(i, j + 1);
          if (used[best.last['id']]! > used[best.first['id']]!) {
            best = best.reversed.toList();
          }
        }
        break;
      }
    }
  }
  return best;
}

// Only report an edge-to-edge distance if the two faces actually overlap
// on the perpendicular axis. Diagonal and rotated pairs keep a general alert.
double? straightTableGap(Json a, Json b) {
  if (number(a['angle']) != 0 ||
      number(b['angle']) != 0 ||
      a['shape'] == 'cercle' ||
      b['shape'] == 'cercle') {
    return null;
  }
  double delta(String x, String w) => max(
    number(a[x]) - number(b[x]) - number(b[w]),
    number(b[x]) - number(a[x]) - number(a[w]),
  );
  final dx = delta('x', 'w'), dy = delta('y', 'h');
  if (dx >= 0 && dy < 0) return dx;
  if (dy >= 0 && dx < 0) return dy;
  return null;
}

// Compare the real edge gap with the same padded rectangles used by the
// collision check. At corners or on oblique edges there is no unique axis.
(double, double)? _barrierDistance(Json p, Json item, Json barrier) {
  final actual = straightTableGap(item, barrier);
  if (actual == null || [item, barrier].any((i) => i['shape'] == 'triangle')) {
    return null;
  }
  final space = doorAccessSpace(p, barrier);
  final body = space == null
      ? barrierComfortBounds(p, item, barrier)
      : item['kind'] == 'table' && furnitureUse(item) == furnitureUses.first
      ? envelope(comfortTable(p, item))
      : item;
  final other = space ?? barrier;
  if (number(other['angle']) % 180 != 0) return null;
  for (final (x, w) in [('x', 'w'), ('y', 'h')]) {
    final first = number(item[x]) + number(item[w]) <= number(barrier[x]);
    if (!first && number(barrier[x]) + number(barrier[w]) > number(item[x])) {
      continue;
    }
    final overlap = first
        ? number(body[x]) + number(body[w]) - number(other[x])
        : number(other[x]) + number(other[w]) - number(body[x]);
    if (overlap > 0) return (actual, actual + overlap);
  }
  return null;
}

Iterable<Json> conflictRegions(
  Json p,
  Json item,
  List<PreparationFinding> findings,
) sync* {
  final ids = findings.expand((f) => f.itemIds).toSet()..remove(item['id']);
  for (final other in rows(p, 'items').where((i) => ids.contains(i['id']))) {
    yield other;
    final door = doorAccessSpace(p, other);
    if (door != null) {
      yield door;
    } else if (other['kind'] == 'table' && item['kind'] == 'table') {
      yield envelope(comfortTable(p, other));
    } else if (barrierComfortConflict(p, item, other)) {
      yield barrierComfortBounds(p, item, other);
    }
  }
  if (item['kind'] == 'table' && !unplacedTable(p, item)) {
    yield envelope(comfortTable(p, item));
  }
}

String? passageDetail(PreparationFinding finding) {
  final gap = finding.measured, required = finding.requiredGap;
  if (gap == null || required == null) return null;
  String metres(double v) => v.toStringAsFixed(2).replaceAll('.', ',');
  final cm = ((required - gap) * 100 - .000001).ceil();
  return 'Écart actuel ${metres(gap)} m · demandé ${metres(required)} m · il manque $cm cm';
}

bool movableForRepair(Json p, Json t) {
  if (!isSeatingFurniture(t) ||
      t['fixed'] == true ||
      t['audienceLayout'] == true ||
      t['parcoursBlock'] != null ||
      number(t['angle']) != 0 ||
      furnitureUse(t) == 'Service' ||
      unplacedTable(p, t) ||
      parcoursActive(p)) {
    return false;
  }
  return true;
}

// Never modify the live plan. Reject a proposal if it adds a new conflict,
// lowers a capacity, breaks a manual assignment or leaves the target unresolved.
Json? proposeCorrection(Json source, List<String> ids, String repair) {
  if (source['planLocked'] == true ||
      source['eventLocked'] == true ||
      ids.isEmpty) {
    return null;
  }
  final previous = preparationFindings(source);
  bool target(PreparationFinding f) =>
      f.repair == repair &&
      f.itemIds.length == ids.length &&
      f.itemIds.every(ids.contains);
  if (!previous.any(target)) return null;
  final current = previous
      .where((f) => !f.ignored)
      .map((f) => jsonEncode([f.itemIds, f.title]))
      .toSet();
  bool improves(Json draft) {
    final next = preparationFindings(draft).where((f) => !f.ignored).toList();
    return !next.any(target) &&
        next.every((f) => current.contains(jsonEncode([f.itemIds, f.title])));
  }

  final p = clone(source);
  final items = rows(p, 'items');
  final selected = items.where((t) => ids.contains(t['id'])).toList();
  if (repair == 'allocation') {
    final groups = rows(p, 'groups');
    final locks = <Json, bool>{};
    for (final g in groups) {
      if (isStandBooking(g) || g['waiting'] == true || g['locked'] == true) {
        continue;
      }
      final linked = groupTablePeople(g).keys.any(ids.contains);
      if (!linked ||
          (g['seats'] as List? ?? []).any(
            (s) => s['fixed'] == true || s['slot'] != null,
          )) {
        locks[g] = g.containsKey('locked');
        g['locked'] = true;
      }
    }
    allocate(
      p,
      eligible: tables(p)
          .where((t) => !unplacedTable(p, t))
          .map((t) => t['id'] as String)
          .toSet(),
    );
    final changes = <String>[];
    for (var i = 0; i < groups.length; i++) {
      final old = rows(source, 'groups')[i], g = groups[i];
      if (locks.containsKey(g) ||
          old['locked'] == true ||
          old['waiting'] == true ||
          isStandBooking(old)) {
        groups[i] = clone(old);
        continue;
      }
      if (jsonEncode(old['alloc']) == jsonEncode(g['alloc'])) continue;
      if (groupTablePeople(g).values.expand((v) => v).length != g['count']) {
        return null;
      }
      changes.add(
        "${g['name']} → ${assignedTables(p, g).map((t) => t['label']).join(', ')}",
      );
    }
    if (changes.isEmpty || !improves(p)) return null;
    return {'project': p, 'description': changes.join('\n')};
  }
  if (repair != 'move' || selected.length != 2) return null;
  final oldGeo = PlanGeometry(source, physicalPlanItems(source));
  final candidates = <(Json, String, double)>[];
  for (final t in selected.where((t) => movableForRepair(p, t))) {
    final b = selected.firstWhere((v) => v != t);
    final envelopeA = isComfortBarrier(b) ? barrierComfortBounds(p, t, b) : t;
    final gap = b['kind'] == 'table' && t['kind'] == 'table'
        ? tablePassageGap(p, t, b, oldGeo)
        : isSeatingFurniture(b)
        ? number(eventComfort(p)['chairGap'], .1)
        : 0.0;
    final obstacle = furnitureAabb(b);
    for (final (axis, extent) in [('x', 'w'), ('y', 'h')]) {
      final delta = number(obstacle[axis]) - number(envelopeA[axis]);
      candidates.add((t, axis, delta - number(envelopeA[extent]) - gap));
      candidates.add((t, axis, delta + number(obstacle[extent]) + gap));
    }
  }
  candidates.sort((a, b) => a.$3.abs().compareTo(b.$3.abs()));
  for (final (t, axis, delta) in candidates) {
    if (delta.abs() < .000001) continue;
    final block = tables(p).where((v) => oldGeo.sameAssembly(t, v)).toList();
    if (block.any((v) => !movableForRepair(p, v)) ||
        selected.every(block.contains)) {
      continue;
    }
    final originals = {for (final v in tables(source)) v['id']: v};
    for (final v in block) {
      v[axis] = number(v[axis]) + delta;
    }
    final sameAreas = block.every(
      (v) => items.where(isLayoutArea).every((z) {
        final old = originals[v['id']]!;
        if (layoutContains(z, old)) return _withinArea(z, v);
        return !overlaps({...z, 'zoneExclusion': 'Oui'}, v);
      }),
    );
    final geo = PlanGeometry(p, physicalPlanItems(p));
    if (sameAreas &&
        block.every(
          (v) =>
              fits(p, v, items, geometry: geo) &&
              geo.capacity(v) >= oldGeo.capacity(originals[v['id']]!),
        ) &&
        !tables(p).any((v) => !block.contains(v) && geo.sameAssembly(t, v)) &&
        improves(p)) {
      final direction = axis == 'x'
          ? (delta > 0 ? 'la droite' : 'la gauche')
          : (delta > 0 ? 'le bas' : 'le haut');
      return {
        'project': p,
        'description':
            "${block.map((v) => v['label']).join(', ')} · déplacer de ${(delta.abs() * 100).toStringAsFixed(1).replaceAll('.', ',')} cm vers $direction.",
      };
    }
    for (final v in block) {
      v[axis] = originals[v['id']]![axis];
    }
  }
  return null;
}

bool _withinArea(Json area, Json item) {
  if (number(area['angle']) != 0 || area['shape'] == 'cercle') return false;
  return number(item['x']) >= number(area['x']) &&
      number(item['y']) >= number(area['y']) &&
      number(item['x']) + number(item['w']) <=
          number(area['x']) + number(area['w']) &&
      number(item['y']) + number(item['h']) <=
          number(area['y']) + number(area['h']);
}
