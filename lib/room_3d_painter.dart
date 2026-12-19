part of 'room_3d.dart';

class _Camera {
  _Camera(this.scene, Size size, this.yaw, double pitch, this.zoom, Offset pan)
    : c = cos(yaw),
      s = sin(yaw),
      rise = sin(pitch),
      vertical = cos(pitch),
      origin = size.center(Offset.zero) + pan,
      mid = Offset(scene.width / 2, scene.depth / 2) {
    final projectedW = c.abs() * scene.width + s.abs() * scene.depth;
    final projectedH =
        (s.abs() * scene.width + c.abs() * scene.depth) * rise +
        vertical * (scene._doors.isEmpty ? 1.6 : 3.2);
    scale =
        max(
          1.0,
          min(size.width * .9 / projectedW, size.height * .87 / projectedH),
        ) *
        zoom;
  }
  final RoomScene scene;
  final double yaw, c, s, rise, vertical, zoom;
  late final double scale;
  final Offset origin, mid;
  double depth(Offset p) => s * p.dx + c * p.dy;
  Offset project(Offset p, [double z = 0]) {
    final x = p.dx - mid.dx, y = p.dy - mid.dy;
    return origin +
        Offset(
          (x * c - y * s) * scale,
          ((x * s + y * c) * rise - (z - .7) * vertical) * scale,
        );
  }
}

/// Submit the visible faces as a single triangle mesh rather than one draw
/// call per leg. Faces on the far side of each convex solid are culled.
class _Mesh {
  _Mesh(int count) : xy = Float32List(count * 2), colors = Int32List(count);
  final Float32List xy;
  final Int32List colors;
  int n = 0;
  void add(Offset p, int color) {
    xy[2 * n] = p.dx;
    xy[2 * n + 1] = p.dy;
    colors[n++] = color;
  }

  void draw(Canvas canvas) {
    if (n == 0) return;
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(xy, 0, 2 * n),
      colors: Int32List.sublistView(colors, 0, n),
    );
    canvas.drawVertices(mesh, BlendMode.src, Paint()..color = Colors.white);
    mesh.dispose();
    n = 0;
  }
}

// Only compare solids whose projections intersect. A ray from the camera
// first encounters the higher solid or the nearer side of a separating plane.
class _Projected {
  _Projected(this.part, _Camera cam)
    : roof = [for (final p in part.ring) cam.project(p, part.top)],
      drop = Offset(0, (part.top - part.bottom) * cam.scale * cam.vertical),
      depth = cam.depth(part.center) {
    double l = roof.first.dx, r = l, t = roof.first.dy, b = t;
    for (final p in roof) {
      l = min(l, p.dx);
      r = max(r, p.dx);
      t = min(t, p.dy);
      b = max(b, p.dy);
    }
    bounds = Rect.fromLTRB(l, t, r, b + drop.dy);
  }
  final _Solid part;
  final List<Offset> roof;
  final Offset drop;
  final double depth;
  late final Rect bounds;
  final behind = <_Projected>[];
  bool visited = false;
  bool nearer(_Projected other, _Camera cam) {
    final a = part, b = other.part;
    if (a.bottom >= b.top - .008) return true;
    if (b.bottom >= a.top - .008) return false;
    for (final polygon in [a.ring, b.ring]) {
      final center = polygon == a.ring ? a.center : b.center;
      final second = polygon == a.ring ? b : a;
      for (var j = 0; j < min(2, polygon.length); j++) {
        final edge = polygon[j + 1] - polygon[j],
            normal = Offset(-edge.dy, edge.dx);
        double dot(Offset v) => v.dx * normal.dx + v.dy * normal.dy;
        final half = dot(polygon[j] - center).abs();
        final d = dot(second.center - center);
        if (d.abs() < half) continue;
        var extent = 0.0;
        for (final point in second.ring) {
          extent = max(extent, dot(point - second.center).abs());
        }
        if (d.abs() >= half + extent - .00001) {
          final signed = d * cam.depth(normal);
          if (signed.abs() > .000001) {
            return polygon == a.ring ? signed < 0 : signed > 0;
          }
        }
      }
    }
    return depth > other.depth;
  }
}

List<_Projected> _paintOrder(List<_Projected> parts, _Camera cam) {
  parts.sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
  final result = <_Projected>[], active = <_Projected>[];
  for (final item in parts) {
    active.removeWhere((v) => v.bounds.right <= item.bounds.left);
    for (final old in active) {
      if (!old.bounds.overlaps(item.bounds)) continue;
      if (item.nearer(old, cam)) {
        item.behind.add(old);
      } else {
        old.behind.add(item);
      }
    }
    active.add(item);
  }
  // Intersecting real objects can form a cycle, so mark on entry.
  void visit(_Projected p) {
    if (p.visited) return;
    p.visited = true;
    for (final dependency in p.behind) {
      visit(dependency);
    }
    result.add(p);
  }

  for (final p in parts) {
    visit(p);
  }
  return result;
}

class _RoomRenderer extends CustomPainter {
  // Clip in screen space, but orient the pattern in the object's own plane.
  void _styledTop(Canvas canvas, _Solid solid, Path path, Color tint) {
    final o = solid.owner;
    final outline = o.fill == 'Contour seul';
    final stroke = Paint()
      ..color = Color(planOutlineColor(tint.toARGB32()))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (!outline) canvas.drawPath(path, Paint()..color = tint);
    if (o.fill == 'Hachures' || o.fill == 'Hachures croisées') {
      canvas.save();
      canvas.clipPath(path);
      final lines = Path();
      final spacing = max(.09, 9 / cam.scale);
      for (final sign in [1, if (o.fill == 'Hachures croisées') -1]) {
        for (var x = -(o.w + o.h) / 2; x <= (o.w + o.h) / 2; x += spacing) {
          final a = cam.project(
            o.local(x - sign * o.h / 2, -o.h / 2),
            solid.top,
          );
          final b = cam.project(
            o.local(x + sign * o.h / 2, o.h / 2),
            solid.top,
          );
          lines.moveTo(a.dx, a.dy);
          lines.lineTo(b.dx, b.dy);
        }
      }
      canvas.drawPath(
        lines,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x99527567),
      );
      canvas.restore();
    }
    canvas.drawPath(path, stroke);
  }

  _RoomRenderer(this.cam, this.visible, this.selection);
  final _Camera cam;
  final Set<_Layer> visible;
  bool get natural => visible.contains(_Layer.natural);
  bool get showSeats => visible.contains(_Layer.seats);
  bool get showNeeds => visible.contains(_Layer.needs);
  bool get showRoute => visible.contains(_Layer.route);
  final _Object3D? selection;
  final hits = <(_Object3D, Path)>[];
  final labelHits = <(Rect, _Object3D)>[];
  _Object3D? pick(Offset p) {
    for (final (rect, o) in labelHits.reversed) {
      if (rect.contains(p)) return o;
    }
    for (final (o, path) in hits.reversed) {
      if (path.contains(p)) return o;
    }
    return null;
  }

  final _signedPanels = <_Object3D>{};

  void _walls(Canvas canvas) {
    _signedPanels.clear();
    final scene = cam.scene;
    final center = cam.project(cam.mid);
    final height =
        cam.vertical * cam.scale * (scene._doors.isEmpty ? 1.25 : 2.35);

    for (var i = 0; i < scene.floor.length; i++) {
      final a = scene.floor[i], b = scene.floor[(i + 1) % scene.floor.length];
      final u = cam.project(a), v = cam.project(b);
      final delta = b - a, len = delta.distance;
      if (len == 0) continue;
      final direction = delta / len;
      final normal = Offset(-direction.dy, direction.dx);
      final inward = scene.clockwise ? normal : -normal;
      final rear = cam.depth(inward) > .001 && height >= 1;
      final openings = <(double, double)>[];
      for (final door in scene._doors.where((d) => d.wall == i)) {
        final left = cam.project(door.left), right = cam.project(door.right);
        final mid = (left + right) / 2;
        openings.add((
          (door.left - a).distance / len,
          (door.right - a).distance / len,
        ));
        final offset = cam.project(a + inward * .12) - u;
        final threshold = Path()
          ..addPolygon([left, right, right + offset, left + offset], true);
        canvas.drawPath(threshold, Paint()..color = const Color(0xff9b6141));
        final hit = Path()..addPath(threshold, Offset.zero);
        final up = Offset(0, cam.vertical * cam.scale * (rear ? 2.05 : .14));
        if (up.dy > .5) {
          final panel = Path()
            ..addPolygon([left, right, right - up, left - up], true);
          canvas.drawPath(panel, Paint()..color = const Color(0xffc69265));
          canvas.drawPath(
            panel,
            Paint()
              ..color = const Color(0xff724e39)
              ..style = PaintingStyle.stroke
              ..strokeWidth = (cam.scale * .055).clamp(1.0, 6.0),
          );
          hit.addPath(panel, Offset.zero);
          if (rear) {
            if (door.hingeAtStart case final atStart?) {
              final jamb = atStart ? left : right;
              final hinge = Paint()
                ..color = const Color(0xff49382d)
                ..strokeCap = StrokeCap.round
                ..strokeWidth = (cam.scale * .045).clamp(1.0, 4.0);
              for (final z in [.18, .82]) {
                canvas.drawLine(
                  jamb - up * (z - .035),
                  jamb - up * (z + .035),
                  hinge,
                );
              }
            }
            canvas.drawCircle(
              cam.project(door.handle) - up * .48,
              (cam.scale * .038).clamp(1.3, 4.0),
              Paint()..color = const Color(0xffffdf93),
            );
            final top = Offset(0, height);
            canvas.drawPath(
              Path()..addPolygon([
                left - up,
                right - up,
                right - top,
                left - top,
              ], true),
              Paint()..color = const Color(0xffd7e1e4),
            );
            canvas.drawLine(
              left - top,
              right - top,
              Paint()
                ..color = const Color(0xfffafcfa)
                ..strokeWidth = 3,
            );
            if ((right - left).distance > cam.scale * 1.35) {
              canvas.drawLine(
                mid,
                mid - up,
                Paint()
                  ..color = const Color(0xff805735)
                  ..strokeWidth = 1.5,
              );
            }
            if (door.object.sign case final icon?) {
              final size = min(
                40.0,
                min((right.dx - left.dx).abs() * .68, up.dy * .33),
              );
              if (size >= 13) {
                final center = mid - up * .75;
                canvas.drawRRect(
                  RRect.fromRectAndRadius(
                    Rect.fromCenter(center: center, width: size, height: size),
                    Radius.circular(size * .14),
                  ),
                  Paint()..color = const Color(0xff183c45),
                );
                final glyph = TextPainter(
                  text: TextSpan(
                    text: String.fromCharCode(icon.codePoint),
                    style: TextStyle(
                      fontFamily: icon.fontFamily,
                      fontSize: size * .84,
                      height: 1,
                      color: Colors.white,
                    ),
                  ),
                  textDirection: TextDirection.ltr,
                )..layout();
                glyph.paint(
                  canvas,
                  center - Offset(glyph.width, glyph.height) / 2,
                );
                glyph.dispose();
                _signedPanels.add(door.object);
              }
            }
          }
        }
        hits.add((door.object, hit));
      }
      if (!rear) continue;
      for (final door in scene.access) {
        final points = [
          for (final x in [-.5, .5])
            for (final y in [-.5, .5]) door.local(x * door.w, y * door.h) - a,
        ];
        double dot(Offset p, Offset d) => p.dx * d.dx + p.dy * d.dy;
        final distances = points.map((p) => dot(p, inward));
        if (distances.reduce(min) > .12 || distances.reduce(max) < -.12) {
          continue;
        }
        final offsets = points.map((p) => dot(p, direction));
        openings.add((offsets.reduce(min) / len, offsets.reduce(max) / len));
      }
      openings.sort((a, b) => a.$1.compareTo(b.$1));
      double start = 0;
      for (final (from, to) in [...openings, (1.0, 1.0)]) {
        final end = from.clamp(0.0, 1.0);
        if (end > start) {
          final left = Offset.lerp(u, v, start)!,
              right = Offset.lerp(u, v, end)!;
          final up = Offset(0, height);
          final face = Path()
            ..addPolygon([left, right, right - up, left - up], true);
          canvas.drawPath(
            face,
            Paint()
              ..color =
                  (left.dx - center.dx).abs() < (right.dx - center.dx).abs()
                  ? const Color(0xffc7d5da)
                  : const Color(0xffd7e1e4),
          );
          canvas.drawLine(
            left - up,
            right - up,
            Paint()
              ..color = const Color(0xfffafcfa)
              ..strokeWidth = 3,
          );
          canvas.drawLine(
            left,
            right,
            Paint()
              ..color = const Color(0xff91a9af)
              ..strokeWidth = 2,
          );
        }
        start = max(start, to);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scene = cam.scene, view = Offset.zero & size;
    final floor = Path()
      ..addPolygon(scene.floor.map((v) => cam.project(v)).toList(), true);
    canvas.save();
    canvas.clipRect(view);
    canvas.drawShadow(floor, const Color(0xff0a232e), 14, false);
    canvas.drawPath(
      floor,
      Paint()
        ..color = natural ? const Color(0xffefe3d2) : const Color(0xffedf2f2),
    );
    canvas.drawPath(
      floor,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xff899fa6),
    );
    canvas.save();
    canvas.clipPath(floor);
    final line = Paint()
      ..color = natural ? const Color(0x1696603c) : const Color(0x16346773)
      ..strokeWidth = .7;
    final step = cam.scale > 12 ? 1 : 5;
    for (double x = 0; x < scene.width; x += step) {
      canvas.drawLine(
        cam.project(Offset(x, 0)),
        cam.project(Offset(x, scene.depth)),
        line,
      );
    }
    for (double y = 0; y < scene.depth; y += step) {
      canvas.drawLine(
        cam.project(Offset(0, y)),
        cam.project(Offset(scene.width, y)),
        line,
      );
    }
    canvas.restore();
    _walls(canvas);
    final batch = <_Projected>[];
    int count = 0;
    final shadows = Path();
    final shadowPaint = Paint()..color = const Color(0x22365360);

    hits.clear();
    labelHits.clear();
    for (final solid in scene._solids) {
      if (!showSeats && scene._tableSeats.contains(solid)) continue;
      if (solid.detail && cam.scale < 26) continue;
      final bound =
          cam.scale * ((solid.ring.first - solid.center).distance + solid.top);
      if (!view.inflate(bound).contains(cam.project(solid.center))) continue;
      if (solid.owner.kind == 'zone' ? solid.top == 0 : solid.top <= .03) {
        final path = Path()
          ..addPolygon([
            for (final p in solid.ring) cam.project(p, solid.top),
          ], true);
        if (solid.owner.kind == 'zone') {
          _styledTop(canvas, solid, path, solid.color);
          hits.add((solid.owner, path));
          continue;
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = solid.color.withValues(
              alpha: solid.owner.kind == 'info' ? 0.35 : .72,
            ),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = solid.color
            ..strokeWidth = 1.3,
        );
        hits.add((solid.owner, path));
        continue;
      }
      if (solid.owner.baseZ == 0 &&
          solid.top > .32 &&
          solid.top <= .8 &&
          !solid.detail &&
          solid.owner.fill != 'Contour seul') {
        shadows.addPolygon([
          for (final p in solid.ring) cam.project(p + const Offset(.05, .07)),
        ], true);
      }
      final projected = _Projected(solid, cam);
      if (!projected.bounds.overlaps(view)) continue;
      batch.add(projected);
      count += solid.ring.length * 15;
    }
    canvas.drawPath(shadows, shadowPaint);
    if (showRoute) {
      for (final route in scene.routes) {
        if (route.length < 2) continue;
        final path = Path()
          ..addPolygon([
            for (final point in route) cam.project(point, .04),
          ], false);
        canvas.drawPath(
          path,
          Paint()
            ..strokeWidth = 4
            ..color = Colors.white
            ..style = PaintingStyle.stroke,
        );
        canvas.drawPath(
          path,
          Paint()
            ..strokeWidth = 2.2
            ..color = const Color(0xff1477e2)
            ..style = PaintingStyle.stroke,
        );
      }
    }
    final mesh = _Mesh(count);
    final highlight = Path();
    for (final part in _paintOrder(batch, cam)) {
      final solid = part.part,
          o = solid.owner,
          roof = part.roof,
          down = part.drop;
      final conflict = o.conflict && visible.contains(_Layer.conflicts);
      final material = solid.natural == _wood || solid.natural == _chair;
      final occupied = visible.contains(_Layer.occupancy);
      final tint = conflict && solid.color != _steel
          ? _conflict
          : solid.color == _special && showNeeds
          ? _special
          : natural
          ? solid.natural
          : solid.color == _special || (!occupied && material)
          ? _empty
          : solid.color;
      final id = tint.toARGB32();
      final hit = !solid.detail && (solid.top >= .04 || o.kind == 'zone');
      final surface = hit ? Path() : null;
      final outline = o.fill == 'Contour seul';
      final edges = outline ? Path() : null;
      for (var j = 0; j < roof.length; j++) {
        final a = roof[j], b = roof[(j + 1) % roof.length];
        if (a.dx <= b.dx || down.dy < .1) continue;
        if (edges != null) {
          edges.addPolygon([a, b, b + down, a + down], true);
          continue;
        }
        final shadow = (.21 + .18 * (b.dy - a.dy) / max(.001, (a - b).distance))
            .clamp(.10, .43);
        final color = Color.lerp(tint, Colors.black, shadow)!.toARGB32();
        mesh.add(a, color);
        mesh.add(b, color);
        mesh.add(b + down, color);
        mesh.add(b + down, color);
        mesh.add(a + down, color);
        mesh.add(a, color);
        surface?.addPolygon([a, b, b + down, a + down], true);
      }
      if (o.fill != 'Plein') {
        // Flush preceding furniture before drawing a patterned surface so
        // nearer furniture can still obscure the pattern.
        mesh.draw(canvas);
        if (edges != null) {
          canvas.drawPath(
            edges,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = Color(planOutlineColor(tint.toARGB32()))
              ..strokeWidth = 1.2,
          );
        }
        final top = Path()..addPolygon(roof, true);
        _styledTop(canvas, solid, top, tint);
        surface?.addPath(top, Offset.zero);
        if (surface != null) hits.add((o, surface));
        if (o == selection) highlight.addPath(top, Offset.zero);
        continue;
      }
      for (var i = 1; i < roof.length - 1; i++) {
        mesh.add(roof[0], id);
        mesh.add(roof[i], id);
        mesh.add(roof[i + 1], id);
      }
      if (surface != null) {
        if (cam.scale > 24 && (part.bounds.width > 8)) {
          final center = cam.project(solid.center, solid.top);
          final statusEdge =
              natural &&
              occupied &&
              material &&
              !conflict &&
              solid.color != _special;
          final rim = statusEdge
              ? solid.color.toARGB32()
              : Color.lerp(tint, Colors.black, .19)!.toARGB32();
          double inset(Offset point) => min(
            statusEdge ? .3 : .08,
            (statusEdge ? 3.5 : .72) / max(1.0, (center - point).distance),
          );
          for (var i = 0; i < roof.length; i++) {
            final a = roof[i], b = roof[(i + 1) % roof.length];
            final start = a + (center - a) * inset(a);
            final end = b + (center - b) * inset(b);
            mesh.add(a, rim);
            mesh.add(b, rim);
            mesh.add(start, rim);
            mesh.add(b, rim);
            mesh.add(end, rim);
            mesh.add(start, rim);
          }
        }
        surface.addPolygon(roof, true);
        hits.add((o, surface));
        if (o == selection) highlight.addPolygon(roof, true);
      }
    }
    mesh.draw(canvas);
    canvas.drawPath(
      highlight,
      Paint()
        ..color = const Color(0xff1674fb)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3,
    );
    final occupied = <Rect>[];
    void tag(
      _Object3D o,
      Offset pt,
      String text, {
      bool special = false,
      bool small = false,
    }) {
      if (text.isEmpty || !view.contains(pt)) return;
      final icon = _signedPanels.contains(o) ? null : o.sign;
      final painter = TextPainter(
        text: TextSpan(
          children: [
            if (icon != null)
              TextSpan(
                text: String.fromCharCode(icon.codePoint),
                style: TextStyle(
                  fontFamily: icon.fontFamily,
                  fontWeight: FontWeight.normal,
                  fontSize: 15,
                ),
              ),
            TextSpan(text: icon == null ? text : '  $text'),
          ],
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: small ? 10 : 12,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: small ? 90 : 175);
      final r = Rect.fromCenter(
        center: pt,
        width: painter.width + 12,
        height: painter.height + 6,
      );
      if (!occupied.any((b) => b.overlaps(r)) &&
          view.contains(r.topLeft) &&
          view.contains(r.bottomRight)) {
        occupied.add(r.inflate(1));
        labelHits.add((r, o));
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(5)),
          Paint()
            ..color = special
                ? const Color(0xff7144aa)
                : o == selection
                ? const Color(0xff145fbd)
                : const Color(0xe3223841),
        );
        painter.paint(canvas, r.topLeft + const Offset(6, 3));
      }
      painter.dispose();
    }

    {
      for (final o in [
        ?selection,
        ...scene.objects.where((o) => o != selection),
      ]) {
        final spot = cam.project(o.center, o.topZ + .12);
        final need = showNeeds && o.special;
        if (!view.inflate(180).contains(spot)) continue;
        {
          final named = cam.zoom >= 1.65 || cam.scale >= 115;
          final title =
              (!o.furniture || visible.contains(_Layer.numbers)) &&
                  (o == selection || cam.scale > 34 || o.kind != 'chair')
              ? o.label
              : '';
          final text = [
            if (need && title.isEmpty) '!',
            if (title.isNotEmpty) title,
            if (visible.contains(_Layer.groups) && named && o.names.isNotEmpty)
              o.names.join(' · '),
          ].join(' ');
          if (cam.scale > 23 || o.kind != 'table' || need || selection == o) {
            tag(o, spot, text, special: need);
          }
        }
        if (cam.scale >= 145 && (showSeats || o.kind != 'table')) {
          for (final person in o.tags) {
            final name =
                visible.contains(_Layer.people) && person.text.isNotEmpty
                ? person.text
                : visible.contains(_Layer.groups)
                ? person.group
                : '';
            if (name.isNotEmpty || showNeeds && person.special) {
              tag(
                o,
                cam.project(person.point, o.baseZ + .87),
                name.isEmpty ? '!' : name,
                special: showNeeds && person.special,
                small: true,
              );
            }
          }
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoomRenderer old) => true;
}
