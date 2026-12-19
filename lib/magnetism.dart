import 'dart:math';

import 'domain.dart';

class SnapGuide {
  final Point<double> start, end;
  const SnapGuide(this.start, this.end);
}

class MagneticSnap {
  final double dx, dy;
  final String? label;
  final List<SnapGuide> guides;
  const MagneticSnap({
    this.dx = 0,
    this.dy = 0,
    this.label,
    this.guides = const [],
  });
  bool get active => label != null;
}

class _Proposal {
  final MagneticSnap snap;
  final int priority;
  const _Proposal(this.snap, this.priority);
  double get distance => sqrt(snap.dx * snap.dx + snap.dy * snap.dy);
}

// Project the nearest edges on each axis independently, including labels and
// images. The guides are visual references, never physical obstacles.
MagneticSnap _edgeSnap(
  Json p,
  Set<String> ids,
  List<Point<double>> points,
  double threshold, {
  bool annotationsOnly = false,
}) {
  double? dx, dy;
  SnapGuide? gx, gy;
  void match(double x, double y, double w, double h) {
    for (final point in points) {
      for (final edge in [x, x + w]) {
        final d = edge - point.x;
        if (d.abs() <= threshold && (dx == null || d.abs() < dx!.abs())) {
          dx = d;
          gx = SnapGuide(
            Point(edge, min(y, point.y)),
            Point(edge, max(y + h, point.y)),
          );
        }
      }
      for (final edge in [y, y + h]) {
        final d = edge - point.y;
        if (d.abs() <= threshold && (dy == null || d.abs() < dy!.abs())) {
          dy = d;
          gy = SnapGuide(
            Point(min(x, point.x), edge),
            Point(max(x + w, point.x), edge),
          );
        }
      }
    }
  }

  if (!annotationsOnly && roomPolygon(p['room']).isEmpty) {
    match(0, 0, number(p['room']['width']), number(p['room']['height']));
  }
  for (final target in rows(p, 'items')) {
    if (ids.contains(target['id']) ||
        (annotationsOnly && !isPlanAnnotation(target))) {
      continue;
    }
    final b = number(target['angle']) == 0 ? target : furnitureAabb(target);
    match(number(b['x']), number(b['y']), number(b['w']), number(b['h']));
  }
  return MagneticSnap(
    dx: dx ?? 0,
    dy: dy ?? 0,
    label: gx == null && gy == null ? null : 'Alignement',
    guides: [?gx, ?gy],
  );
}

/// Snap only the dragged corner. Keep the opposite corner fixed, even for
/// rotated objects and proportional resizes.
MagneticSnap resizePlanObject(
  Json p,
  Json item,
  Json origin,
  double dx,
  double dy,
  bool right,
  bool bottom, {
  required bool magnetic,
  required bool preserveAspect,
  double threshold = .14,
}) {
  if (item['fixed'] == true ||
      !(isPlanAnnotation(item) || canResizePlanObject(item))) {
    return const MagneticSnap();
  }
  final text = item['kind'] == 'text';
  final proportional =
      preserveAspect || text || ['cercle', 'carré'].contains(origin['shape']);
  final corner = "${bottom ? 'bottom' : 'top'}-${right ? 'right' : 'left'}";
  Json? preview(double x, double y) {
    final next = {...origin};
    if (isPlanAnnotation(item)) {
      if (!resizeRotatedBox(
        next,
        origin,
        x,
        y,
        right,
        bottom,
        preserveAspect: proportional,
      )) {
        return null;
      }
      if (text) {
        final size =
            number(origin['fontSize'], 16) *
            number(next['w']) /
            number(origin['w']);
        if (size < 6 || size > 120) return null;
        next['fontSize'] = size;
      }
    } else {
      resizeZone(p, next, origin, x, y, corner, preserveAspect: preserveAspect);
    }
    return next;
  }

  final raw = preview(dx, dy);
  if (raw == null) return const MagneticSnap();
  Point<double> handle(Json t, bool r, bool b) {
    final point = rotatedLocalPoint(
      t,
      Point(r ? number(t['w']) : 0.0, b ? number(t['h']) : 0.0),
    );
    return Point(number(t['x']) + point.x, number(t['y']) + point.y);
  }

  final start = handle(origin, right, bottom);
  final current = handle(raw, right, bottom);
  if (magnetic) {
    final snap = _edgeSnap(p, {item['id']}, [current], threshold);
    if (snap.active) {
      var correction = Point(snap.dx, snap.dy);
      if (proportional) {
        final diagonal = current - handle(origin, !right, !bottom);
        final options = [
          if (diagonal.x.abs() > .000001 &&
              snap.guides.any((g) => g.start.x == g.end.x))
            diagonal * (snap.dx / diagonal.x),
          if (diagonal.y.abs() > .000001 &&
              snap.guides.any((g) => g.start.y == g.end.y))
            diagonal * (snap.dy / diagonal.y),
        ]..sort((a, b) => a.magnitude.compareTo(b.magnitude));
        if (options.isNotEmpty) correction = options.first;
      }
      final target = current + correction;
      final adjusted = preview(target.x - start.x, target.y - start.y);
      if (adjusted != null &&
          correction.magnitude <= threshold * 1.5 &&
          handle(adjusted, right, bottom).distanceTo(target) < .00001) {
        item.addAll(adjusted);
        return MagneticSnap(
          label: snap.label,
          guides: snap.guides
              .where(
                (g) => g.start.x == g.end.x
                    ? (target.x - g.start.x).abs() < .00001
                    : (target.y - g.start.y).abs() < .00001,
              )
              .toList(),
        );
      }
    }
  }
  item.addAll(raw);
  return const MagneticSnap();
}

/// Proposes one rigid translation. Never modifies the project or a fixed object.
MagneticSnap magneticSnap(Json p, Set<String> ids, {double threshold = .14}) {
  final moving = rows(p, 'items').where((i) => ids.contains(i['id'])).toList();
  if (moving.isEmpty || moving.any((i) => i['fixed'] == true)) {
    return const MagneticSnap();
  }
  final visual = moving.every((t) => !isSeatingFurniture(t));
  final projected = _edgeSnap(
    p,
    ids,
    [for (final t in moving) ...furnitureCorners(t)],
    threshold,
    annotationsOnly: !visual,
  );
  final stationary = rows(
    p,
    'items',
  ).where((i) => !ids.contains(i['id']) && !isPlanAnnotation(i)).toList();
  final proposals = <_Proposal>[];
  void propose(
    double dx,
    double dy,
    String label,
    List<SnapGuide> guides, {
    int priority = 2,
  }) {
    if (!dx.isFinite ||
        !dy.isFinite ||
        sqrt(dx * dx + dy * dy) > threshold + .000001) {
      return;
    }
    proposals.add(
      _Proposal(
        MagneticSnap(dx: dx, dy: dy, label: label, guides: guides),
        priority,
      ),
    );
  }

  if (projected.active) {
    proposals.add(_Proposal(projected, visual ? 0 : 3));
  }
  late final geometry = PlanGeometry(p, [...moving, ...stationary]);
  for (final a in moving) {
    final ax = number(a['x']),
        ay = number(a['y']),
        aw = number(a['w']),
        ah = number(a['h']);
    for (final b in stationary) {
      final name = '${b['label'] ?? ''}'.trim();
      final title = name.isEmpty ? objectLabels[b['kind']] ?? 'Table' : name;
      final bx = number(b['x']),
          by = number(b['y']),
          bw = number(b['w']),
          bh = number(b['h']);
      if (number(a['angle']) != 0 || number(b['angle']) != 0) continue;
      final pair = a['kind'] == 'table' && b['kind'] == 'table';
      final passage = pair && sharedTableClearance(p, a, b)
          ? tablePassageGap(p, a, b, geometry)
          : eventTableGap(p);
      for (final junction in pair ? [true, false] : [true]) {
        for (final side in ['left', 'right', 'top', 'bottom']) {
          final opposite = {
            'left': 'right',
            'right': 'left',
            'top': 'bottom',
            'bottom': 'top',
          }[side]!;
          final gap = pair
              ? (junction
                    ? tableJoinDistance(p, b, side, a, opposite)
                    : passage)
              : 0.0;
          final horizontal = side == 'left' || side == 'right';
          final normal = switch (side) {
            'left' => bx - aw - gap - ax,
            'right' => bx + bw + gap - ax,
            'top' => by - ah - gap - ay,
            _ => by + bh + gap - ay,
          };
          if (normal.abs() > threshold) continue;
          final aligned = horizontal
              ? by + (bh - ah) / 2 - ay
              : bx + (bw - aw) / 2 - ax;
          final tangents = pair && junction
              ? [aligned]
              : [
                  0.0,
                  aligned,
                  horizontal ? by - ay : bx - ax,
                  horizontal ? by + bh - ay - ah : bx + bw - ax - aw,
                ];
          for (final tangent in tangents) {
            final dx = horizontal ? normal : tangent,
                dy = horizontal ? tangent : normal;
            if (sqrt(dx * dx + dy * dy) > threshold + .000001) continue;
            final candidate = {...a, 'x': ax + dx, 'y': ay + dy};
            if (pair && junction && joinedEdges(p, candidate, b) == null) {
              continue;
            }
            final overlap = horizontal
                ? min(ay + dy + ah, by + bh) - max(ay + dy, by)
                : min(ax + dx + aw, bx + bw) - max(ax + dx, bx);
            if (overlap <= .000001) continue;
            final line = horizontal
                ? SnapGuide(
                    Point(side == 'left' ? bx : bx + bw, min(ay + dy, by)),
                    Point(
                      side == 'left' ? bx : bx + bw,
                      max(ay + dy + ah, by + bh),
                    ),
                  )
                : SnapGuide(
                    Point(min(ax + dx, bx), side == 'top' ? by : by + bh),
                    Point(
                      max(ax + dx + aw, bx + bw),
                      side == 'top' ? by : by + bh,
                    ),
                  );
            propose(
              dx,
              dy,
              junction ? 'Accroche : $title' : 'Passage : $title',
              [line],
              priority: pair && junction
                  ? 0
                  : tangent == aligned && tangent != 0
                  ? 1
                  : 2,
            );
          }
        }
      }
    }
  }

  final room = p['room'],
      width = number(room['width']),
      height = number(room['height']);
  // Wall clearance only needs contacts involving the furniture being moved.
  final bounds = <String, Json>{};
  Json movingBounds(Json item) => bounds.putIfAbsent(item['id'], () {
    final blocked = wallEdges(p, item);
    if ((p['joining'] ?? 'Aucun') != 'Aucun') {
      for (final other in [...moving, ...stationary]) {
        if (identical(item, other)) continue;
        final contact = joinedEdges(p, item, other);
        if (contact != null) blocked.add(contact.$1);
      }
    }
    return envelope(
      obliqueSeatingView(p, comfortTable(p, item), blocked),
      blocked,
    );
  });
  double clearance(Json item, String edge) {
    if (item['kind'] != 'table' || item['capacity'] == 0) return 0;
    final e = movingBounds(item);
    final pmr = (e['_pmrEdges'] as List? ?? []).contains(edge);
    if (!pmr && item['shape'] != 'cercle' && wallSides(p).contains(edge)) {
      return 0;
    }
    final seat = switch (edge) {
      'left' => number(item['x']) - number(e['x']),
      'top' => number(item['y']) - number(e['y']),
      'right' =>
        number(e['x']) + number(e['w']) - number(item['x']) - number(item['w']),
      _ =>
        number(e['y']) + number(e['h']) - number(item['y']) - number(item['h']),
    };
    return p['comfort'] == null
        ? max(eventTableGap(p) / 2, seat)
        : max(
            eventWallGap(p),
            seat == 0
                ? 0
                : seat +
                      (p['arrangementMode'] == 'Parcours'
                          ? 0
                          : eventCirculation(p, pmr: pmr)),
          );
  }

  final polygon = roomPolygon(room);
  if (polygon.isEmpty) {
    final left = moving
        .map((i) => clearance(i, 'left') - number(i['x']))
        .reduce(max);
    final right = moving
        .map(
          (i) =>
              width - clearance(i, 'right') - number(i['x']) - number(i['w']),
        )
        .reduce(min);
    final top = moving
        .map((i) => clearance(i, 'top') - number(i['y']))
        .reduce(max);
    final bottom = moving
        .map(
          (i) =>
              height - clearance(i, 'bottom') - number(i['y']) - number(i['h']),
        )
        .reduce(min);
    final xs = [
      (left, 'Mur gauche', SnapGuide(Point(0, 0), Point(0, height))),
      (right, 'Mur droit', SnapGuide(Point(width, 0), Point(width, height))),
    ];
    final ys = [
      (top, 'Mur haut', SnapGuide(Point(0, 0), Point(width, 0))),
      (bottom, 'Mur bas', SnapGuide(Point(0, height), Point(width, height))),
    ];
    for (final x in xs) {
      propose(x.$1, 0, 'Accroche : ${x.$2}', [x.$3]);
    }
    for (final y in ys) {
      propose(0, y.$1, 'Accroche : ${y.$2}', [y.$3]);
    }
    for (final x in xs) {
      for (final y in ys) {
        propose(x.$1, y.$1, 'Accroche : ${x.$2} / ${y.$2}', [
          x.$3,
          y.$3,
        ], priority: 1);
      }
    }
  } else {
    var area = 0.0;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i], b = polygon[(i + 1) % polygon.length];
      area += a.x * b.y - b.x * a.y;
    }
    for (var edge = 0; edge < polygon.length; edge++) {
      final a = polygon[edge], b = polygon[(edge + 1) % polygon.length];
      final vx = b.x - a.x, vy = b.y - a.y, length = a.distanceTo(b);
      if (length < .000001) continue;
      final nx = -vy / length * (area >= 0 ? 1 : -1),
          ny = vx / length * (area >= 0 ? 1 : -1);
      var distance = double.infinity, projection = 0.0;
      for (final item in moving) {
        final x = number(item['x']) - clearance(item, 'left'),
            y = number(item['y']) - clearance(item, 'top');
        final r =
            number(item['x']) + number(item['w']) + clearance(item, 'right');
        final bottom =
            number(item['y']) + number(item['h']) + clearance(item, 'bottom');
        for (final point in [
          Point(x, y),
          Point(r, y),
          Point(r, bottom),
          Point(x, bottom),
        ]) {
          final d = (point.x - a.x) * nx + (point.y - a.y) * ny;
          if (d < distance) {
            distance = d;
            projection = ((point.x - a.x) * vx + (point.y - a.y) * vy) / length;
          }
        }
      }
      if (projection >= 0 && projection <= length) {
        propose(-distance * nx, -distance * ny, 'Accroche : paroi', [
          SnapGuide(a, b),
        ]);
      }
    }
  }

  proposals.sort((a, b) {
    final priority = a.priority.compareTo(b.priority);
    return priority == 0 ? a.distance.compareTo(b.distance) : priority;
  });
  for (final proposal in proposals) {
    final shifted = moving
        .map(
          (item) => {
            ...item,
            'x': number(item['x']) + proposal.snap.dx,
            'y': number(item['y']) + proposal.snap.dy,
          },
        )
        .toList();
    final combined = [...stationary, ...shifted];
    final geo = visual ? null : PlanGeometry(p, combined);
    var valid = true;
    for (final item in shifted) {
      if (isSeatingFurniture(item)) {
        if (!fits(p, item, combined, geometry: geo)) {
          valid = false;
          break;
        }
      } else {
        if (number(item['x']) < -.000001 ||
            number(item['y']) < -.000001 ||
            number(item['x']) + number(item['w']) > width + .000001 ||
            number(item['y']) + number(item['h']) > height + .000001 ||
            !polygonFits(item, room) ||
            !isPlanAnnotation(item) &&
                !isLayoutArea(item) &&
                combined.any(
                  (other) =>
                      other['id'] != item['id'] &&
                      !isPlanAnnotation(other) &&
                      !isLayoutArea(other) &&
                      !(other['kind'] == 'zone' && item['kind'] == 'zone') &&
                      overlaps(item, other),
                )) {
          valid = false;
          break;
        }
      }
    }
    if (valid) return proposal.snap;
  }
  return const MagneticSnap();
}
