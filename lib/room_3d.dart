import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'domain.dart';
import 'door_signs.dart';
import 'parcours.dart';

part 'room_3d_painter.dart';

const _empty = Color(0xffc7d4d7),
    _partial = Color(0xffffb557),
    _full = Color(0xff46c59d),
    _conflict = Color(0xffef6461),
    _special = Color(0xffa285e9);
const _wood = Color(0xffdeb789),
    _steel = Color(0xff485c68),
    _chair = Color(0xff407785);

/// A prism in metres. The footprint is computed just once, independently of the camera.
class _Solid {
  _Solid(
    this.owner,
    this.center,
    this.bottom,
    this.top,
    this.ring,
    this.color,
    this.natural,
    this.detail,
  );
  final _Object3D owner;
  final Offset center;
  final double bottom, top;
  final List<Offset> ring;
  final Color color, natural;
  final bool detail;
}

class _Tag {
  _Tag(this.point, this.text, this.group, this.special);
  final Offset point;
  final String text, group;
  final bool special;
}

class _Object3D {
  _Object3D(Json t)
    : id = t['id'],
      kind = t['kind'],
      sign = doorIcon(t),
      round = t['shape'] == 'cercle',
      fill = planFill(t),
      triangle = hasPlanStyle(t) && t['shape'] == 'triangle',
      label = furnitureShortLabel(t),
      w = number(t['w']),
      h = number(t['h']),
      angle = number(t['angle']) * pi / 180,
      center = Offset(
        number(t['x']) + number(t['w']) / 2,
        number(t['y']) + number(t['h']) / 2,
      );
  final String id, kind, label, fill;
  final IconData? sign;
  double baseZ = 0;
  double get midZ => baseZ + height / 2;
  double get topZ => baseZ + height;

  bool covers(Offset point) {
    final delta = point - center;
    final local = _turn(delta.dx, delta.dy, -angle);
    final x = local.dx * 2 / w, y = local.dy * 2 / h;
    if (x.abs() > 1 || y.abs() > 1) return false;
    if (triangle) return x.abs() <= (1 + y) / 2;
    return !round || x * x + y * y <= 1;
  }

  late final bool round;
  final bool triangle;
  final double w, h, angle;
  final Offset center;
  final names = <String>{}, tags = <_Tag>[];
  String status = '';
  final needs = <String>{};
  bool special = false, conflict = false;
  bool get furniture =>
      const {'table', 'bench', 'chair', 'pmr', 'other'}.contains(kind);
  String get genericName => switch (kind) {
    'table' => 'Table',
    'bench' => 'Banc',
    'chair' => 'Chaise',
    'pmr' => 'Emplacement',
    'other' => 'Mobilier',
    _ => label,
  };
  Iterable<String> get participants =>
      tags.map((tag) => tag.text).where((name) => name.isNotEmpty);
  double height = .76;
  Offset local(double x, double y) => center + _turn(x, y, angle);
}

Offset _turn(double x, double y, double angle) =>
    Offset(x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle));

/// Find the closest point on the perimeter, taking the width of the door
/// into account so that the frame cannot extend beyond a corner.
class _Door {
  _Door(this.object, this.wall, this.left, this.right, this.hingeAtStart);
  final _Object3D object;
  final int wall;
  final Offset left, right;
  final bool? hingeAtStart;
  // Keep the familiar closed panel for older plans with unspecified handing.
  Offset get handle =>
      Offset.lerp(left, right, hingeAtStart == false ? .21 : .79)!;
  static _Door? attach(Json item, List<Offset> floor, bool clockwise) {
    final original = _Object3D(item);
    _Door? best;
    var distance = double.infinity;
    for (var i = 0; i < floor.length; i++) {
      final a = floor[i], delta = floor[(i + 1) % floor.length] - a;
      final len = delta.distance;
      if (len < .001) continue;
      final axis = delta / len;
      double along(Offset v) => v.dx * axis.dx + v.dy * axis.dy;
      final half = min(
        len / 2,
        (along(_turn(original.w, 0, original.angle)).abs() +
                along(_turn(0, original.h, original.angle)).abs()) /
            2,
      );
      final mid = a + axis * along(original.center - a).clamp(half, len - half);
      final d = (original.center - mid).distanceSquared;
      if (d >= distance) continue;
      distance = d;
      final door = _Object3D({
        ...item,
        'x': mid.dx - original.w / 2,
        'y': mid.dy - original.h / 2,
      })..height = .08;
      best = _Door(
        door,
        i,
        mid - axis * half,
        mid + axis * half,
        doorHingeAtStart(item, clockwise: clockwise),
      );
    }
    return best;
  }
}

/// No reference to the editor or storage survives the conversion.
class RoomScene {
  RoomScene(Json p, Set<String> conflicts) {
    final room = p['room'] as Json;
    name = room['name'];
    width = number(room['width']);
    depth = number(room['height']);
    final polygon = roomPolygon(room);
    floor = polygon.isEmpty
        ? [
            Offset.zero,
            Offset(width, 0),
            Offset(width, depth),
            Offset(0, depth),
          ]
        : [for (final v in polygon) Offset(v.x, v.y)];
    routes = [
      for (final path in parcoursPaths(p, allowStale: true))
        [for (final point in path) Offset(point.x, point.y)],
    ];
    double area = 0;
    for (var i = 0; i < floor.length; i++) {
      final a = floor[i], b = floor[(i + 1) % floor.length];
      area += a.dx * b.dy - b.dx * a.dy;
    }
    clockwise = area >= 0;
    final geo = PlanGeometry(p, physicalPlanItems(p));
    // Resolve supports before rendering so stacking never depends on drawing order.
    final platforms = [
      for (final area in rows(p, 'items').where(isLayoutArea))
        _Object3D(area)
          ..baseZ = number(area['baseZ'])
          ..height = number(area['zoneHeight']),
    ];
    for (final item in rows(p, 'items')) {
      final kind = item['kind'];
      if (planFill(item) == 'Invisible') continue;
      if (['text', 'image', 'arrow'].contains(kind)) {
        annotations++;
        continue;
      }
      if (isSeatingFurniture(item) && tableOutsideRoom(p, item)) {
        outside++;
        continue;
      }
      if (kind == 'door') {
        final door = _Door.attach(item, floor, clockwise);
        if (door != null) {
          objects.add(door.object);
          _doors.add(door);
        }
        continue;
      }
      final o = _Object3D(item)..conflict = conflicts.contains(item["id"]);
      if (kind == 'zone') {
        o.baseZ = number(item['baseZ']);
      } else if (o.furniture || kind == 'obstacle') {
        double? level;
        for (final platform in platforms) {
          if (platform.covers(o.center)) {
            level = max(level ?? 0.0, platform.topZ);
          }
        }
        o.baseZ = level ?? (kind == 'obstacle' ? number(item['baseZ']) : 0.0);
      }
      objects.add(o);
      final w = o.w, h = o.h, a = o.angle, round = item['shape'] == 'cercle';
      void box(
        double x,
        double y,
        double sx,
        double sy,
        double lo,
        double hi,
        Color col, {
        Color? material,
        bool detail = false,
        bool circle = false,
      }) {
        _solid(
          o,
          o.local(x, y),
          sx,
          sy,
          lo,
          hi,
          a,
          col,
          material ?? col,
          detail,
          circle,
        );
      }

      if (kind == 'info' || kind == 'zone') {
        o.height = kind == 'zone' ? number(item['zoneHeight']) : .012;
        box(
          0,
          0,
          w,
          h,
          0,
          o.height,
          Color(planStyleColor(item)),
          circle: round,
        );
        continue;
      }
      if (isPlanAccess(item)) {
        o.height = .03;
        final tint = kind == 'entry'
            ? const Color(0xff58c7b1)
            : kind == 'exit'
            ? const Color(0xffffc15f)
            : const Color(0xffefae83);
        box(0, 0, w, h, 0, .03, tint);
        access.add(o);
        continue;
      }
      if (kind == 'obstacle' || kind == 'other') {
        o.height = kind == 'obstacle'
            ? number(item['obstacleHeight'], defaultObstacleHeight)
            : .95;
        box(
          0,
          0,
          w,
          h,
          0,
          o.height,
          kind == "obstacle"
              ? Color(planStyleColor(item))
              : const Color(0xff90a3b2),
          circle: round,
        );
        continue;
      }
      final stand = furnitureUse(item) == furnitureUses[1];
      final service = furnitureUse(item) == 'Service';
      final parts = stand ? standPortions(p, o.id) : <Json>[];
      final length = parts.fold<double>(0, (n, v) => n + number(v['length']));
      final blocked = (item['blockedSlots'] as List? ?? []).toSet();
      final cap = max(0, geo.capacity(item) - blocked.length);
      final used = occupancy(p, o.id);
      final people = stand || service ? <Json?>[] : tablePeople(p, item, geo);
      for (final person in people.nonNulls) {
        o.names.add(person['group']['name'] as String);
      }
      for (final part in parts) {
        o.names.add(part['name'] as String);
      }
      final occupied = stand ? parts.isNotEmpty : used > 0;
      final full = stand
          ? parts.any((v) => v['whole'] == true) ||
                length >= standLength(item) - .001
          : used >= cap;
      final tint = service
          ? const Color(0xff98aeb7)
          : !occupied
          ? _empty
          : full
          ? _full
          : _partial;
      o.status = service
          ? 'Service'
          : stand
          ? (occupied
                ? (full ? 'Stand attribué' : 'Stand partiellement attribué')
                : 'Stand libre')
          : '$used / $cap places attribuées';

      final adapted = adaptedPlaces(item).map((v) => v['slot']).toSet();
      o.special =
          kind == 'pmr' ||
          adapted.isNotEmpty ||
          item['shape'] == 'chaise enfant';
      if (kind == 'pmr') {
        o.height = .05;
        box(0, 0, w, h, 0, .05, _special, material: _empty);
        continue;
      }
      if (kind == 'chair') {
        _seat(
          o,
          o.center,
          a,
          w,
          h,
          tint,
          child: item['shape'] == 'chaise enfant',
        );
      } else {
        final bench = kind == 'bench';
        final top = bench ? 0.45 : .76;
        o.height = top;
        box(0, 0, w, h, top - .075, top, tint, material: _wood, circle: round);
        if (round) {
          box(0, 0, .12, .12, .04, top - .07, _steel, circle: true);
          box(0, 0, w * .45, h * .45, 0, .04, _steel, circle: true);
        } else {
          for (final sign in [-1, 1]) {
            for (final side in [-1, 1]) {
              box(
                sign * w * .408,
                side * h * .36,
                .06,
                .06,
                0,
                top - .073,
                _steel,
              );
            }
          }
        }
      }
      final startOfSeats = _solids.length;
      final pos = placeLabelPositions(
        geo.view(item),
        people.length,
        geo.blocked[o.id] ?? {},
      );
      final benchRows = <String, List<Offset>>{};
      for (var i = 0; i < pos.length && i < people.length; i++) {
        if (blocked.contains(i)) continue;
        final v = pos[i], person = people[i];
        final name = '${person?['seat']?['name'] ?? ''}'.trim();
        final group = person?['group'];
        final child =
            person != null &&
            (person['index'] as int) < (group['childChairs'] as int? ?? 0);
        final wheel =
            adapted.contains(i) || person?['seat']?['need'] == 'Fauteuil';
        final special =
            wheel ||
            child ||
            '${person?['seat']?['need'] ?? ''}'.trim().isNotEmpty;
        if (special) {
          o.special = true;
          if (child) o.needs.add('Chaise enfant');
          if (wheel) o.needs.add('Emplacement pour fauteuil');
          if (!child && !wheel) o.needs.add('Mobilité');
        }
        final point = o.local(v.x - w / 2, v.y - h / 2);
        o.tags.add(_Tag(point, name, '${group?['name'] ?? ''}', special));
        if (kind != 'table') continue;
        final edge = v.x < 0
            ? 'left'
            : v.x > w
            ? 'right'
            : v.y < 0
            ? 'top'
            : 'bottom';
        final angle =
            a +
            (round
                ? atan2(w / 2 - v.x, v.y - h / 2)
                : switch (edge) {
                    'left' => pi / 2,
                    'right' => -pi / 2,
                    'top' => pi,
                    _ => 0.0,
                  });
        if (wheel) {
          _solid(
            o,
            point,
            .50,
            .46,
            .008,
            .045,
            angle,
            _special,
            _empty,
            false,
            false,
          );
        } else if (item['seating'] == 'Bancs' && !round && !child) {
          (benchRows[edge] ??= []).add(Offset(v.x - w / 2, v.y - h / 2));
        } else {
          _seat(
            o,
            point,
            angle,
            child ? 0.35 : .43,
            child ? 0.34 : .41,
            special
                ? _special
                : person == null
                ? const Color(0xff98acb6)
                : const Color(0xff298e7e),
            child: child,
          );
        }
      }
      for (final row in benchRows.entries) {
        final horizontal = ['top', 'bottom'].contains(row.key);
        final middle = (row.value.first + row.value.last) / 2;
        final len = (row.value.first - row.value.last).distance + .44;
        box(
          middle.dx,
          middle.dy,
          horizontal ? len : .36,
          horizontal ? 0.36 : len,
          .38,
          .45,
          const Color(0xff947659),
          material: _wood,
        );
        for (final sign in [-1, 1]) {
          box(
            middle.dx + (horizontal ? sign * len * .37 : 0),
            middle.dy + (horizontal ? 0 : sign * len * .37),
            horizontal ? 0.065 : .28,
            horizontal ? 0.28 : .065,
            0,
            .38,
            _steel,
          );
        }
      }
      if (kind == 'table') _tableSeats.addAll(_solids.skip(startOfSeats));
    }
  }

  final _doors = <_Door>[];
  final _tableSeats = <_Solid>{};
  bool get hasTableSeats => _tableSeats.isNotEmpty;
  List<Offset> get doorCenters => [for (final d in _doors) d.object.center];
  List<Offset> get doorHandles => [for (final d in _doors) d.handle];
  late final bool clockwise;
  late final String name;
  late final double width, depth;
  late final List<Offset> floor;
  late final List<List<Offset>> routes;
  final objects = <_Object3D>[], access = <_Object3D>[];
  final _solids = <_Solid>[];
  int outside = 0, annotations = 0, chairs = 0;
  void _solid(
    _Object3D o,
    Offset center,
    double w,
    double h,
    double lo,
    double hi,
    double angle,
    Color tint,
    Color natural,
    bool detail,
    bool circle,
  ) {
    final ring = o.triangle
        ? [o.local(0, -h / 2), o.local(w / 2, h / 2), o.local(-w / 2, h / 2)]
        : circle
        ? [
            for (var i = 0; i < 24; i++)
              center +
                  _turn(
                    cos(i * pi / 12) * w / 2,
                    sin(i * pi / 12) * h / 2,
                    angle,
                  ),
          ]
        : [
            for (final v in [
              Offset(-w, -h),
              Offset(w, -h),
              Offset(w, h),
              Offset(-w, h),
            ])
              center + _turn(v.dx / 2, v.dy / 2, angle),
          ];
    _solids.add(
      _Solid(
        o,
        center,
        o.baseZ + lo,
        o.baseZ + hi,
        ring,
        tint,
        natural,
        detail,
      ),
    );
  }

  void _seat(
    _Object3D o,
    Offset center,
    double angle,
    double w,
    double h,
    Color color, {
    bool child = false,
  }) {
    chairs++;
    final level = child ? 0.58 : .45;
    _solid(
      o,
      center,
      w,
      h,
      level - .06,
      level,
      angle,
      color,
      _chair,
      false,
      false,
    );
    _solid(
      o,
      center + _turn(0, h * .45, angle),
      w,
      .045,
      level,
      level + .39,
      angle,
      color,
      _chair,
      false,
      false,
    );
    for (final x in [-1, 1]) {
      for (final y in [-1, 1]) {
        _solid(
          o,
          center + _turn(x * w * .38, y * h * .38, angle),
          .037,
          .037,
          0,
          level - .055,
          angle,
          _steel,
          _steel,
          true,
          false,
        );
      }
    }
  }
}

enum _Layer {
  occupancy('Couleurs d’occupation'),
  numbers('Numéros du mobilier'),
  groups('Noms des réservations'),
  people('Noms des participants'),
  seats('Assises des tables'),
  needs('Besoins particuliers'),
  conflicts('Conflits'),
  route('Parcours des visiteurs'),
  natural('Mobilier en couleurs naturelles');

  const _Layer(this.label);
  final String label;
}

class RoomViewer extends StatefulWidget {
  const RoomViewer({super.key, required this.project, required this.conflicts});
  final Json project;
  final Set<String> conflicts;
  @override
  State<RoomViewer> createState() => _RoomViewerState();
}

class _RoomViewerState extends State<RoomViewer> {
  late final RoomScene scene = RoomScene(widget.project, widget.conflicts);
  double yaw = -.48, pitch = .87, zoom = 1;
  Offset pan = Offset.zero;
  final visible = _Layer.values.toSet()..remove(_Layer.natural);
  bool hand = false;
  final firstOption = FocusNode();

  @override
  void dispose() {
    firstOption.dispose();
    super.dispose();
  }

  _Object3D? selected;
  int? pointer;
  Offset? start, lastTap;
  int lastTime = -1000;
  bool dragging = false, moving = false;
  void reset([double angle = -.48, double elevation = .87]) => setState(() {
    yaw = angle;
    pitch = elevation;
    zoom = 1;
    pan = Offset.zero;
    selected = null;
  });
  void magnify(double factor, Offset anchor) {
    final next = (zoom * factor).clamp(.24, 36.0);
    setState(() {
      pan = anchor + (pan - anchor) * (next / zoom);
      zoom = next;
    });
  }

  Size viewport = Size.zero;
  void orbit(double dx, double dy) {
    final old = _Camera(scene, viewport, yaw, pitch, zoom, pan);
    final z = selected == null ? 0.7 : selected!.midZ;
    final x = -pan.dx / old.scale;
    final y = (-pan.dy / old.scale + (z - .7) * old.vertical) / old.rise;
    final target =
        old.mid + Offset(x * old.c + y * old.s, -x * old.s + y * old.c);
    yaw = (yaw + dx) % (2 * pi);
    pitch = (pitch + dy).clamp(.17, pi / 2);
    final next = _Camera(scene, viewport, yaw, pitch, zoom, Offset.zero);
    pan = viewport.center(Offset.zero) - next.project(target, z);
  }

  void focus(_Object3D item, Size size) => setState(() {
    selected = item;
    final base = _Camera(scene, size, yaw, pitch, 1, Offset.zero);
    zoom =
        (min(size.width, size.height) *
                .53 /
                (max(1.0, max(item.w, item.h)) * base.scale))
            .clamp(1.0, 36.0);
    pan =
        (size.center(Offset.zero) - base.project(item.center, item.midZ)) *
        zoom;
  });
  Widget button(
    String hint,
    IconData icon,
    VoidCallback onTap, {
    bool chosen = false,
  }) => IconButton(
    tooltip: hint,
    isSelected: chosen,
    style: IconButton.styleFrom(
      backgroundColor: chosen
          ? Theme.of(context).colorScheme.primaryContainer
          : null,
    ),
    onPressed: onTap,
    icon: Icon(icon, size: 20),
  );
  Widget legend(Color color, String title) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(title, style: const TextStyle(fontSize: 12)),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final numbers = visible.contains(_Layer.numbers);

    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: Row(
          children: [
            TextButton.icon(
              key: const ValueKey('return-2d'),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Retour au plan 2D'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                scene.name,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ),
            const Icon(Icons.visibility_outlined, size: 17),
            const SizedBox(width: 6),
            Text('Lecture seule', style: theme.textTheme.labelLarge),
            const SizedBox(width: 14),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                MenuAnchor(
                  onOpen: () =>
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && firstOption.context != null) {
                          firstOption.requestFocus();
                        }
                      }),
                  menuChildren: [
                    for (final layer in _Layer.values)
                      if ((layer != _Layer.seats || scene.hasTableSeats) &&
                          (layer != _Layer.route || scene.routes.isNotEmpty))
                        CheckboxMenuButton(
                          focusNode: layer == _Layer.occupancy
                              ? firstOption
                              : null,
                          key: ValueKey(
                            layer == _Layer.seats
                                ? 'toggle-table-seats'
                                : 'toggle-${layer.name}',
                          ),
                          closeOnActivate: false,
                          value: visible.contains(layer),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              visible.add(layer);
                            } else {
                              visible.remove(layer);
                            }
                          }),
                          child: Text(layer.label),
                        ),
                  ],
                  builder: (context, controller, child) =>
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Affichage'),
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                      ),
                ),
                const SizedBox(width: 10),
                button('Vue d’ensemble', Icons.home_outlined, () => reset()),
                button(
                  'Vue du dessus',
                  Icons.grid_view,
                  () => reset(0, pi / 2),
                ),
                button(
                  'Vue de face',
                  Icons.panorama_horizontal_outlined,
                  () => reset(0, .35),
                ),
                button(
                  'Pivoter à gauche',
                  Icons.rotate_left,
                  () => setState(() => orbit(-pi / 8, 0)),
                ),
                button(
                  'Pivoter à droite',
                  Icons.rotate_right,
                  () => setState(() => orbit(pi / 8, 0)),
                ),
                button(
                  'Déplacer la vue',
                  Icons.pan_tool_outlined,
                  () => setState(() => hand = !hand),
                  chosen: hand,
                ),
                button(
                  'Dézoomer',
                  Icons.remove,
                  () => magnify(.8, Offset.zero),
                ),
                Text('${(zoom * 100).round()} %'),
                button('Zoomer', Icons.add, () => magnify(1.25, Offset.zero)),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (c, b) {
                final size = b.biggest;
                viewport = size;
                final cam = _Camera(scene, size, yaw, pitch, zoom, pan);
                final renderer = _RoomRenderer(cam, visible, selected);
                final item = selected;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          radius: .85,
                          colors: theme.brightness == Brightness.dark
                              ? [
                                  const Color(0xff3d5158),
                                  const Color(0xff182328),
                                ]
                              : [
                                  const Color(0xfffafcfa),
                                  const Color(0xffd5e0e2),
                                ],
                        ),
                      ),
                      child: MouseRegion(
                        cursor: hand
                            ? SystemMouseCursors.move
                            : SystemMouseCursors.grab,
                        child: Listener(
                          key: const ValueKey('scene-3d'),
                          behavior: HitTestBehavior.opaque,
                          onPointerSignal: (event) {
                            if (event is PointerScrollEvent) {
                              magnify(
                                exp(-event.scrollDelta.dy * .0017),
                                event.localPosition - size.center(Offset.zero),
                              );
                            }
                          },
                          onPointerPanZoomUpdate: (event) =>
                              setState(() => pan += event.panDelta),
                          onPointerDown: (e) {
                            if (pointer != null) return;
                            pointer = e.pointer;
                            start = e.localPosition;
                            dragging = false;
                            moving =
                                hand ||
                                e.buttons != kPrimaryMouseButton ||
                                HardwareKeyboard.instance.isLogicalKeyPressed(
                                  LogicalKeyboardKey.space,
                                );
                          },
                          onPointerMove: (e) {
                            if (pointer != e.pointer) return;
                            if (!dragging &&
                                (e.localPosition - start!).distance < 3) {
                              return;
                            }
                            dragging = true;
                            setState(() {
                              if (moving) {
                                pan += e.delta;
                              } else {
                                orbit(e.delta.dx * .008, -e.delta.dy * .006);
                              }
                            });
                          },
                          onPointerCancel: (e) {
                            if (pointer == e.pointer) pointer = null;
                          },
                          onPointerUp: (e) {
                            if (pointer != e.pointer) return;
                            pointer = null;
                            if (dragging || moving) return;
                            final hit = renderer.pick(e.localPosition);
                            // Rendering a slow frame must not change the interval between clicks.
                            final now = e.timeStamp.inMilliseconds;
                            if (hit != null &&
                                now >= lastTime &&
                                now - lastTime < 360 &&
                                lastTap != null &&
                                (e.localPosition - lastTap!).distance < 12) {
                              focus(hit, size);
                              lastTime = -1000;
                            } else {
                              lastTime = now;
                              lastTap = e.localPosition;
                              setState(() => selected = hit);
                            }
                          },
                          child: RepaintBoundary(
                            child: CustomPaint(painter: renderer),
                          ),
                        ),
                      ),
                    ),
                    if (item != null)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Card(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: min(300.0, size.width - 30),
                              maxHeight: max(60.0, size.height - 32),
                            ),
                            child: SingleChildScrollView(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.furniture && !numbers
                                                ? item.genericName
                                                : item.label,
                                            style: theme.textTheme.titleMedium,
                                          ),
                                        ),
                                        button(
                                          'Fermer la fiche',
                                          Icons.close,
                                          () => setState(() => selected = null),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      "${item.w.toStringAsFixed(2)} × ${item.h.toStringAsFixed(2)} m",
                                    ),
                                    if (visible.contains(_Layer.occupancy) &&
                                        item.status.isNotEmpty)
                                      Text(item.status),
                                    if (visible.contains(_Layer.conflicts) &&
                                        item.conflict)
                                      const Text('Conflit détecté'),
                                    if (visible.contains(_Layer.groups) &&
                                        item.names.isNotEmpty)
                                      Text(item.names.join(' · ')),
                                    if (visible.contains(_Layer.people) &&
                                        item.participants.isNotEmpty)
                                      Text(item.participants.join(' · ')),
                                    if (visible.contains(_Layer.needs) &&
                                        item.special)
                                      Text(
                                        item.needs.isNotEmpty
                                            ? item.needs.join(' · ')
                                            : 'Besoin particulier ou place adaptée',
                                      ),
                                    TextButton.icon(
                                      onPressed: () => focus(item, size),
                                      icon: const Icon(
                                        Icons.center_focus_strong,
                                      ),
                                      label: const Text('Centrer et zoomer'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 12,
                      bottom: 10,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withValues(
                              alpha: .92,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            child: Text(
                              '${scene.width} × ${scene.depth} m · Hauteurs indicatives${scene.outside > 0 ? ' · ${scene.outside} hors salle' : ''}${scene.annotations > 0 ? ' · Annotations en 2D' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 6,
              children: [
                if (visible.contains(_Layer.occupancy)) ...[
                  legend(_empty, 'Libre'),
                  legend(_partial, 'Partiel'),
                  legend(_full, 'Complet'),
                ],
                if (visible.contains(_Layer.conflicts))
                  legend(_conflict, 'Conflit'),
                if (visible.contains(_Layer.needs))
                  legend(_special, 'Besoin particulier'),
                Text(
                  'Glisser pour tourner · Molette pour zoomer · Clic central ou Espace + glisser pour déplacer · Double-clic pour centrer',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
