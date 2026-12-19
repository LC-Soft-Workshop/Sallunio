part of 'domain.dart';

const obliqueLayouts = [
  'Éventail à trois blocs',
  'Deux blocs en miroir',
  'Inclinaison uniforme',
];

bool obliqueAngle(Json t) =>
    t['kind'] == 'table' && (number(t['angle']) % 360).abs() > .00001;

Json furnitureAabb(Json t) {
  final corners = furnitureCorners(t);
  final x = corners.map((p) => p.x).reduce(min);
  final y = corners.map((p) => p.y).reduce(min);
  return {
    'x': x,
    'y': y,
    'w': corners.map((p) => p.x).reduce(max) - x,
    'h': corners.map((p) => p.y).reduce(max) - y,
  };
}

bool obliqueInsideRoom(Json p, Json shape, {double margin = 0}) {
  final room = p['room'] as Json;
  final polygon = roomPolygon(room);
  final boundary = p['_layoutBounds'] as Map?;
  final left = number(boundary?['x']), top = number(boundary?['y']);
  final right = boundary == null
      ? number(room['width'])
      : left + number(boundary['w']);
  final bottom = boundary == null
      ? number(room['height'])
      : top + number(boundary['h']);
  return furnitureCorners(shape).every(
        (v) =>
            v.x >= left + margin - .000001 &&
            v.y >= top + margin - .000001 &&
            v.x <= right - margin + .000001 &&
            v.y <= bottom - margin + .000001,
      ) &&
      (polygon.isEmpty || polygonFits(furnitureAabb(shape), room));
}

Json obliqueSeatRectangle(Json t, Point<double> point, int slot) {
  final adapted = adaptedPlaces(t).where((s) => s['slot'] == slot).firstOrNull;
  final depth = number(adapted?['depth'], number(t['_seatDepth'], .55));
  final width = number(adapted?['width'], number(t['_seatWidth'], .6));
  final w = number(t['w']), h = number(t['h']);
  final vertical = point.x < 0 || point.x > w;
  final local = vertical
      ? Point(point.x < 0 ? -depth / 2 : w + depth / 2, point.y)
      : Point(point.x, point.y < 0 ? -depth / 2 : h + depth / 2);
  final center = rotatedLocalPoint(t, local);
  final sw = vertical ? depth : width, sh = vertical ? width : depth;
  return {
    if (adapted != null) '_pmrSeat': true,
    'x': number(t['x']) + center.x - sw / 2,
    'y': number(t['y']) + center.y - sh / 2,
    'w': sw,
    'h': sh,
    'angle': number(t['angle']),
  };
}

/// Runtime-only view: no cached room geometry or seat loss is saved on the item.
Json obliqueSeatingView(Json p, Json t, Set<String> blocked) {
  p = layoutContext(p, t);
  if (!obliqueAngle(t) || furnitureUse(t) != furnitureUses.first) return t;
  var count = ordinaryCapacity(t, blocked);
  if (p['comfort'] != null) count = min(count, comfortableCapacity(t));
  count -= t['_requiredSeatLoss'] as int? ?? _seatLoss(t, blocked: blocked);
  final points = placeLabelPositions(t, max(0, count), blocked);
  final kept = <Point<double>>[];
  for (var i = 0; i < points.length; i++) {
    if (obliqueInsideRoom(p, obliqueSeatRectangle(t, points[i], i))) {
      kept.add(points[i]);
    }
  }
  return {
    ...t,
    '_obliqueSeatPositions': kept,
    '_obliqueSeatLoss': points.length - kept.length,
  };
}

List<Json> obliqueOccupiedShapes(
  Json p,
  Json t, [
  Set<String> blocked = const {},
]) {
  if (t['kind'] != 'table' || furnitureUse(t) != furnitureUses.first) {
    return [t];
  }
  final view = obliqueSeatingView(p, comfortTable(p, t, blocked), blocked);
  final points =
      view['_obliqueSeatPositions'] as List<Point<double>>? ??
      placeLabelPositions(
        view,
        max(
          0,
          (p['comfort'] == null
                  ? t['capacity'] as int
                  : min(t['capacity'] as int, comfortableCapacity(view))) -
              _seatLoss(view),
        ),
        blocked,
      );
  return [
    t,
    for (var i = 0; i < points.length; i++)
      obliqueSeatRectangle(view, points[i], i),
  ];
}

double obliquePairGap(Json p, Json a, Json b) => sharedTableClearance(p, a, b)
    ? sharedFreeSpace(p, false)
    : furnitureUse(a) == furnitureUses[1] && furnitureUse(b) == furnitureUses[1]
    ? max(
        max(tableCirculation(p, a), tableCirculation(p, b)),
        eventExhibitorGap(p),
      )
    : eventTableGap(p);

Set<String> obliqueWallSupports(Json p, Json t) {
  final r = number(t['angle']) * pi / 180;
  final stands = furnitureUse(t) == furnitureUses[1];
  return wallSides(p).where((wall) {
    final nx = wall == 'left'
        ? -1.0
        : wall == 'right'
        ? 1.0
        : 0.0;
    final ny = wall == 'top'
        ? -1.0
        : wall == 'bottom'
        ? 1.0
        : 0.0;
    final x = nx * cos(r) + ny * sin(r), y = -nx * sin(r) + ny * cos(r);
    final edge = x.abs() > .99999
        ? (x < 0 ? 'left' : 'right')
        : y.abs() > .99999
        ? (y < 0 ? 'top' : 'bottom')
        : null;
    if (stands) {
      if (edge == null) return false;
      return number(t['w']) >= number(t['h'])
          ? ['left', 'right'].contains(edge)
          : ['top', 'bottom'].contains(edge);
    }
    return edge == null || !seatedEdges(t).containsKey(edge);
  }).toSet();
}

double obliqueWallGap(Json p, Json t) => furnitureUse(t) == furnitureUses[1]
    ? max(
        number(eventComfort(p)['parcoursWallGap']),
        max(eventCirculation(p), eventExhibitorGap(p) / 2),
      )
    : eventWallGap(p);

bool obliqueTableFits(Json p, Json t, List<Json> others) {
  others = others.where((o) => o['unplacedByArrangement'] != true).toList();
  if (others.any((o) => barrierComfortConflict(p, t, o))) return false;
  if (!obliqueInsideRoom(p, t)) return false;
  if (others.any((o) => o['id'] != t['id'] && rotatedOverlap(t, o))) {
    return false;
  }
  final allowed = obliqueWallSupports(p, t), room = p['room'];
  final b = furnitureAabb(t), wall = obliqueWallGap(p, t);
  if ((!allowed.contains('left') && number(b['x']) < wall - .000001) ||
      (!allowed.contains('top') && number(b['y']) < wall - .000001) ||
      (!allowed.contains('right') &&
          number(b['x']) + number(b['w']) >
              number(room['width']) - wall + .000001) ||
      (!allowed.contains('bottom') &&
          number(b['y']) + number(b['h']) >
              number(room['height']) - wall + .000001)) {
    return false;
  }
  final view = obliqueSeatingView(p, comfortTable(p, t), {});
  // A wall can remove a seat only when wall support was explicitly allowed.
  if (number(view['_obliqueSeatLoss']) > 0) {
    final raw = comfortTable(p, t);
    final full = placeLabelPositions(
      raw,
      p['comfort'] == null
          ? t['capacity'] as int
          : min(t['capacity'] as int, comfortableCapacity(raw)),
      {},
    );
    for (var i = 0; i < full.length; i++) {
      final seat = obliqueSeatRectangle(raw, full[i], i);
      if (roomPolygon(room).isNotEmpty &&
          !obliqueInsideRoom(p, seat) &&
          p['wallSupport'] != 'Tous les murs') {
        return false;
      }
      final sb = furnitureAabb(seat);
      if ((number(sb['x']) < 0 && !allowed.contains('left')) ||
          (number(sb['y']) < 0 && !allowed.contains('top')) ||
          (number(sb['x']) + number(sb['w']) > number(room['width']) &&
              !allowed.contains('right')) ||
          (number(sb['y']) + number(sb['h']) > number(room['height']) &&
              !allowed.contains('bottom'))) {
        return false;
      }
    }
  }
  final shapes = obliqueOccupiedShapes(p, t);
  final gap = eventCirculation(p);
  final pmrGap = number(eventComfort(p)['pmrAisleWidth']);
  for (final seat in shapes.skip(1)) {
    final gap = seat['_pmrSeat'] == true ? pmrGap : eventCirculation(p);
    final b = furnitureAabb(seat);
    if ((!allowed.contains('left') && number(b['x']) < gap - .000001) ||
        (!allowed.contains('top') && number(b['y']) < gap - .000001) ||
        (!allowed.contains('right') &&
            number(b['x']) + number(b['w']) >
                number(room['width']) - gap + .000001) ||
        (!allowed.contains('bottom') &&
            number(b['y']) + number(b['h']) >
                number(room['height']) - gap + .000001)) {
      return false;
    }
  }
  final geometry = p['joining'] != null && p['joining'] != 'Aucun'
      ? PlanGeometry(p, [t, ...others.where((o) => o['id'] != t['id'])])
      : null;
  for (final other in others.where((o) => o['id'] != t['id'])) {
    // Barrier clearance (including its permitted contact edges) was checked
    // above. Do not reintroduce seats on a side reserved for a junction.
    if (isComfortBarrier(other)) continue;
    final contact = joinedEdges(p, t, other);
    if (contact != null || geometry?.internalContact(t, other) == true) {
      // A configured junction is not an aisle. Only its contacting edges lose seats.
      final left = obliqueOccupiedShapes(
        p,
        t,
        geometry?.blocked[t['id']] ?? {contact!.$1},
      );
      final right = obliqueOccupiedShapes(
        p,
        other,
        geometry?.blocked[other['id']] ?? {contact!.$2},
      );
      if (left.any((a) => right.any((b) => rotatedOverlap(a, b, 0)))) {
        return false;
      }
      continue;
    }
    if (other['kind'] == 'table' &&
        (rotatedOverlap(t, other, obliquePairGap(p, t, other)) ||
            rotatedOverlap(other, t, obliquePairGap(p, t, other)))) {
      return false;
    }
    final occupied = obliqueOccupiedShapes(p, other);
    final shared = sharedTableClearance(p, t, other);
    for (final a in shapes) {
      for (final b in occupied) {
        final clearance = !isSeatingFurniture(other)
            ? 0.0
            : shared
            ? sharedFreeSpace(p, a['_pmrSeat'] == true || b['_pmrSeat'] == true)
            : a['_pmrSeat'] == true || b['_pmrSeat'] == true
            ? pmrGap
            : gap;
        if (rotatedOverlap(a, b, clearance) ||
            rotatedOverlap(b, a, clearance)) {
          return false;
        }
      }
    }
  }
  return true;
}

void validateObliqueSettings(Json p, Json s) {
  if (!obliqueLayouts.contains(s['layout']) ||
      !seatingSideNames.contains(s['side']) ||
      !number(s['angle'], -1).isFinite ||
      number(s['angle']) < 0 ||
      number(s['angle']) > 75 ||
      !wallModes.contains(s['wall']) ||
      (s['reference'] != '' &&
          !rows(
            p,
            'items',
          ).any((i) => i['id'] == s['reference'] && i['kind'] == 'zone'))) {
    throw const FormatException('Réglages de disposition oblique invalides.');
  }
}

int arrangeObliqueTables(Json p, Json settings) {
  validateObliqueSettings(p, settings);
  clearParcoursLayout(p);
  final targets =
      tables(p)
          .where(
            (t) =>
                t['kind'] == 'table' &&
                t['fixed'] != true &&
                furnitureUse(t) != 'Service',
          )
          .toList()
        ..sort(compareFurnitureNumbers);
  if (targets.isEmpty) {
    throw const FormatException('Aucune table déplaçable à disposer.');
  }
  p['wallSupport'] = settings['wall'];
  final room = p['room'], comfort = eventComfort(p);
  final width = number(room['width']), height = number(room['height']);
  final side = settings['side'];
  final base = switch (side) {
    'Haut' => 180.0,
    'Droite' => -90.0,
    'Gauche' => 90.0,
    _ => 0.0,
  };
  final radians = base * pi / 180, c = cos(radians), s = sin(radians);
  final reference = rows(
    p,
    'items',
  ).where((i) => i['id'] == settings['reference']).firstOrNull;
  final origin = reference == null
      ? Point(width / 2, height / 2)
      : Point(
          number(reference['x']) + number(reference['w']) / 2,
          number(reference['y']) + number(reference['h']) / 2,
        );
  Point<double> local(Point<double> v) => Point(
    (v.x - origin.x) * c + (v.y - origin.y) * s,
    -(v.x - origin.x) * s + (v.y - origin.y) * c,
  );
  final roomPoints = [
    Point(0.0, 0.0),
    Point(width, 0.0),
    Point(width, height),
    Point(0.0, height),
  ].map(local).toList();
  final roomMinU = roomPoints.map((v) => v.x).reduce(min),
      roomMaxU = roomPoints.map((v) => v.x).reduce(max);
  // With a reference, the mirror axis passes through that zone, not the room.
  final halfU = min(-roomMinU, roomMaxU);
  final minU = reference == null ? roomMinU : -halfU,
      maxU = reference == null ? roomMaxU : halfU;
  final minV = roomPoints.map((v) => v.y).reduce(min),
      maxV = roomPoints.map((v) => v.y).reduce(max);
  final count = settings['layout'] == obliqueLayouts[0]
      ? 3
      : settings['layout'] == obliqueLayouts[1]
      ? 2
      : 1;
  final aisle = eventCirculation(p), wall = eventWallGap(p);
  final strip = (maxU - minU - 2 * wall - (count - 1) * aisle) / count;
  final front = reference == null
      ? minV
      : furnitureCorners(reference).map(local).map((v) => v.y).reduce(max) +
            number(comfort['sceneGap'], 1.5);
  final occupied = physicalPlanItems(p)
      .where((i) => !targets.contains(i))
      .toList();
  final warnings = <String>[];
  var outside = 0;
  final standsOnly = targets.every((t) => furnitureUse(t) == furnitureUses[1]);
  final maxW = targets.map((t) => number(t['w'])).reduce(min);
  final maxH = targets
      .map((t) => number(t['h']))
      .reduce(standsOnly ? max : min);
  final reserve = targets.any((t) => furnitureUse(t) == furnitureUses.first)
      ? targets
            .expand(adaptedPlaces)
            .fold<double>(
              number(comfort['seatDepth'], .55),
              (v, a) => max(v, number(a['depth'], 1.3)),
            )
      : number(comfort['exhibitorGap'], 1.2) / 2;
  final joinShort = ['Petits côtés', 'Les deux'].contains(p['joining']);
  final joinLong = ['Grands côtés', 'Les deux'].contains(p['joining']);
  final junction = targets.fold<double>(
    0,
    (gap, t) => max(gap, number(tableJoinSettings(p, t)['joinGap'])),
  );
  final rowGap = targets.every((t) => sharedTableClearance(p, t, t))
      ? sharedFreeSpace(p, false)
      : aisle;
  final stepU = maxW + (joinShort ? junction : 2 * reserve + rowGap);
  final stepV = maxH + (joinLong ? junction : 2 * reserve + rowGap);
  final candidates = <Json>[];
  final placedSlots = <String, Json>{};
  if (strip > 0) {
    for (var block = 0; block < count; block++) {
      final angle = count == 1
          ? number(settings['angle'])
          : block == 0
          ? number(settings['angle'])
          : block == count - 1
          ? -number(settings['angle'])
          : 0.0;
      final r = angle * pi / 180, ca = cos(r), sa = sin(r);
      final lo = minU + wall + block * (strip + aisle), hi = lo + strip;
      if (standsOnly) {
        // Scan complete parallel rows in the block's own coordinates. Mixed table
        // lengths are filled by exact junction candidates rather than a small-table grid.
        final corners = [
          Point(lo, max(front, minV + obliqueWallGap(p, targets.first))),
          Point(hi, max(front, minV + obliqueWallGap(p, targets.first))),
          Point(hi, maxV),
          Point(lo, maxV),
        ];
        final along = corners.map((p) => p.x * ca + p.y * sa).toList();
        final normal = corners.map((p) => -p.x * sa + p.y * ca).toList();
        final rowGap = max(aisle, eventExhibitorGap(p));
        final start = normal.reduce(min) + maxH / 2;
        final rows = min(
          160,
          ((normal.reduce(max) - start) / (maxH + rowGap)).ceil() + 1,
        );
        for (var row = 0; row < rows; row++) {
          final n = start + row * (maxH + rowGap);
          for (var q = along.reduce(min); q <= along.reduce(max); q += .15) {
            final u = q * ca - n * sa, v = q * sa + n * ca;
            if (u >= lo && u <= hi && v >= front && v <= maxV) {
              candidates.add({
                'u': u,
                'v': v,
                'lo': lo,
                'hi': hi,
                'angle': angle,
                'row': row,
              });
            }
          }
        }
        continue;
      }
      final center = reference == null
          ? (lo + hi) / 2
          : (count == 3 && block == 1 ? 0.0 : (lo + hi) / 2);
      final rowsCount = min(
        160,
        ((maxV - front) / max(.1, stepV * ca)).ceil() + 2,
      );
      final cols = min(
        80,
        ((maxU - minU + maxV - minV) / max(.1, stepU)).ceil() + 2,
      );
      for (var row = 0; row < rowsCount; row++) {
        for (var col = -cols; col <= cols; col++) {
          final u = center + col * stepU * ca - row * stepV * sa;
          final v =
              front +
              maxW * sa.abs() / 2 +
              maxH * ca / 2 +
              reserve +
              row * stepV * ca +
              col * stepU * sa;
          if (u >= lo - maxW && u <= hi + maxW && v >= front && v <= maxV) {
            candidates.add({
              'u': u,
              'v': v,
              'lo': lo,
              'hi': hi,
              'angle': angle,
            });
          }
        }
      }
    }
  }
  candidates.sort((a, b) {
    final d = number(a[standsOnly ? 'row' : 'v'])
        .compareTo(number(b[standsOnly ? 'row' : 'v']));
    return d != 0 ? d : number(a['u']).compareTo(number(b['u']));
  });
  var processedTables=0;
  for (final t in targets) {
    placementProgress?.call('Placement en oblique',processedTables++,targets.length);
    var found = false;
    final available = <Json>[...candidates];
    if (p['joining'] != null && p['joining'] != 'Aucun') {
      for (final neighbor in occupied.where(
        (o) => placedSlots.containsKey(o['id']),
      )) {
        final slot = placedSlots[neighbor['id']]!;
        final nr = number(neighbor['angle']) * pi / 180;
        for (final position in tableJoinPositions(p, t, {
          ...neighbor,
          'x': 0.0,
          'y': 0.0,
        })) {
          final dx =
              position.$1 + number(t['w']) / 2 - number(neighbor['w']) / 2;
          final dy =
              position.$2 + number(t['h']) / 2 - number(neighbor['h']) / 2;
          if (standsOnly && joinShort && dy.abs() > .00001) {
            continue;
          }
          final center = local(
            Point(
              number(neighbor['x']) +
                  number(neighbor['w']) / 2 +
                  dx * cos(nr) -
                  dy * sin(nr),
              number(neighbor['y']) +
                  number(neighbor['h']) / 2 +
                  dx * sin(nr) +
                  dy * cos(nr),
            ),
          );
          available.add({
            ...slot,
            'u': center.x,
            'v': center.y,
            'junction': true,
          });
        }
      }
      available.sort((a, b) {
        final d = number(a[standsOnly ? 'row' : 'v'])
            .compareTo(number(b[standsOnly ? 'row' : 'v']));
        if (d != 0) return d;
        final junctionOrder =
            (b['junction'] == true ? 1 : 0) - (a['junction'] == true ? 1 : 0);
        if (junctionOrder != 0) return junctionOrder;
        return number(a['u']).compareTo(number(b['u']));
      });
    }
    if (['rectangle', 'carré'].contains(t['shape'])) {
      for (final slot in available) {
        final u = number(slot['u']), v = number(slot['v']);
        final proposal = {
          ...t,
          'x': origin.x + u * c - v * s - number(t['w']) / 2,
          'y': origin.y + u * s + v * c - number(t['h']) / 2,
          'angle': base + number(slot['angle']),
        };
        if (!standsOnly && slot['junction'] != true) {
          final allowed = wallSides(p), bounds = furnitureAabb(proposal);
          // Snap only onto explicitly permitted walls, using the rotated outline.
          if (allowed.contains('left') &&
              number(bounds['x']).abs() < wall + reserve) {
            proposal['x'] = number(proposal['x']) - number(bounds['x']);
          } else if (allowed.contains('right') &&
              (number(bounds['x']) + number(bounds['w']) - width).abs() <
                  wall + reserve) {
            proposal['x'] =
                number(proposal['x']) +
                width -
                number(bounds['x']) -
                number(bounds['w']);
          }
          final by = furnitureAabb(proposal);
          if (allowed.contains('top') &&
              number(by['y']).abs() < wall + reserve) {
            proposal['y'] = number(proposal['y']) - number(by['y']);
          } else if (allowed.contains('bottom') &&
              (number(by['y']) + number(by['h']) - height).abs() <
                  wall + reserve) {
            proposal['y'] =
                number(proposal['y']) +
                height -
                number(by['y']) -
                number(by['h']);
          }
        }
        final localOutline = obliqueOccupiedShapes(
          p,
          proposal,
        ).expand(furnitureCorners).map(local).toList();
        final cross = localOutline.map((v) => v.x).toList();
        if (reference != null &&
            localOutline.map((v) => v.y).reduce(min) < front - .000001) {
          continue;
        }
        final lo = number(slot['lo']), hi = number(slot['hi']);
        final onOuterLeft = lo <= minU + wall + .00001,
            onOuterRight = hi >= maxU - wall - .00001;
        if (cross.reduce(min) < (onOuterLeft ? minU : lo) - .000001 ||
            cross.reduce(max) > (onOuterRight ? maxU : hi) + .000001) {
          continue;
        }
        if (!obliqueTableFits(p, proposal, occupied)) continue;
        t.addAll(proposal);
        t.remove('unplacedByArrangement');
        t.remove('audienceLayout');
        t['obliqueLayout'] = true;
        t.remove('obliqueUnplacedReason');
        occupied.add(t);
        placedSlots[t['id']] = slot;
        found = true;
        break;
      }
    }
    if (!found) {
      final length = max(number(t['w']), number(t['h']));
      warnings.add(
        '${t['label']} : ${number(t['w']).toStringAsFixed(2)} × ${number(t['h']).toStringAsFixed(2)} m — '
        '${length > strip ? 'table trop longue pour ce bloc' : 'espace insuffisant pour la table, les assises et les allées'} dans ${settings['layout']}.',
      );
      t['obliqueUnplacedReason'] = warnings.last;
      t['obliqueLayout'] = true;
      t.addAll({
        'x':
            width +
            aisle +
            (outside % 4) *
                (targets.map((t) => number(t['w'])).reduce(max) + .5),
        'y':
            (outside ~/ 4) *
            (targets.map((t) => number(t['h'])).reduce(max) + 1),
        'angle': 0.0,
        'unplacedByArrangement': true,
      });
      outside++;
    }
  }
  p['obliqueSettings'] = {...settings};
  p['obliqueWarnings'] = warnings;
  return outside;
}
