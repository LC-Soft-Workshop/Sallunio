import 'dart:convert';
import 'dart:math';

import 'parcours.dart';
import 'import_safety.dart';

part 'mixed_furniture.dart';
part 'organizer_features.dart';
part 'oblique_tables.dart';
part 'layout_areas.dart';
part 'placement_review.dart';

bool isPlanAnnotation(Json item) =>
    ['info', 'text', 'image', 'arrow'].contains(item['kind']);
List<Json> physicalPlanItems(Json p) => rows(
  p,
  'items',
).where((i) => !isPlanAnnotation(i) && !isLayoutArea(i)).toList();

typedef Json = Map<String, dynamic>;
// Set only in a dedicated placement isolate.
void Function(String, int, int)? placementProgress;
const zoneColors = <String, int>{
  'Bleu': 0xffbed8e9,
  'Gris': 0xffd7ddda,
  'Vert': 0xffa9d8bf,
  'Orange': 0xffffd9ad,
  'Jaune': 0xfff6dc96,
  'Violet': 0xffd3c3ed,
  'Rose': 0xfff3c4d6,
  'Blanc': 0xffffffff,
};
const defaultObstacleHeight = 1.25;
bool hasPlanStyle(Json item) =>
    item['kind'] == 'zone' || item['kind'] == 'obstacle';
String planColorName(Json item) => zoneColors.containsKey(item['zoneColor'])
    ? item['zoneColor'] as String
    : item['kind'] == 'obstacle'
    ? 'Gris'
    : 'Bleu';
int planStyleColor(Json item) => zoneColors[planColorName(item)]!;
int planOutlineColor(int color) {
  int channel(int shift) => (((color >> shift) & 255) * .65).round();
  return 0xff000000 | (channel(16) << 16) | (channel(8) << 8) | channel(0);
}

String planFill(Json item) =>
    hasPlanStyle(item) && zoneFills.contains(item['zoneFill'])
    ? item['zoneFill'] as String
    : 'Plein';

const zoneFills = [
  'Plein',
  'Hachures',
  'Hachures croisées',
  'Contour seul',
  'Invisible',
];
const joiningModes = ['Aucun', 'Petits côtés', 'Grands côtés', 'Les deux'];
const objectLabels = {
  'obstacle': 'Obstacle',
  'zone': 'Zone',
  'info': 'Espace informatif',
  'text': 'Texte',
  'image': 'Image',
  'arrow': 'Flèche',
  'entry': 'Entrée',
  'exit': 'Sortie',
  'door': 'Porte',
};
const comfortFieldLabels = <String, String>{
  'childChairWidth': 'Largeur proposée des chaises enfant (m)',
  'childChairDepth': 'Profondeur proposée des chaises enfant (m)',
  'benchSeatWidth': 'Largeur par personne sur un banc (m)',
  'chairGap': 'Écart entre les sièges d’une rangée (m)',
  'rowGap': 'Passage libre entre les rangées de sièges (m)',
  'sceneGap': 'Distance libre devant la scène (m)',
  'fanSideGap':
      'Dégagement supplémentaire des blocs inclinés près de la scène (m)',
  'seatWidth': 'Largeur par personne à table (m)',
  'seatDepth': 'Profondeur réservée derrière une assise (m)',
  'pmrSeatWidth': 'Largeur d’une place PMR (m)',
  'pmrDepth': 'Profondeur d’une place PMR (m)',
  'aisleWidth': 'Largeur libre des allées (m)',
  'pmrAisleWidth': 'Largeur libre des allées avec PMR (m)',
  'sharedGap': 'Espace libre entre deux chaises (m)',
  'sharedPmrGap': 'Espace libre avec un ou deux fauteuils (m)',
  'tableGap': 'Distance entre bords des tables hors jonctions (m)',
  'wallGap': 'Distance table–mur hors appui autorisé (m)',
  'wallChairClearance': 'Dégagement derrière la chaise côté mur (m)',
  'exhibitorGap': 'Espace exposants dos à dos (m)',
  'parcoursWallGap': 'Espace exposant entre table et mur en parcours (m)',
};
Json comfortableDefaults(Json p) {
  final meal = mealsEnabled(p);
  return {
    'childChairWidth': .4,
    'childChairDepth': .4,
    'benchSeatWidth': .55,
    'chairGap': .1,
    'rowGap': .9,
    'sceneGap': 1.5,
    'fanSideGap': 1.0,
    'seatWidth': meal ? .65 : .6,
    'seatDepth': meal ? .6 : .5,
    'pmrSeatWidth': .9,
    'pmrDepth': 1.3,
    'aisleWidth': 1.2,
    'pmrAisleWidth': 1.5,
    'sharedClearance': false,
    'sharedGap': .15,
    'sharedPmrGap': .60,
    'tableGap': meal ? 2.4 : 2.2,
    'wallGap': meal ? 1.8 : 1.7,
    'wallChairClearance': .4,
    'exhibitorGap': 1.4,
    'parcoursWallGap': .8,
    'preferMainAisles': 'Oui',
  };
}

Json eventComfort(Json p) => {
  'childChairWidth': .4,
  'childChairDepth': .4,
  'benchSeatWidth': .55,
  'chairGap': .1,
  'rowGap': .8,
  'sceneGap': 1.5,
  'fanSideGap': 1.0,
  'seatWidth': .6,
  'seatDepth': .55,
  'pmrSeatWidth': .9,
  'pmrDepth': 1.2,
  'aisleWidth': number(p['aisle']),
  'pmrAisleWidth': number(p['aisle']),
  'sharedClearance': false,
  'sharedGap': .15,
  'sharedPmrGap': .60,
  'tableGap': number(p['aisle']),
  'wallGap': number(p['aisle']) / 2,
  'wallChairClearance': .4,
  'exhibitorGap': number((p['parcoursSettings'] as Map?)?['exhibitorGap'], 1.2),
  'parcoursWallGap': number(p['aisle']) / 2,
  'preferMainAisles': (p['arrangementAisle'] ?? '') != '' ? 'Oui' : 'Non',
  ...?p['comfort'] as Map<String, dynamic>?,
};
bool eventHasPmr(Json p) => rows(p, 'groups').any(groupHasPmr);
double eventCirculation(Json p, {bool pmr = false}) => p['comfort'] == null
    ? number(p['aisle'])
    : number(eventComfort(p)[pmr ? 'pmrAisleWidth' : 'aisleWidth']);

double tableCirculation(Json p, Json table) => eventCirculation(
  p,
  pmr: table['kind'] == 'pmr' || adaptedPlaces(table).isNotEmpty,
);
double eventTableGap(Json p) {
  if (p['comfort'] == null) return number(p['aisle']);
  if (p['arrangementMode'] == 'Parcours') return eventCirculation(p);
  final c = eventComfort(p);
  return max(
    number(c['tableGap']),
    2 * number(c['seatDepth']) + eventCirculation(p),
  );
}

double eventWallGap(Json p) => p['comfort'] == null
    ? number(p['aisle']) / 2
    : number(
        eventComfort(p)[p['arrangementMode'] == 'Parcours'
            ? 'parcoursWallGap'
            : 'wallGap'],
      );
bool compactChairWall(Json p, Json table) =>
    p['comfort']?['compactChairWall'] == true &&
    (p['arrangementMode'] ?? 'Standard') == 'Standard' &&
    table['kind'] == 'table' &&
    furnitureUse(table) == furnitureUses.first &&
    number(table['angle']) == 0;

double chairWallDistance(Json p) {
  final c = eventComfort(p);
  return number(c['seatDepth']) + number(c['wallChairClearance']);
}

double eventExhibitorGap(Json p) => number(eventComfort(p)['exhibitorGap']);
// Inferred spaces belong to the geometry only. Removing or reassigning a
// reservation must never leave a permanent adapted place on the table.
List<Json> _assignedMobility(Json p, Json table) {
  final people = <Json>[];
  for (final g in (p['groups'] as List? ?? const []).cast<Json>()) {
    if (g['waiting'] == true ||
        isStandBooking(g) ||
        !(g['alloc'] as List? ?? const []).any(
          (a) => a['table'] == table['id'],
        )) {
      continue;
    }
    for (final i in groupTablePeople(g)[table['id']] ?? const <int>[]) {
      final s = individualSeat(g, i);
      if ((s['need'] ?? '').toString().trim().isNotEmpty) people.add(s);
    }
  }
  return people;
}

int _seatLoss(
  Json t, {
  int additional = 0,
  double pmrWidth = .9,
  Set<String> blocked = const {},
}) {
  final width = number(t['_seatWidth'], .6);
  final places = adaptedPlaces(t);
  if (places.isEmpty && additional == 0) return 0;
  final widths = [
    for (final place in places) max(width, number(place['width'], .9)),
    ...List<double>.filled(additional, pmrWidth),
  ];
  // On two long sides, the two wheelchair spaces can share the length
  // freed by one ordinary chair. Round the remaining length per side.
  if (t['shape'] == 'rectangle' &&
      t['sides'] == 'Longs côtés' &&
      t['capacity'] is int &&
      (t['capacity'] as int).isEven &&
      !seatedEdges(t).keys.any(blocked.contains) &&
      widths.every((w) => w == widths.first)) {
    final declared = (t['capacity'] as int) ~/ 2;
    final length = min(max(number(t['w']), number(t['h'])), declared * width);
    final ordinary = t['_comfortView'] == true
        ? min(declared, (length / width + .000001).floor())
        : declared;
    int lost(int count) {
      if (count == 0) return 0;
      final free = length - count * widths.first;
      if (free < -.000001) return ordinary;
      return max(0, ordinary - count - (free / width + .000001).floor());
    }

    return lost(widths.length ~/ 2) + lost((widths.length + 1) ~/ 2);
  }
  return widths.fold<int>(
    0,
    (sum, w) => sum + max(0, ((w - width) / width - .000001).ceil()),
  );
}

Json comfortTable(Json p, Json t, [Set<String> blocked = const {}]) {
  if (t['kind'] != 'table' || t['_comfortView'] == true) return t;
  final people = furnitureUse(t) == furnitureUses.first
      ? _assignedMobility(p, t)
      : const <Json>[];
  if (p['comfort'] == null && people.isEmpty) return t;
  final c = eventComfort(p);
  final view = <String, dynamic>{
    ...t,
    '_comfortView': true,
    '_seatWidth': number(c['seatWidth']),
    '_seatDepth': number(c['seatDepth']),
    'adaptedPlaces': <Json>[
      for (final place in adaptedPlaces(t))
        {
          ...place,
          'width': max(number(place['width']), number(c['pmrSeatWidth'])),
          'depth': max(number(place['depth']), number(c['pmrDepth'])),
        },
    ],
  };
  final places = (view['adaptedPlaces'] as List<Json>);
  final missing = people.length - places.length;
  if (missing <= 0) return view;
  final width = number(c['pmrSeatWidth']);
  final depth = number(c['pmrDepth']);
  final extra = _seatLoss(
    view,
    additional: missing,
    pmrWidth: width,
    blocked: blocked,
  );
  final base = ordinaryCapacity(view, blocked);
  final count =
      (p['comfort'] == null ? base : min(base, comfortableCapacity(view))) -
      extra;
  final points = placeLabelPositions(view, max(0, count), blocked);
  final available = [
    for (var i = 0; i < points.length; i++)
      if (!places.any((a) => a['slot'] == i) &&
          !(t['blockedSlots'] as List? ?? []).contains(i))
        i,
  ];
  final aisles = c['preferMainAisles'] == 'Oui'
      ? _mainAisleZones(p)
      : const <Json>[];
  final targets = aisles.isNotEmpty
      ? aisles
      : rows(p, 'items').where((z) => z['kind'] == 'entry');
  double score(int i) {
    final q =
        rotatedLocalPoint(t, points[i]) + Point(number(t['x']), number(t['y']));
    var closest = double.infinity;
    for (final z in targets) {
      final w = number(z['w']), h = number(z['h']);
      final start = Point(number(z['x']), number(z['y']));
      final a = rotatedLocalPoint(
        z,
        w >= h ? Point(0, h / 2) : Point(w / 2, 0),
      );
      final b = rotatedLocalPoint(
        z,
        w >= h ? Point(w, h / 2) : Point(w / 2, h),
      );
      closest = min(closest, _pointSegmentDistance(q, start + a, start + b));
    }
    return closest;
  }

  final scores = {for (final i in available) i: score(i)};
  available.sort((a, b) => scores[a]!.compareTo(scores[b]!));
  String side(int slot) {
    final point = points[slot];
    return point.x < 0
        ? 'left'
        : point.x > number(t['w'])
        ? 'right'
        : point.y < 0
        ? 'top'
        : 'bottom';
  }

  // Two automatic wheelchair positions may share one long edge. Keep the
  // normal capacity deduction and leave individually assigned seats alone.
  String? together;
  final horizontal = number(t['w']) >= number(t['h']);
  if (places.isEmpty &&
      people.length == 2 &&
      people.every((s) => s['need'] == 'Fauteuil' && s['slot'] == null) &&
      t['shape'] == 'rectangle' &&
      t['sides'] == 'Longs côtés' &&
      number(t['angle']) == 0 &&
      count.isEven &&
      count >= 4 &&
      blocked.intersection(seatedEdges(t).keys.toSet()).isEmpty &&
      2 * width + (count ~/ 2 - 2) * number(c['seatWidth']) <=
          max(number(t['w']), number(t['h'])) + .000001) {
    final near = horizontal ? 'top' : 'left',
        far = horizontal ? 'bottom' : 'right';
    final along = horizontal ? 'x' : 'y', across = horizontal ? 'y' : 'x';
    final span = horizontal ? 'w' : 'h', depthKey = horizontal ? 'h' : 'w';
    final lo = number(t[along]), hi = lo + number(t[span]);
    final start = number(t[across]), end = start + number(t[depthKey]);
    final roomSize = number(p['room'][horizontal ? 'height' : 'width']);
    final wall = max(eventWallGap(p), depth + eventCirculation(p, pmr: true));
    var before = start - wall, after = roomSize - end - wall;
    final neighbors =
        p['_placementNeighbors'] as List<Json>? ?? physicalPlanItems(p);
    for (final other in neighbors) {
      if (other['id'] == t['id'] || other['unplacedByArrangement'] == true) {
        continue;
      }
      final b = furnitureAabb(other);
      if (number(b[along]) >= hi - .000001 ||
          number(b[along]) + number(b[span]) <= lo + .000001) {
        continue;
      }
      final a = number(b[across]), z = a + number(b[depthKey]);
      final needed =
          other['kind'] == 'table' && furnitureUse(other) == furnitureUses.first
          ? depth +
                number(c['seatDepth']) +
                (sharedTableClearance(p, t, other)
                    ? sharedFreeSpace(p, true)
                    : eventCirculation(p, pmr: true))
          : wall;
      if (z <= start + .000001) before = min(before, start - z - needed);
      if (a >= end - .000001) after = min(after, a - end - needed);
    }
    if ((before - after).abs() > .15 && max(before, after) >= -.000001) {
      final best = before > after ? near : far;
      if (available.where((i) => side(i) == best).length >= 2) together = best;
    }
  }
  final occupied = {
    for (final a in places)
      if (a['slot'] < points.length) side(a['slot']),
  };
  for (final person in people) {
    if (available.isEmpty || places.length >= people.length) break;
    final pinned = person['table'] == t['id'] ? person['slot'] : null;
    if (pinned != null && places.any((a) => a['slot'] == pinned)) continue;
    final slot = available.contains(pinned)
        ? pinned as int
        : available.where((i) => side(i) == together).firstOrNull ??
              available.where((i) => !occupied.contains(side(i))).firstOrNull ??
              available.first;
    places.add({
      'slot': slot,
      'width': width,
      'depth': depth,
      '_automatic': true,
    });
    occupied.add(side(slot));
    available.remove(slot);
  }
  view['_requiredSeatLoss'] = extra;
  return view;
}

bool sharedTableClearance(Json p, Json a, Json b) =>
    p['comfort']?['sharedClearance'] == true &&
    p['arrangementMode'] != 'Parcours' &&
    a['kind'] == 'table' &&
    b['kind'] == 'table' &&
    furnitureUse(a) == furnitureUses.first &&
    furnitureUse(b) == furnitureUses.first;

double sharedFreeSpace(Json p, bool pmr) {
  final c = eventComfort(p);
  final ordinary = number(c['sharedGap']);
  return pmr ? max(ordinary, number(c['sharedPmrGap'])) : ordinary;
}

double tablePassageGap(Json p, Json a, Json b, PlanGeometry geo) {
  if (a['layoutAreaId'] != null && a['layoutAreaId'] == b['layoutAreaId']) {
    p = layoutContext(p, a);
  }
  final base = eventTableGap(p);
  // Rotated seating footprints are checked separately by the oblique layout.
  if (obliqueAngle(a) || obliqueAngle(b) || p['arrangementMode'] == 'Oblique') {
    return obliquePairGap(p, a, b);
  }
  final shared = sharedTableClearance(p, a, b);
  if (p['arrangementMode'] == 'Parcours' ||
      !shared && !geo.hasPmr(a) && !geo.hasPmr(b)) {
    return base;
  }
  final ea = geo.bounds(a), eb = geo.bounds(b);
  double horizontal = number(a['x']) < number(b['x'])
      ? number(ea['x']) +
            number(ea['w']) -
            number(a['x']) -
            number(a['w']) +
            number(b['x']) -
            number(eb['x'])
      : number(eb['x']) +
            number(eb['w']) -
            number(b['x']) -
            number(b['w']) +
            number(a['x']) -
            number(ea['x']);
  double vertical = number(a['y']) < number(b['y'])
      ? number(ea['y']) +
            number(ea['h']) -
            number(a['y']) -
            number(a['h']) +
            number(b['y']) -
            number(eb['y'])
      : number(eb['y']) +
            number(eb['h']) -
            number(b['y']) -
            number(b['h']) +
            number(a['y']) -
            number(ea['y']);
  double separation(String axis, String extent) => max(
    number(a[axis]) - number(b[axis]) - number(b[extent]),
    number(b[axis]) - number(a[axis]) - number(a[extent]),
  );
  // Two columns on opposite sides of the aisle can be staggered. Once
  // their unseated ends have enough clearance, a side clearance must not
  // also be applied diagonally through the aisle.
  if (shared) {
    final ends = max(number(p['comfort']['tableGap']), eventCirculation(p));
    if ((vertical.abs() < .000001 && separation('y', 'h') >= ends - .000001) ||
        (horizontal.abs() < .000001 &&
            separation('x', 'w') >= ends - .000001)) {
      return ends;
    }
  }
  final dx = separation('x', 'w'), dy = separation('y', 'h');
  bool facingPmr(bool beside) {
    final first = number(a[beside ? 'x' : 'y']) < number(b[beside ? 'x' : 'y']);
    final facingA = beside
        ? (first ? 'right' : 'left')
        : (first ? 'bottom' : 'top');
    final facingB = beside
        ? (first ? 'left' : 'right')
        : (first ? 'top' : 'bottom');
    return (ea['_pmrEdges'] as List? ?? []).contains(facingA) ||
        (eb['_pmrEdges'] as List? ?? []).contains(facingB);
  }

  // For staggered parallel rows, sufficient clearance between the occupied
  // sides separates the tables even if their ends are farther apart diagonally.
  if (shared) {
    if (horizontal.abs() < .000001 && vertical > .000001) {
      final required = vertical + sharedFreeSpace(p, facingPmr(false));
      if (dy >= required - .000001) return required;
    }
    if (vertical.abs() < .000001 && horizontal > .000001) {
      final required = horizontal + sharedFreeSpace(p, facingPmr(true));
      if (dx >= required - .000001) return required;
    }
  }
  final beside = dx > dy;
  final pmr = facingPmr(beside);
  if (shared) {
    final depths = beside ? horizontal : vertical;
    // Both occupied depths stay reserved. The person using the most space
    // manoeuvres first, so there is only one free strip between the seats.
    if (depths > .000001) return depths + sharedFreeSpace(p, pmr);
    // Unseated ends facing a real aisle retain the chosen table separation.
    return max(number(p['comfort']['tableGap']), eventCirculation(p));
  }
  if (!pmr) return base;
  final circulation = p['comfort'] == null
      ? number(eventComfort(p)['pmrAisleWidth'])
      : eventCirculation(p, pmr: true);
  return max(base, (beside ? horizontal : vertical) + circulation);
}

double _pointSegmentDistance(
  Point<double> point,
  Point<double> a,
  Point<double> b,
) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final length = dx * dx + dy * dy;
  final t = length == 0
      ? 0.0
      : ((point.x - a.x) * dx + (point.y - a.y) * dy) / length;
  final fraction = t.clamp(0.0, 1.0);
  return point.distanceTo(Point(a.x + fraction * dx, a.y + fraction * dy));
}

final _aisleLabel = RegExp(r'^all[ée]e(?:\s|$)', caseSensitive: false);

/// Prefer explicit PMR choices. Older plans often only specify a standard
/// layout reference or a single named aisle.
List<Json> _mainAisleZones(Json p) {
  final zones = rows(p, 'items').where((i) => i['kind'] == 'zone').toList();
  final marked = zones.where((i) => i['mainAisle'] == 'Oui').toList();
  if (marked.isNotEmpty) return marked;
  final references = {
    p['arrangementAisle'],
    if (p['layoutGeneralSettings'] is Map)
      p['layoutGeneralSettings']['arrangementAisle'],
    for (final z in zones.where(isLayoutArea))
      if (z['layoutSettings'] is Map) z['layoutSettings']['arrangementAisle'],
  }..removeAll([null, '']);
  final aligned = zones
      .where((z) => references.contains(z['id']) && !isLayoutArea(z))
      .toList();
  if (aligned.isNotEmpty) return aligned;
  final named = zones
      .where(
        (z) => !isLayoutArea(z) && _aisleLabel.hasMatch('${z['label']}'.trim()),
      )
      .toList();
  return named.length == 1 ? named : [];
}

List<(Point<double>, Point<double>)> mainAisleGuides(Json p) {
  final guides = <(Point<double>, Point<double>)>[];
  final marked = _mainAisleZones(p);
  for (final zone
      in marked.isNotEmpty
          ? marked
          : rows(p, 'items').where(
              (i) => i['kind'] == 'zone' && i['parcoursPassage'] == 'Oui',
            )) {
    final x = number(zone['x']),
        y = number(zone['y']),
        w = number(zone['w']),
        h = number(zone['h']);
    Point<double> world(Point<double> local) =>
        Point(x, y) + rotatedLocalPoint(zone, local);
    guides.add(
      w >= h
          ? (world(Point(0, h / 2)), world(Point(w, h / 2)))
          : (world(Point(w / 2, 0)), world(Point(w / 2, h))),
    );
  }
  if (guides.isNotEmpty) return guides;
  for (final path in parcoursPaths(p)) {
    for (var i = 1; i < path.length; i++) {
      guides.add((path[i - 1], path[i]));
    }
  }
  if (guides.isNotEmpty) return guides;
  final ts = tables(p).where((t) => !unplacedTable(p, t)).toList();
  final geo = PlanGeometry(p, rows(p, 'items'));
  for (var i = 0; i < ts.length; i++) {
    for (var j = i + 1; j < ts.length; j++) {
      final a = geo.bounds(ts[i]), b = geo.bounds(ts[j]);
      final l = max(number(a['x']), number(b['x'])),
          r = min(
            number(a['x']) + number(a['w']),
            number(b['x']) + number(b['w']),
          );
      final top = max(number(a['y']), number(b['y'])),
          bottom = min(
            number(a['y']) + number(a['h']),
            number(b['y']) + number(b['h']),
          );
      if (bottom > top &&
          (number(b['x']) - number(a['x']) - number(a['w']) >=
                  eventCirculation(p) ||
              number(a['x']) - number(b['x']) - number(b['w']) >=
                  eventCirculation(p))) {
        final left = number(a['x']) < number(b['x']) ? a : b,
            right = identical(left, a) ? b : a;
        final x =
            (number(left['x']) + number(left['w']) + number(right['x'])) / 2;
        guides.add((Point(x, top), Point(x, bottom)));
      }
      if (r > l &&
          (number(b['y']) - number(a['y']) - number(a['h']) >=
                  eventCirculation(p) ||
              number(a['y']) - number(b['y']) - number(b['h']) >=
                  eventCirculation(p))) {
        final upper = number(a['y']) < number(b['y']) ? a : b,
            lower = identical(upper, a) ? b : a;
        final y =
            (number(upper['y']) + number(upper['h']) + number(lower['y'])) / 2;
        guides.add((Point(l, y), Point(r, y)));
      }
    }
  }
  return guides;
}

double pmrPlaceDistance(
  Json p,
  Json table,
  int slot,
  List<(Point<double>, Point<double>)> guides,
  PlanGeometry geo,
) {
  final points = placeLabelPositions(
    geo.view(table),
    geo.capacity(table),
    geo.blocked[table['id']] ?? {},
  );
  if (slot < 0 || slot >= points.length) return double.infinity;
  final local = rotatedLocalPoint(table, points[slot]);
  final point = Point(
    number(table['x']) + local.x,
    number(table['y']) + local.y,
  );
  final aisle = guides.isEmpty
      ? 0.0
      : guides
            .map((guide) => _pointSegmentDistance(point, guide.$1, guide.$2))
            .reduce(min);
  if (guides.isNotEmpty &&
      eventComfort(p)['preferMainAisles'] == 'Oui' &&
      _mainAisleZones(p).isNotEmpty) {
    return aisle;
  }
  final pmrGroup = <String, dynamic>{'count': 1, 'needs': 'Fauteuil'};
  final accesses = rows(p, 'items')
      .where((i) => i['kind'] == 'entry' && accessCompatible(p, i, pmrGroup))
      .toList();
  final entrance = accesses.isEmpty
      ? 0.0
      : accesses
            .map(
              (i) => point.distanceTo(
                Point(
                  number(i['x']) + number(i['w']) / 2,
                  number(i['y']) + number(i['h']) / 2,
                ),
              ),
            )
            .reduce(min);
  // Explicit adapted slots take precedence; do not move them to invented seats.
  if (adaptedPlaces(table).isNotEmpty) {
    return guides.isEmpty ? entrance : aisle;
  }
  var end = 0.0;
  if (table['kind'] == 'table' && table['shape'] != 'cercle') {
    final vertical = points[slot].x < 0 || points[slot].x > number(table['w']);
    var low = 0.0, high = number(table[vertical ? 'h' : 'w']);
    final angle = number(table['angle']) * pi / 180;
    // Measure to the ends of the joined row, rather than an internal junction.
    for (final other in geo.items.where(
      (i) => i['kind'] == 'table' && geo.sameAssembly(table, i),
    )) {
      for (final corner in furnitureCorners(other)) {
        final dx = corner.x - number(table['x']) - number(table['w']) / 2;
        final dy = corner.y - number(table['y']) - number(table['h']) / 2;
        final value = vertical
            ? -dx * sin(angle) + dy * cos(angle) + number(table['h']) / 2
            : dx * cos(angle) + dy * sin(angle) + number(table['w']) / 2;
        low = min(low, value);
        high = max(high, value);
      }
    }
    final value = vertical ? points[slot].y : points[slot].x;
    final distances = <double>[];
    for (final boundary in [low - .3, high + .3]) {
      final localEnd = rotatedLocalPoint(
        table,
        vertical
            ? Point(points[slot].x, boundary)
            : Point(boundary, points[slot].y),
      );
      final probe = <String, dynamic>{
        'x': number(table['x']) + localEnd.x - .1,
        'y': number(table['y']) + localEnd.y - .1,
        'w': .2,
        'h': .2,
      };
      if (!obliqueInsideRoom(p, probe) ||
          geo.items.any(
            (i) =>
                i['id'] != table['id'] &&
                !isPlanAnnotation(i) &&
                !isLayoutArea(i) &&
                rotatedOverlap(probe, i),
          )) {
        continue;
      }
      distances.add((value - (boundary < low ? low : high)).abs());
    }
    end = distances.isEmpty ? high - low : distances.reduce(min);
  }
  return end * 4 + aisle + entrance * .25;
}

const accessAudiences = [
  'Tous publics',
  'PMR avec accompagnants',
  'Non-PMR uniquement',
];
const doorOpenings = [
  'Non précisé',
  'Intérieur gauche',
  'Intérieur droite',
  'Extérieur gauche',
  'Extérieur droite',
];
bool isPlanAccess(Json item) => ['entry', 'exit'].contains(item['kind']);
bool groupHasPmr(Json group) => List.generate(
  group['count'] as int,
  (i) => individualSeat(group, i),
).any((seat) => (seat['need'] ?? '').toString().trim().isNotEmpty);
bool accessCompatible(Json p, Json item, Json group) {
  if (!isPlanAccess(item)) return true;
  // Count physical accesses, independently of their inclusion in preferences.
  if (rows(p, 'items').where((i) => i['kind'] == item['kind']).length <= 1) {
    return true;
  }
  final audience = item['accessAudience'] ?? accessAudiences.first;
  return audience == accessAudiences.first ||
      (groupHasPmr(group)
          ? audience == accessAudiences[1]
          : audience == accessAudiences[2]);
}

List<Json> groupProximityTargets(Json p, Json group) =>
    proximityTargets(p)
        .where((item) => accessCompatible(p, item, group))
        .toList();

bool canIncludeInProximity(Json item) =>
    ['zone', 'entry', 'exit'].contains(item['kind']);
List<Json> proximityTargets(Json p) => rows(p, 'items')
    .where(
      (item) =>
          canIncludeInProximity(item) && item['proximityEnabled'] == 'Oui',
    )
    .toList();
String proximityTargetName(Json item) {
  final label = (item['label'] ?? '').toString().trim();
  return label.isEmpty ? '${objectLabels[item['kind']]} sans libellé' : label;
}

Map<String, String> reservationPlacePreferences(Json group) =>
    Map<String, String>.from(group['placeProximity'] as Map? ?? {});
List<Json> proximityPlaces(Json p, String id) =>
    proximityTargets(p).where((item) => item['id'] == id).toList();
void prunePlacePreferences(Json p) {
  pruneLayoutConfiguration(p);
  if (p['audienceSettings'] is Map &&
      !rows(p, 'items').any(
        (t) => t['id'] == p['audienceSettings']['scene'] && t['kind'] == 'zone',
      )) {
    p.remove('audienceSettings');
    if (p['arrangementMode'] == 'Scène') p['arrangementMode'] = 'Standard';
  }

  if (p['obliqueSettings'] is Map &&
      p['obliqueSettings']['reference'] != '' &&
      !rows(p, 'items').any(
        (t) =>
            t['kind'] == 'zone' && t['id'] == p['obliqueSettings']['reference'],
      )) {
    p['obliqueSettings']['reference'] = '';
  }
  final ids = proximityTargets(p).map((item) => item['id']).toSet();
  for (final group in rows(p, 'groups')) {
    (group['placeProximity'] as Map?)?.removeWhere(
      (key, value) => !ids.contains(key),
    );
  }
}

// Preserve existing objects from the local trial as ordinary free zones.
void migrateLegacyProximity(Json p) {
  if (p['items'] is! List || p['groups'] is! List) return;
  for (final item in rows(p, 'items')) {
    if (item['kind'] == 'toilet') {
      item['kind'] = 'zone';
      item['zoneColor'] ??= 'Bleu';
      item['zoneFill'] ??= 'Plein';
    }
  }
  for (final group in rows(p, 'groups')) {
    final preferences = group['placeProximity'];
    if (preferences is Map) {
      for (final legacy in ['toilet', 'entry', 'exit']) {
        preferences.remove(legacy);
      }
    }
  }
}

const eventIconNames = [
  'Sapin de Noël',
  'Brocante',
  'Loto',
  'Spectacle',
  'Événement',
  'Café',
  'Repas',
  'Musique',
  'Fête',
  'Conférence',
  'Sport',
  'Atelier',
  'Association',
  'Cadeau',
];
String defaultEventIcon(String activity) => switch (activity) {
  'Marché de Noël' => 'Sapin de Noël',
  'Brocante' => 'Brocante',
  'Loto' => 'Loto',
  'Soirée' => 'Spectacle',
  _ => 'Événement',
};
String eventIconName(Json event) => eventIconNames.contains(event['icon'])
    ? event['icon'] as String
    : defaultEventIcon(eventActivity(event));

const roomActivities = [
  'Personnalisé',
  'Marché de Noël',
  'Brocante',
  'Loto',
  'Soirée',
];
const eventActivityChoices = [
  'Marché de Noël',
  'Brocante',
  'Loto',
  'Soirée',
  'Repas',
  'Concert / spectacle',
  'Personnalisé',
];
List<String> eventActivities(Json event) => event['activities'] is List
    ? (event['activities'] as List).whereType<String>().toList()
    : [eventActivity(event)];

// Old combinations are presented as custom; data remains intact until saved.
String selectedEventType(Json event) {
  final selected = eventActivities(event)
      .where(eventActivityChoices.contains)
      .toSet();
  return selected.length == 1 ? selected.single : 'Personnalisé';
}

const seatingModes = ['Longs côtés', 'Tous côtés', 'Un côté'];
const seatingSideNames = ['Haut', 'Droite', 'Bas', 'Gauche'];
Json activityDefaults(String activity) => {
  'mealService': ['Marché de Noël', 'Brocante', 'Loto'].contains(activity)
      ? 'Non'
      : 'Oui',
  'defaultSides': ['Marché de Noël', 'Brocante'].contains(activity)
      ? 'Un côté'
      : activity == 'Loto'
      ? 'Tous côtés'
      : 'Longs côtés',
};
String eventActivity(Json p) {
  final activity = p['activity'] ?? p['room']['activity'] ?? 'Personnalisé';
  return activity == 'Soirée repas' ? 'Soirée' : activity;
}

bool mealsEnabled(Json p) =>
    (p['mealService'] ?? p['room']['mealService'] ?? 'Oui') == 'Oui';

String eventSeatingSides(Json p) =>
    p['defaultSides'] ?? p['room']['defaultSides'] ?? 'Longs côtés';

void migrateEventSettings(Json p) {
  migrateLegacyProximity(p);
  if (![
    'activity',
    'mealService',
    'defaultSides',
  ].any((key) => p['room'].containsKey(key))) {
    return;
  }
  p['activity'] = eventActivity(p);
  p['mealService'] = mealsEnabled(p) ? 'Oui' : 'Non';
  p['defaultSides'] = eventSeatingSides(p);
  for (final key in ['activity', 'mealService', 'defaultSides']) {
    p['room'].remove(key);
  }
}

String rotateSeatingSide(String side, int degrees) {
  final index = seatingSideNames.indexOf(side);
  return index < 0 ? side : seatingSideNames[(index + degrees ~/ 90) % 4];
}

String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(999999)}';
double number(dynamic v, [double fallback = 0]) =>
    double.tryParse('$v'.replaceAll(',', '.')) ?? fallback;

/// Copy mutable containers while sharing immutable text, especially image data.
Json clone(Json v) {
  final active = Set<Object>.identity();
  dynamic copy(dynamic value) {
    if (value == null || value is String || value is bool) return value;
    if (value is num && value.isFinite) return value;
    if (value is! List && value is! Map) {
      throw JsonUnsupportedObjectError(value);
    }
    if (!active.add(value as Object)) throw JsonCyclicError(value);
    try {
      if (value is List) return [for (final item in value) copy(item)];
      final result = <String, dynamic>{};
      for (final entry in (value as Map).entries) {
        if (entry.key is! String) throw JsonUnsupportedObjectError(value);
        result[entry.key as String] = copy(entry.value);
      }
      return result;
    } finally {
      active.remove(value);
    }
  }

  return copy(v) as Json;
}

List<Json> rows(Json v, String key) => (v[key] as List).cast<Json>();

Json newProject(String name) => {
  'id': uid(),
  'joining': 'Aucun',
  'attendanceTarget': null,
  'name': name,
  'version': 1,
  'aisle': .9,
  'room': {
    'name': 'Salle principale',
    'alias': '',
    'address': '',
    'width': 12.0,
    'height': 9.0,
  },
  'rooms': <Json>[],
  'items': <Json>[],
  'types': <Json>[],
  'groups': <Json>[],
  'meals': ['Normal', 'Végétarien', 'Sans gluten', 'Ne mange pas'],
  'history': <Json>[],
  'retentionDays': 0,
};
Json demoProject() {
  final p = newProject('Repas associatif • démonstration');
  p['types'] = [
    {
      'id': 'rect',
      'name': 'Table 180',
      'shape': 'rectangle',
      'w': 1.8,
      'h': .8,
      'capacity': 6,
      'quantity': 12,
      'source': 'Salle',
      'enabled': true,
      'limit': 12,
      'seating': 'Chaises',
    },
    {
      'id': 'round',
      'name': 'Table ronde',
      'shape': 'cercle',
      'w': 1.5,
      'h': 1.5,
      'capacity': 6,
      'quantity': 2,
      'source': 'Emprunté',
      'enabled': true,
      'limit': 2,
      'seating': 'Chaises',
    },
    {
      'id': 'bench',
      'name': 'Banc 200',
      'shape': 'banc',
      'w': 2.0,
      'h': .35,
      'capacity': 3,
      'quantity': 8,
      'source': 'Propre',
      'enabled': true,
      'limit': 8,
      'seating': 'Bancs',
    },
  ];
  for (var i = 0; i < 6; i++) {
    rows(p, 'items').add({
      'id': uid(),
      'kind': 'table',
      'type': 'rect',
      'label': 'T${i + 1}',
      'shape': 'rectangle',
      'x': 1.0 + (i % 3) * 3.2,
      'y': 1.1 + (i ~/ 3) * 3.2,
      'w': 1.8,
      'h': .8,
      'capacity': 6,
      'fixed': false,
      'seating': 'Chaises',
      'sides': 'Longs côtés',
    });
  }
  rows(p, 'items').addAll([
    {
      'id': uid(),
      'kind': 'zone',
      'label': 'Cuisine',
      'shape': 'rectangle',
      'x': 9.8,
      'y': 6.4,
      'w': 2.0,
      'h': 2.2,
      'fixed': true,
    },
    {
      'id': uid(),
      'kind': 'entry',
      'label': 'Entrée PMR',
      'shape': 'rectangle',
      'x': 0.0,
      'y': 7.2,
      'w': 1.0,
      'h': 1.0,
      'fixed': true,
    },
    {
      'id': uid(),
      'kind': 'exit',
      'label': 'Sortie secours',
      'shape': 'rectangle',
      'x': 11.0,
      'y': .0,
      'w': 1.0,
      'h': .8,
      'fixed': true,
    },
  ]);
  rows(p, 'groups').addAll([
    {
      'id': uid(),
      'name': 'Camille (fictif)',
      'count': 12,
      'meal': 'Normal',
      'allergy': '',
      'needs': '',
      'companion': false,
      'alloc': <Json>[],
    },
    {
      'id': uid(),
      'name': 'Morgan (fictif)',
      'count': 4,
      'meal': 'Végétarien',
      'allergy': 'Exemple : noix',
      'needs': 'Fauteuil',
      'companion': true,
      'alloc': <Json>[],
    },
    {
      'id': uid(),
      'name': 'Alex (fictif)',
      'count': 3,
      'meal': 'Ne mange pas',
      'allergy': '',
      'needs': '',
      'companion': false,
      'alloc': <Json>[],
    },
  ]);
  return p;
}

List<Json> tables(Json p) =>
    rows(p, 'items').where(isSeatingFurniture).toList();
int occupancy(Json p, String id) => rows(p, 'groups').fold(
  0,
  (n, g) =>
      n +
      (g['alloc'] as List)
          .where((a) => a['table'] == id)
          .fold<int>(0, (s, a) => s + (a['count'] as int)),
);
bool overlaps(Json a, Json b, [double margin = 0]) =>
    isPlanAnnotation(a) ||
        isPlanAnnotation(b) ||
        isLayoutArea(a) ||
        isLayoutArea(b)
    ? false
    : number(a['angle']) != 0 || number(b['angle']) != 0
    ? rotatedOverlap(a, b, margin)
    : number(a['x']) < number(b['x']) + number(b['w']) + margin - .000001 &&
          number(a['x']) + number(a['w']) + margin > number(b['x']) + .000001 &&
          number(a['y']) < number(b['y']) + number(b['h']) + margin - .000001 &&
          number(a['y']) + number(a['h']) + margin > number(b['y']) + .000001;
double seatEnvelope(Json a) => a['kind'] == 'table' && a['capacity'] != 0
    ? adaptedPlaces(a).fold<double>(
        number(a['_seatDepth'], a['seating'] == 'Bancs' ? .4 : .55),
        (depth, place) => max(depth, number(place['depth'], 1.2)),
      )
    : 0;
List<Point<double>> roomPolygon(Json room) {
  final text = '${room['polygon'] ?? ''}'.trim();
  if (text.isEmpty) return [];
  final pts = text.split(';').map((pair) {
    final xy = pair.trim().split(',');
    if (xy.length != 2) {
      throw const FormatException('Contour : x,y ; x,y avec décimales à point');
    }
    final x = double.tryParse(xy[0]), y = double.tryParse(xy[1]);
    if (x == null ||
        y == null ||
        !x.isFinite ||
        !y.isFinite ||
        x < 0 ||
        y < 0 ||
        x > number(room['width']) ||
        y > number(room['height'])) {
      throw const FormatException('Point de contour hors dimensions');
    }
    return Point(x, y);
  }).toList();
  if (pts.length < 3) {
    throw const FormatException('Contour : au moins trois points');
  }
  return pts;
}

bool inside(Point<double> point, List<Point<double>> polygon) {
  var result = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i], b = polygon[j];
    if ((a.y > point.y) != (b.y > point.y) &&
        point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x) {
      result = !result;
    }
  }
  return result;
}

bool polygonFits(Json e, Json room) {
  final polygon = roomPolygon(room);
  if (polygon.isEmpty) return true;
  final x = number(e['x']),
      y = number(e['y']),
      w = number(e['w']),
      h = number(e['h']);
  for (var d = 0.0; d <= w; d += .05) {
    if (!inside(Point(x + d, y), polygon) ||
        !inside(Point(x + d, y + h), polygon)) {
      return false;
    }
  }
  for (var d = 0.0; d <= h; d += .05) {
    if (!inside(Point(x, y + d), polygon) ||
        !inside(Point(x + w, y + d), polygon)) {
      return false;
    }
  }
  return inside(Point(x + w, y + h), polygon);
}

Map<String, double> seatedEdges(Json a) {
  if (a['capacity'] == 0) return {};
  if (furnitureUse(a) != 'Places assises' ||
      a['kind'] != 'table' ||
      (a['shape'] == 'cercle' && a['sides'] != 'Un côté')) {
    return {};
  }
  final w = number(a['w']), h = number(a['h']);
  if (a['sides'] == 'Un côté') {
    final edge =
        const {
          'Haut': 'top',
          'Droite': 'right',
          'Bas': 'bottom',
          'Gauche': 'left',
        }[a['seatSide']] ??
        (w >= h ? 'bottom' : 'right');
    return {
      edge: ['left', 'right'].contains(edge) ? h : w,
    };
  }
  if (a['sides'] == 'Longs côtés') {
    return w >= h ? {'top': w, 'bottom': w} : {'left': h, 'right': h};
  }
  return {'top': w, 'bottom': w, 'left': h, 'right': h};
}

const joinGapSideNames = ['Les deux bords', 'Premier bord', 'Second bord'];

/// Missing means inherit; an explicit zero is a real override.
Json tableJoinSettings(Json p, Json t) {
  if (t['joinGap'] != null) return t;
  final type = rows(p, 'types').where((v) => v['id'] == t['type']).firstOrNull;
  if (type?['joinGap'] != null) return type!;
  return p;
}

double tableJoinEdgeGap(Json p, Json t, String edge) {
  if (t['_joinEdgeGaps'] is Map) return number(t['_joinEdgeGaps'][edge]);
  final settings = tableJoinSettings(p, t);
  final side = settings['joinGapSides'] ?? joinGapSideNames.first;
  final rotation =
      t['rotation'] as int? ?? (number(t['w']) < number(t['h']) ? 90 : 0);
  const edges = ['top', 'right', 'bottom', 'left'];
  final original = edges[(edges.indexOf(edge) - rotation ~/ 90) % 4];
  final first = original == 'left' || original == 'top';
  if (side == 'Premier bord' && !first || side == 'Second bord' && first) {
    return 0;
  }
  return number(settings['joinGap']);
}

double tableJoinDistance(Json p, Json a, String ae, Json b, String be) =>
    max(tableJoinEdgeGap(p, a, ae), tableJoinEdgeGap(p, b, be));

/// Applies a table's junction settings to its existing neighbours locally.
/// The chosen table stays anchored; only its collinear neighbours move.
/// A blocked proposal leaves every existing position intact.
String? applyTableJoinGapLocally(Json p, Json before, String id) {
  final current = tables(p).firstWhere((t) => t['id'] == id);
  final old = tables(before).firstWhere((t) => t['id'] == id);
  if (current['shape'] == 'cercle') return null;
  for (final key in ['x', 'y', 'w', 'h', 'rotation']) {
    if (current[key] != old[key]) return null;
  }
  final oldTables = tables(before)
      .where(
        (t) => t['unplacedByArrangement'] != true && t['shape'] != 'cercle',
      )
      .toList();
  final links = <(String, String, String, String)>[];
  bool near(double a, double b) => (a - b).abs() < .00001;
  for (var i = 0; i < oldTables.length; i++) {
    for (var j = i + 1; j < oldTables.length; j++) {
      final a = oldTables[i], b = oldTables[j];
      final sharedBlock =
          a['parcoursBlock'] != null &&
          a['parcoursBlock'] == b['parcoursBlock'];
      final joined =
          joinedEdges(before, a, b) ??
          joinedEdges(before, {...a, 'joinGap': 0.0}, {...b, 'joinGap': 0.0});
      if (!sharedBlock && joined == null && before['joining'] == 'Aucun') {
        continue;
      }
      final ax = number(a['x']),
          ay = number(a['y']),
          aw = number(a['w']),
          ah = number(a['h']);
      final bx = number(b['x']),
          by = number(b['y']),
          bw = number(b['w']),
          bh = number(b['h']);
      void add(String ae, String be, double gap) {
        if (joined == (ae, be) ||
            sharedBlock &&
                (near(gap, tableJoinDistance(before, a, ae, b, be)) ||
                    near(gap, 0))) {
          links.add((a['id'] as String, b['id'] as String, ae, be));
        }
      }

      if (min(ay + ah, by + bh) > max(ay, by) + .00001) {
        add('right', 'left', bx - ax - aw);
        add('left', 'right', ax - bx - bw);
      }
      if (min(ax + aw, bx + bw) > max(ax, bx) + .00001) {
        add('bottom', 'top', by - ay - ah);
        add('top', 'bottom', ay - by - bh);
      }
    }
  }
  final originals = {for (final t in oldTables) t['id'] as String: t};
  final translations = <String, Point<double>>{};
  for (final link in links.where((l) => l.$1 == id || l.$2 == id)) {
    final edge = link.$1 == id ? link.$3 : link.$4;
    final neighborId = link.$1 == id ? link.$2 : link.$1;
    final otherEdge = link.$1 == id ? link.$4 : link.$3;
    final neighbor = originals[neighborId]!;
    final horizontal = edge == 'left' || edge == 'right';
    final positive = edge == 'right' || edge == 'bottom';
    final actual = switch (edge) {
      'right' => number(neighbor['x']) - number(old['x']) - number(old['w']),
      'left' =>
        number(old['x']) - number(neighbor['x']) - number(neighbor['w']),
      'bottom' => number(neighbor['y']) - number(old['y']) - number(old['h']),
      _ => number(old['y']) - number(neighbor['y']) - number(neighbor['h']),
    };
    final gap = tableJoinDistance(
      p,
      current,
      edge,
      tables(p).firstWhere((t) => t['id'] == neighborId),
      otherEdge,
    );
    final delta = (gap - actual) * (positive ? 1 : -1);
    if (delta.abs() < .00001) continue;
    final cut =
        number(old[horizontal ? 'x' : 'y']) +
        (positive ? number(old[horizontal ? 'w' : 'h']) : 0);
    bool onSide(String node) {
      final t = originals[node]!;
      final start = number(t[horizontal ? 'x' : 'y']);
      final end = start + number(t[horizontal ? 'w' : 'h']);
      return positive ? start >= cut - .00001 : end <= cut + .00001;
    }

    final side = <String>{neighborId}, pending = <String>[neighborId];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      for (final l in links.where((l) => l.$1 == node || l.$2 == node)) {
        final sameAxis = horizontal
            ? ['left', 'right'].contains(l.$3)
            : ['top', 'bottom'].contains(l.$3);
        if (!sameAxis) continue;
        final next = l.$1 == node ? l.$2 : l.$1;
        if (next != id && onSide(next) && side.add(next)) pending.add(next);
      }
    }
    for (final node in side) {
      if (originals[node]!['fixed'] == true ||
          originals[node]!['capacity'] == 0) {
        return 'Écart enregistré. Une pièce fixée bloque l’ouverture de cette jonction ; aucune table n’a été déplacée.';
      }
      final offset = Point<double>(
        horizontal ? delta : 0,
        horizontal ? 0 : delta,
      );
      final previous = translations[node];
      if (previous == null) {
        translations[node] = offset;
      } else if (previous.distanceTo(offset) > .00001) {
        return 'Écart enregistré. Ces jonctions demandent des déplacements incompatibles ; aucune table n’a été déplacée.';
      }
    }
  }
  if (translations.isEmpty) return null;
  final candidate = clone(p);
  final moved = <Json>[];
  for (final t in tables(candidate)) {
    final offset = translations[t['id']];
    if (offset == null) continue;
    t['x'] = number(t['x']) + offset.x;
    t['y'] = number(t['y']) + offset.y;
    moved.add(t);
  }
  final items = rows(
    candidate,
    'items',
  ).where((i) => i['unplacedByArrangement'] != true).toList();
  final geometry = PlanGeometry(candidate, items);
  if (moved.any(
    (t) => !fits(candidate, t, items, passages: false, geometry: geometry),
  )) {
    return 'Écart enregistré. L’ouverture serait bloquée par un mur ou un autre objet ; aucune table n’a été déplacée.';
  }
  for (final t in tables(p)) {
    final offset = translations[t['id']];
    if (offset != null) {
      t['x'] = number(t['x']) + offset.x;
      t['y'] = number(t['y']) + offset.y;
    }
  }
  return 'Ouverture appliquée aux jonctions existantes, sans redisposition de la salle.';
}

List<(double, double)> tableJoinPositions(Json p, Json item, Json neighbor) {
  final x = number(neighbor['x']),
      y = number(neighbor['y']),
      w = number(neighbor['w']),
      h = number(neighbor['h']),
      iw = number(item['w']),
      ih = number(item['h']);
  return [
    (
      x + w + tableJoinDistance(p, neighbor, 'right', item, 'left'),
      y + (h - ih) / 2,
    ),
    (
      x - iw - tableJoinDistance(p, neighbor, 'left', item, 'right'),
      y + (h - ih) / 2,
    ),
    (
      x + (w - iw) / 2,
      y + h + tableJoinDistance(p, neighbor, 'bottom', item, 'top'),
    ),
    (
      x + (w - iw) / 2,
      y - ih - tableJoinDistance(p, neighbor, 'top', item, 'bottom'),
    ),
  ];
}

/// Centred junction accepts different dimensions; circles never join.
(String, String)? joinedEdges(Json p, Json a, Json b) {
  if (obliqueAngle(a) || obliqueAngle(b)) {
    final angle = number(a['angle']);
    final difference = (number(b['angle']) - angle) % 360;
    if (min(difference, 360 - difference) > .00001) return null;
    final r = angle * pi / 180;
    final dx =
        number(b['x']) +
        number(b['w']) / 2 -
        number(a['x']) -
        number(a['w']) / 2;
    final dy =
        number(b['y']) +
        number(b['h']) / 2 -
        number(a['y']) -
        number(a['h']) / 2;
    return joinedEdges(
      p,
      {...a, 'x': 0.0, 'y': 0.0, 'angle': 0.0},
      {
        ...b,
        'x':
            number(a['w']) / 2 + dx * cos(r) + dy * sin(r) - number(b['w']) / 2,
        'y':
            number(a['h']) / 2 - dx * sin(r) + dy * cos(r) - number(b['h']) / 2,
        'angle': 0.0,
      },
    );
  }
  final mode = p['joining'] ?? 'Aucun';
  if (mode == 'Aucun' ||
      a['kind'] != 'table' ||
      b['kind'] != 'table' ||
      a['shape'] == 'cercle' ||
      b['shape'] == 'cercle') {
    return null;
  }
  bool near(double x, double y) => (x - y).abs() < .00001;
  final ax = number(a['x']),
      ay = number(a['y']),
      aw = number(a['w']),
      ah = number(a['h']);
  final bx = number(b['x']),
      by = number(b['y']),
      bw = number(b['w']),
      bh = number(b['h']);
  (String, String)? contact;
  if (near(ay + ah / 2, by + bh / 2)) {
    if (near(ax + aw + tableJoinDistance(p, a, 'right', b, 'left'), bx)) {
      contact = ('right', 'left');
    }
    if (near(bx + bw + tableJoinDistance(p, b, 'right', a, 'left'), ax)) {
      contact = ('left', 'right');
    }
  }
  if (near(ax + aw / 2, bx + bw / 2)) {
    if (near(ay + ah + tableJoinDistance(p, a, 'bottom', b, 'top'), by)) {
      contact = ('bottom', 'top');
    }
    if (near(by + bh + tableJoinDistance(p, b, 'bottom', a, 'top'), ay)) {
      contact = ('top', 'bottom');
    }
  }
  if (contact == null) return null;
  bool allowed(Json t, String edge) {
    if (mode == 'Les deux') return true;
    final w = number(t['w']), h = number(t['h']);
    if (near(w, h)) return true;
    final edgeLength = ['left', 'right'].contains(edge) ? h : w;
    return mode == 'Petits côtés'
        ? edgeLength == min(w, h)
        : edgeLength == max(w, h);
  }

  return allowed(a, contact.$1) && allowed(b, contact.$2) ? contact : null;
}

const wallModes = [
  'Aucun',
  'Mur gauche',
  'Mur droit',
  'Mur haut',
  'Mur bas',
  'Gauche + droit',
  'Haut + bas',
  'Tous les murs',
];
Set<String> wallSides(Json p) {
  if (roomPolygon(p['room']).isNotEmpty &&
      p['wallSupport'] != 'Tous les murs') {
    return {};
  }
  return switch (p['wallSupport'] ?? 'Aucun') {
    'Mur gauche' => {'left'},
    'Mur droit' => {'right'},
    'Mur haut' => {'top'},
    'Mur bas' => {'bottom'},
    'Gauche + droit' || 'Gauche + droit / allée centrale' => {'left', 'right'},
    'Haut + bas' || 'Haut + bas / allée centrale' => {'top', 'bottom'},
    'Tous les murs' => {'left', 'right', 'top', 'bottom'},
    _ => {},
  };
}

Set<String> tableWallSides(Json p, Json table) {
  final allowed = wallSides(p);
  if (parcoursActive(p)) {
    final w = number(table['w']), h = number(table['h']);
    final ends = (w - h).abs() < .00001
        ? (['Haut', 'Bas'].contains(table['seatSide'])
              ? <String>{'left', 'right'}
              : <String>{'top', 'bottom'})
        : w > h
        ? <String>{'left', 'right'}
        : <String>{'top', 'bottom'};
    allowed.retainAll(ends);
    allowed.removeAll(seatedEdges(table).keys);
  }
  return allowed;
}

Set<String> wallEdges(Json p, Json t) {
  p = layoutContext(p, t);
  if (obliqueAngle(t)) return {};
  if (t['kind'] != 'table' || t['shape'] == 'cercle') return {};
  final room = p['room'];
  final boundary = p['_layoutBounds'] as Map?;
  final left = number(boundary?['x']), top = number(boundary?['y']);
  final right = boundary == null
      ? number(room['width'])
      : left + number(boundary['w']);
  final bottom = boundary == null
      ? number(room['height'])
      : top + number(boundary['h']);
  final allowed = tableWallSides(p, t);
  return allowed
      .where(
        (edge) => switch (edge) {
          'left' => (number(t['x']) - left).abs() < .00001,
          'right' => (number(t['x']) + number(t['w']) - right).abs() < .00001,
          'top' => (number(t['y']) - top).abs() < .00001,
          _ => (number(t['y']) + number(t['h']) - bottom).abs() < .00001,
        },
      )
      .toSet();
}

class PlanGeometry {
  final Json project;
  final List<Json> items;
  final blocked = <String, Set<String>>{};
  final parents = <String, String>{};
  late final _pmrIds = <String>{
    for (final g in (project['groups'] as List? ?? const []).cast<Json>())
      if (g['waiting'] != true &&
          !isStandBooking(g) &&
          (g['alloc'] as List? ?? []).isNotEmpty)
        for (final e in groupTablePeople(g).entries)
          if (e.value.any((i) => (individualSeat(g, i)['need'] ?? '') != ''))
            e.key,
  };
  bool hasPmr(Json t) =>
      adaptedPlaces(t).isNotEmpty || _pmrIds.contains(t['id']);
  // Extend an immutable placement prefix. Only the new edges can change.
  PlanGeometry.withItem(PlanGeometry base, Json item)
    : project = base.project,
      items = [...base.items, item] {
    parents.addAll(base.parents);
    blocked.addAll(base.blocked);
    final id = item['id'] as String;
    parents[id] = id;
    blocked[id] = wallEdges(project, item);
    if (item['kind'] != 'table' || (project['joining'] ?? 'Aucun') == 'Aucun') {
      return;
    }
    for (final other in base.items) {
      if (other['kind'] != 'table') continue;
      final contact = joinedEdges(project, other, item);
      if (contact == null) continue;
      final key = other['id'] as String;
      blocked[key] = {...blocked[key]!, contact.$1};
      blocked[id]!.add(contact.$2);
      parents[root(key)] = root(id);
    }
  }
  PlanGeometry(this.project, this.items) {
    for (final i in items) {
      parents[i['id']] = i['id'];
      blocked[i['id']] = wallEdges(project, i);
    }
    if ((project['joining'] ?? 'Aucun') == 'Aucun') return;
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        final a = items[i], b = items[j], contact = joinedEdges(project, a, b);
        if (contact != null) {
          blocked[a['id']]!.add(contact.$1);
          blocked[b['id']]!.add(contact.$2);
          parents[root(a['id'])] = root(b['id']);
        }
      }
    }
  }
  String root(String id) {
    final parent = parents[id];
    if (parent == null || parent == id) return id;
    return parents[id] = root(parent);
  }

  bool sameAssembly(Json a, Json b) => root(a['id']) == root(b['id']);
  // Ignore a gap only when samples lie in furniture or its configured junctions.
  // A free narrow gap between arms of a U-shaped assembly still requires an aisle.
  bool internalContact(Json a, Json b) {
    if (joinedEdges(project, a, b) != null) return true;
    if (parcoursInternalContact(project, a, b)) return true;
    if (!sameAssembly(a, b)) return false;
    Json Function(Json) align = (item) => item;
    if (obliqueAngle(a) || obliqueAngle(b)) {
      if (((number(a['angle']) - number(b['angle'])) % 360).abs() > .00001) {
        return false;
      }
      final r = number(a['angle']) * pi / 180;
      align = (item) {
        final x = number(item['x']) + number(item['w']) / 2;
        final y = number(item['y']) + number(item['h']) / 2;
        return {
          ...item,
          'x': x * cos(r) + y * sin(r) - number(item['w']) / 2,
          'y': -x * sin(r) + y * cos(r) - number(item['h']) / 2,
          'angle': 0.0,
        };
      };
      a = align(a);
      b = align(b);
    }
    final ax = number(a['x']),
        ay = number(a['y']),
        aw = number(a['w']),
        ah = number(a['h']);
    final bx = number(b['x']),
        by = number(b['y']),
        bw = number(b['w']),
        bh = number(b['h']);
    final gapX = max(0.0, max(ax, bx) - min(ax + aw, bx + bw));
    final gapY = max(0.0, max(ay, by) - min(ay + ah, by + bh));
    if (gapX < .00001 && gapY < .00001) return true;
    Point<double> start, end;
    if (gapX > 0 && gapY == 0) {
      final y = (max(ay, by) + min(ay + ah, by + bh)) / 2;
      start = Point(ax < bx ? ax + aw : bx + bw, y);
      end = Point(max(ax, bx), y);
    } else if (gapY > 0 && gapX == 0) {
      final x = (max(ax, bx) + min(ax + aw, bx + bw)) / 2;
      start = Point(x, ay < by ? ay + ah : by + bh);
      end = Point(x, max(ay, by));
    } else {
      return false;
    }
    final assembly = items
        .where((i) => i['kind'] == 'table' && root(i['id']) == root(a['id']))
        .map(align)
        .toList();
    final occupied = <Json>[...assembly];
    for (var i = 0; i < assembly.length; i++) {
      for (var j = i + 1; j < assembly.length; j++) {
        final u = assembly[i], v = assembly[j];
        final edges = joinedEdges(project, u, v);
        if (edges == null) continue;
        final horizontal = ['left', 'right'].contains(edges.$1);
        final left = horizontal
            ? min(
                number(u['x']) + number(u['w']),
                number(v['x']) + number(v['w']),
              )
            : max(number(u['x']), number(v['x']));
        final right = horizontal
            ? max(number(u['x']), number(v['x']))
            : min(
                number(u['x']) + number(u['w']),
                number(v['x']) + number(v['w']),
              );
        final top = horizontal
            ? max(number(u['y']), number(v['y']))
            : min(
                number(u['y']) + number(u['h']),
                number(v['y']) + number(v['h']),
              );
        final bottom = horizontal
            ? min(
                number(u['y']) + number(u['h']),
                number(v['y']) + number(v['h']),
              )
            : max(number(u['y']), number(v['y']));
        occupied.add({
          'x': left,
          'y': top,
          'w': right - left,
          'h': bottom - top,
        });
      }
    }
    for (var n = 1; n < 20; n++) {
      final x = start.x + (end.x - start.x) * n / 20,
          y = start.y + (end.y - start.y) * n / 20;
      if (!occupied.any(
        (i) =>
            x >= number(i['x']) - .000001 &&
            x <= number(i['x']) + number(i['w']) + .000001 &&
            y >= number(i['y']) - .000001 &&
            y <= number(i['y']) + number(i['h']) + .000001,
      )) {
        return false;
      }
    }
    return true;
  }

  Json view(Json table) => obliqueSeatingView(
    project,
    comfortTable(project, table, blocked[table['id']] ?? {}),
    blocked[table['id']] ?? {},
  );
  Json bounds(Json a) => envelope(view(a), blocked[a['id']] ?? {});
  int capacity(Json t) {
    if (furnitureUse(t) != 'Places assises') return 0;
    if (t['kind'] != 'table') return autonomousCapacity(project, t);
    t = view(t);
    if (t['_obliqueSeatPositions'] is List) {
      return (t['_obliqueSeatPositions'] as List).length;
    }
    final base = baseCapacity(t);
    final extra =
        t['_requiredSeatLoss'] as int? ??
        _seatLoss(t, blocked: blocked[t['id']] ?? {});
    return max(0, base - extra);
  }

  int baseCapacity(Json t) {
    if (furnitureUse(t) != 'Places assises') return 0;
    if (t['kind'] != 'table') return autonomousCapacity(project, t);
    t = view(t);
    final base = ordinaryCapacity(t, blocked[t['id']] ?? {});
    return project['comfort'] == null
        ? base
        : min(base, comfortableCapacity(t));
  }
}

int ordinaryCapacity(Json t, Set<String> removed) {
  final declared = t['capacity'] as int;
  final seated = seatedEdges(t);
  final total = seated.values.fold<double>(0, (s, n) => s + n);
  final remaining = seated.entries.where((e) => !removed.contains(e.key));
  if (total == 0 || !seated.keys.any(removed.contains)) return declared;
  final length = remaining.fold<double>(0, (s, e) => s + e.value);
  final comfortable = remaining.fold<int>(
    0,
    (s, e) => s + (e.value / number(t['_seatWidth'], .6) + .000001).floor(),
  );
  return min(
    declared,
    min((declared * length / total + .000001).floor(), comfortable),
  );
}

int effectiveCapacity(Json p, Json t, [PlanGeometry? geometry]) =>
    (geometry ?? PlanGeometry(p, rows(p, 'items'))).capacity(t);

Json envelope(Json a, [Set<String> blocked = const {}]) {
  final m = a['kind'] == 'table' && a['capacity'] != 0
      ? number(a['_seatDepth'], a['seating'] == 'Bancs' ? .4 : .55)
      : 0.0;
  final edges = seatedEdges(a);
  final adapted = <String, double>{};
  if (a['kind'] == 'table' && adaptedPlaces(a).isNotEmpty) {
    final extra =
        a['_requiredSeatLoss'] as int? ?? _seatLoss(a, blocked: blocked);
    final positions = placeLabelPositions(
      a,
      max(
        0,
        min(
              ordinaryCapacity(a, blocked),
              a['_comfortView'] == true
                  ? comfortableCapacity(a)
                  : a['capacity'] as int,
            ) -
            extra,
      ),
      blocked,
    );
    for (final place in adaptedPlaces(a)) {
      final slot = place['slot'] as int;
      if (slot < 0 || slot >= positions.length) continue;
      final point = positions[slot];
      final edge = point.x < 0
          ? 'left'
          : point.x > number(a['w'])
          ? 'right'
          : point.y < 0
          ? 'top'
          : 'bottom';
      adapted[edge] = max(adapted[edge] ?? m, number(place['depth'], 1.2));
    }
  }
  double margin(String edge) => blocked.contains(edge)
      ? 0
      : (a['shape'] == 'cercle' && a['sides'] != 'Un côté') ||
            edges.containsKey(edge)
      ? adapted[edge] ?? m
      : 0;
  final left = margin('left'),
      right = margin('right'),
      top = margin('top'),
      bottom = margin('bottom');
  return {
    if (adapted.isNotEmpty) '_pmrEdges': adapted.keys.toList(),
    ...a,
    'x': number(a['x']) - left,
    'y': number(a['y']) - top,
    'w': number(a['w']) + left + right,
    'h': number(a['h']) + top + bottom,
  };
}

/// Local furniture sides, independent of rotation and of actual neighbours.
/// A permitted junction can touch a barrier, but never cross its footprint.
bool barrierContactAllowed(Json p, Json table, String edge) {
  if (table['shape'] == 'cercle') return false;
  final mode = p['joining'] ?? 'Aucun';
  if (mode == 'Aucun') return false;
  if (mode == 'Les deux') return true;
  final w = number(table['w']), h = number(table['h']);
  final length = ['left', 'right'].contains(edge) ? h : w;
  return mode == 'Petits côtés' ? length == min(w, h) : length == max(w, h);
}

bool isComfortBarrier(Json item) =>
    !isPlanAnnotation(item) &&
    !isLayoutArea(item) &&
    item['parcoursBuffer'] != true &&
    item['_comfortReserved'] != true &&
    (!isSeatingFurniture(item) || item['kind'] == 'other');

// Junctions between tables must not consume the public space around a zone.
bool _needsZonePassage(Json p, Json zone) {
  if (zone['kind'] != 'zone' ||
      isLayoutArea(zone) ||
      zone['mainAisle'] == 'Oui' ||
      parcoursZoneTraversable(zone) ||
      zone['stage'] == 'Oui' ||
      (zone['id'] != null && zone['id'] == p['arrangementAisle']) ||
      _aisleLabel.hasMatch('${zone['label']}'.trim())) {
    return false;
  }
  if (zone['stage'] != 'Non' &&
      (stageName('${zone['label']}') ||
          zone['id'] == p['audienceSettings']?['scene'])) {
    return preferredStage(p)?['id'] != zone['id'];
  }
  return true;
}

/// Space occupied by seats and circulation, rotated with the table. Unlike
/// wall support, permitted junction sides do not depend on the barrier's layer.
Json barrierComfortBounds(Json p, Json table, [Json? barrier]) {
  p = layoutContext(p, table);
  final stand =
      furnitureUse(table) == furnitureUses[1] ||
      (p['arrangementMode'] == 'Parcours' &&
          table['usage'] != 'Places assises');
  final c = eventComfort(p);
  final seats = envelope(comfortTable(p, table));
  final traversable =
      barrier?['kind'] == 'zone' &&
      (barrier?['mainAisle'] == 'Oui' || parcoursZoneTraversable(barrier!));
  final zonePassage = barrier != null && _needsZonePassage(p, barrier);
  final gap = barrier == null ? 0.0 : stagePassage(barrier);
  final relativeAngle = gap > 0
      ? (number(barrier?['angle']) - number(table['angle'])) * pi / 180
      : 0.0;
  final acrossX =
      gap > 0 &&
      ((number(barrier?['h']) > number(barrier?['w'])) !=
          (cos(relativeAngle).abs() < sin(relativeAngle).abs()));
  double reserve(String edge) {
    final pmr = (seats['_pmrEdges'] as List? ?? []).contains(edge);
    final joinable = !pmr && barrierContactAllowed(p, table, edge);
    if (joinable && !zonePassage) return 0;
    if (stand && !traversable) {
      return max(
        number(c['parcoursWallGap']),
        max(eventExhibitorGap(p) / 2, tableCirculation(p, table)),
      );
    }
    final depth = switch (edge) {
      'left' => number(table['x']) - number(seats['x']),
      'right' =>
        number(seats['x']) +
            number(seats['w']) -
            number(table['x']) -
            number(table['w']),
      'top' => number(table['y']) - number(seats['y']),
      _ =>
        number(seats['y']) +
            number(seats['h']) -
            number(table['y']) -
            number(table['h']),
    };
    if (joinable) return max(0.0, depth) + eventCirculation(p);
    return traversable
        ? depth
        : max(eventWallGap(p), depth + eventCirculation(p, pmr: pmr));
  }

  final left = max(reserve('left'), acrossX ? gap : 0.0),
      right = max(reserve('right'), acrossX ? gap : 0.0);
  final top = max(reserve('top'), acrossX ? 0.0 : gap),
      bottom = max(reserve('bottom'), acrossX ? 0.0 : gap);
  final w = number(table['w']) + left + right;
  final h = number(table['h']) + top + bottom;
  final dx = (right - left) / 2, dy = (bottom - top) / 2;
  final angle = number(table['angle']) * pi / 180;
  return {
    ...table,
    'x':
        number(table['x']) +
        number(table['w']) / 2 +
        dx * cos(angle) -
        dy * sin(angle) -
        w / 2,
    'y':
        number(table['y']) +
        number(table['h']) / 2 +
        dx * sin(angle) +
        dy * cos(angle) -
        h / 2,
    'w': w,
    'h': h,
  };
}

// The doorway is projected onto its closest wall, as in the 3D view.
// Reserve the entire swing width for either hinge, then the free aisle.
Json? doorAccessSpace(Json p, Json door) {
  if (door['kind'] != 'door') return null;
  final existing = (p['_doorSpaces'] as Map?)?[door['id']];
  if (existing is Json) return existing;
  return doorPlanGeometry(p, door)?.clearance;
}

typedef DoorSwing = ({
  Point<double> hinge,
  double radius,
  double start,
  double sweep,
});
typedef DoorPlanGeometry = ({Json clearance, DoorSwing? swing});

// Left and right are seen from inside the room, facing the door.
// The wall's first endpoint depends on the winding of the room outline.
bool? doorHingeAtStart(Json door, {required bool clockwise}) {
  final opening = door['opening'];
  if (opening is! String || !doorOpenings.skip(1).contains(opening)) {
    return null;
  }
  return opening.endsWith('gauche') == clockwise;
}

DoorPlanGeometry? doorPlanGeometry(Json p, Json door) {
  if (door['kind'] != 'door') return null;
  final pmr = door['doorPmr'] == 'Oui';
  if (!pmr && !doorOpenings.skip(1).contains(door['opening'])) return null;
  final room = p['room'] as Json;
  final w = number(room['width']), h = number(room['height']);
  final walls = roomPolygon(room);
  if (walls.isEmpty) {
    walls.addAll([
      const Point(0.0, 0.0),
      Point(w, 0.0),
      Point(w, h),
      Point(0.0, h),
    ]);
  }
  final center = Point(
    number(door['x']) + number(door['w']) / 2,
    number(door['y']) + number(door['h']) / 2,
  );
  var dist = double.infinity, area = 0.0;
  var axis = const Point(1.0, 0.0), origin = center;
  for (var j = 0; j < walls.length; j++) {
    final a = walls[j], b = walls[(j + 1) % walls.length], edge = b - a;
    area += a.x * b.y - b.x * a.y;
    if (edge.magnitude < .000001) continue;
    final dir = edge * (1 / edge.magnitude), delta = center - a;
    final pt =
        a +
        dir * ((delta.x * dir.x + delta.y * dir.y).clamp(0.0, edge.magnitude));
    final distance = pt.distanceTo(center);
    if (distance < dist) {
      dist = distance;
      axis = dir;
      origin = pt;
    }
  }
  final theta = atan2(axis.y, axis.x);
  final angle = theta - number(door['angle']) * pi / 180;
  final leaf =
      number(door['w']) * cos(angle).abs() +
      number(door['h']) * sin(angle).abs();
  final free = pmr
      ? max(
          eventCirculation(p),
          p['comfort'] == null
              ? number(comfortableDefaults(p)['pmrAisleWidth'])
              : eventCirculation(p, pmr: true),
        )
      : eventCirculation(p);
  final depth =
      free + ('${door['opening']}'.startsWith('Intérieur') ? leaf : 0.0);
  final width = max(leaf, free);
  final mid =
      origin + Point(-axis.y, axis.x) * (area >= 0 ? depth / 2 : -depth / 2);
  DoorSwing? swing;
  final hingeAtStart = doorHingeAtStart(door, clockwise: area >= 0);
  if (hingeAtStart != null) {
    final opening = door['opening'] as String;
    final side = opening.endsWith('gauche') ? 1.0 : -1.0;
    final direction = hingeAtStart ? 1.0 : -1.0;
    swing = (
      hinge: origin - axis * (direction * leaf / 2),
      radius: leaf,
      start: theta + (direction < 0 ? pi : 0),
      sweep: side * (opening.startsWith('Intérieur') ? pi / 2 : -pi / 2),
    );
  }
  return (
    swing: swing,
    clearance: <String, dynamic>{
      'kind': 'obstacle',
      'shape': 'rectangle',
      'x': mid.x - width / 2,
      'y': mid.y - depth / 2,
      'w': width,
      'h': depth,
      'angle': theta * 180 / pi,
    },
  );
}

bool doorAccessConflict(Json p, Json item, Json door) {
  if (door['kind'] != 'door' || !isSeatingFurniture(item)) return false;
  final space = doorAccessSpace(p, door);
  if (space == null) return false;
  final body =
      item['kind'] == 'table' && furnitureUse(item) == furnitureUses.first
      ? envelope(comfortTable(p, item))
      : item;
  return rotatedOverlap(body, space) || rotatedOverlap(body, door);
}

bool barrierComfortConflict(Json p, Json table, Json barrier) =>
    barrier['kind'] == 'door' &&
        (barrier['doorPmr'] == 'Oui' ||
            doorOpenings.skip(1).contains(barrier['opening']))
    ? doorAccessConflict(p, table, barrier)
    : table['kind'] == 'table' &&
          furnitureUse(table) != 'Service' &&
          table['id'] != barrier['id'] &&
          isComfortBarrier(barrier) &&
          rotatedOverlap(barrierComfortBounds(p, table, barrier), barrier);

bool fits(
  Json p,
  Json a,
  List<Json> others, {
  bool passages = true,
  PlanGeometry? geometry,
}) {
  p = layoutContext(p, a);
  if (others.any((b) => barrierComfortConflict(p, a, b))) return false;
  if (a['kind'] == 'table' &&
      (number(a['angle']) != 0 || p['arrangementMode'] == 'Oblique')) {
    return obliqueTableFits(p, a, others);
  }
  if (a['audienceLayout'] == true || number(a['angle']) != 0) {
    return audienceFits(p, a, others);
  }
  final geo =
      geometry ??
      PlanGeometry(p, [...others.where((i) => i['id'] != a['id']), a]);
  final e = geo.bounds(a), room = p['room'] as Json;
  if (!polygonFits(e, room)) return false;
  if (!wallClearanceFits(p, a)) return false;
  const epsilon = .0000001;
  if (number(e['x']) < -epsilon ||
      number(e['y']) < -epsilon ||
      number(e['x']) + number(e['w']) > number(room['width']) + epsilon ||
      number(e['y']) + number(e['h']) > number(room['height']) + epsilon) {
    return false;
  }
  return !others
      .where((b) => b['id'] != a['id'] && !isPlanAnnotation(b))
      .any(
        (b) =>
            overlaps(a, b) ||
            (isSeatingFurniture(a) &&
                isSeatingFurniture(b) &&
                (a['kind'] != 'table' || b['kind'] != 'table') &&
                overlaps(a, b, number(eventComfort(p)['chairGap'], .1))) ||
            (a['kind'] == 'table' &&
                b['kind'] == 'table' &&
                passages &&
                overlaps(a, b, tablePassageGap(p, a, b, geo)) &&
                !geo.internalContact(a, b)),
      );
}

(double, double, double, double) _wallMargins(Json p, Json table) {
  final gap = furnitureUse(table) == furnitureUses[1]
      ? number(eventComfort(p)['parcoursWallGap'])
      : eventWallGap(p);
  final allowed = table['shape'] == 'cercle'
      ? <String>{}
      : tableWallSides(p, table);
  final envelopeBounds = envelope(comfortTable(p, table));
  double reserve(String edge) {
    final pmr = (envelopeBounds['_pmrEdges'] as List? ?? []).contains(edge);
    if (!pmr && allowed.contains(edge)) return 0;
    if (p['comfort'] == null) return gap;
    final seat = switch (edge) {
      'left' => number(table['x']) - number(envelopeBounds['x']),
      'right' =>
        number(envelopeBounds['x']) +
            number(envelopeBounds['w']) -
            number(table['x']) -
            number(table['w']),
      'top' => number(table['y']) - number(envelopeBounds['y']),
      _ =>
        number(envelopeBounds['y']) +
            number(envelopeBounds['h']) -
            number(table['y']) -
            number(table['h']),
    };
    if (!pmr && seat > .000001 && compactChairWall(p, table)) {
      return seat + number(eventComfort(p)['wallChairClearance']);
    }
    return max(
      gap,
      seat == 0
          ? 0
          : seat +
                (p['arrangementMode'] == 'Parcours'
                    ? 0
                    : eventCirculation(p, pmr: pmr)),
    );
  }

  return (reserve('left'), reserve('right'), reserve('top'), reserve('bottom'));
}

bool wallClearanceFits(Json p, Json table) {
  p = layoutContext(p, table);
  if (table['kind'] == 'table' &&
      (number(table['angle']) != 0 || p['arrangementMode'] == 'Oblique')) {
    return obliqueTableFits(p, table, []);
  }
  if (table['kind'] != 'table' || furnitureUse(table) == 'Service') return true;
  final (left, right, top, bottom) = _wallMargins(p, table);
  final bounds = {
    ...table,
    'x': number(table['x']) - left,
    'y': number(table['y']) - top,
    'w': number(table['w']) + left + right,
    'h': number(table['h']) + top + bottom,
  };
  final room = p['room'];
  const epsilon = .0000001;
  return number(bounds['x']) >= -epsilon &&
      number(bounds['y']) >= -epsilon &&
      number(bounds['x']) + number(bounds['w']) <=
          number(room['width']) + epsilon &&
      number(bounds['y']) + number(bounds['h']) <=
          number(room['height']) + epsilon &&
      polygonFits(bounds, room);
}

bool tableOutsideRoom(Json p, Json table) {
  if (number(table['angle']) != 0) return !obliqueInsideRoom(p, table);
  const epsilon = .0000001;
  final room = p['room'] as Json;
  return number(table['x']) < -epsilon ||
      number(table['y']) < -epsilon ||
      number(table['x']) + number(table['w']) >
          number(room['width']) + epsilon ||
      number(table['y']) + number(table['h']) >
          number(room['height']) + epsilon ||
      !polygonFits(table, room);
}

bool unplacedTable(Json p, Json table) =>
    table['unplacedByArrangement'] == true &&
    (number(table['x']) >= number(p['room']['width']) ||
        number(table['y']) >= number(p['room']['height']));

int comfortableCapacity(Json t) {
  if (t['capacity'] == 0) return 0;
  if (t['sides'] == 'Un côté') {
    return seatedEdges(t).values.fold<int>(
      0,
      (sum, length) =>
          sum + (length / number(t['_seatWidth'], .6) + .000001).floor(),
    );
  }
  if (t['shape'] == 'cercle') {
    return (pi * number(t['w']) / number(t['_seatWidth'], .6) + .000001)
        .floor();
  }
  return (max(number(t['w']), number(t['h'])) / number(t['_seatWidth'], .6) +
                  .000001)
              .floor() *
          2 +
      (t['sides'] == 'Tous côtés'
          ? (min(number(t['w']), number(t['h'])) / number(t['_seatWidth'], .6) +
                        .000001)
                    .floor() *
                2
          : 0);
}

List<String> issues(Json p) => _preparationChecks(p).$1;
(List<String>, List<PreparationFinding>) planDiagnostics(Json p) {
  final checks = _preparationChecks(p);
  return (checks.$1, checks.$3);
}

List<String> preparationNotes(Json p) => _preparationChecks(p).$2;

class PreparationFinding {
  final bool important;
  final String? repair;
  final double? measured, requiredGap;
  final String title;
  final List<String> itemIds;
  final String? ignoreKey;
  final bool ignored;
  const PreparationFinding(
    this.title, {
    this.itemIds = const [],
    this.ignoreKey,
    this.ignored = false,
    this.important = false,
    this.repair,
    this.measured,
    this.requiredGap,
  });
  bool get canIgnore => ignoreKey != null;
}

List<PreparationFinding> preparationFindings(Json p) =>
    _preparationChecks(p).$3;

String? ignorableOverlapKey(Json a, Json b) {
  if (isSeatingFurniture(a) || isSeatingFurniture(b)) return null;
  bool access(Json i) => ['entry', 'exit', 'door'].contains(i['kind']);
  // An obstacle in an access is a real obstruction, even without furniture.
  if (access(a) && b['kind'] == 'obstacle' ||
      access(b) && a['kind'] == 'obstacle') {
    return null;
  }
  final pair = [a, b]..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
  return jsonEncode([
    'object-overlap',
    for (final item in pair)
      [
        for (final key in [
          'id',
          'kind',
          'x',
          'y',
          'w',
          'h',
          'angle',
          'shape',
          'zoneExclusion',
        ])
          item[key],
      ],
  ]);
}

void setPreparationIgnored(Json p, String key, bool ignored) {
  final findings = preparationFindings(p);
  if (!findings.any((f) => f.ignoreKey == key && f.canIgnore)) {
    throw const FormatException('Ce contrôle ne peut pas être ignoré.');
  }
  final current = findings
      .where((f) => f.canIgnore)
      .map((f) => f.ignoreKey)
      .toSet();
  final saved = (p['ignoredPreparationChecks'] as List? ?? [])
      .cast<String>()
      .where(current.contains)
      .toSet();
  if (ignored) {
    saved.add(key);
  } else {
    saved.remove(key);
  }
  p['ignoredPreparationChecks'] = saved
      .toList()
      .reversed
      .take(1000)
      .toList()
      .reversed
      .toList();
}

(List<String>, List<String>, List<PreparationFinding>) _preparationChecks(
  Json p,
) {
  final result = <String>[];
  final notes = <String>[];
  final targets = <int, List<String>>{};
  final advisoryIndices = <int, PreparationFinding>{};
  final repairs = <int, String>{};
  final critical = <int>{};
  final ignoredFindings = <PreparationFinding>[];
  final ignoredKeys = (p['ignoredPreparationChecks'] as List? ?? []).toSet();
  final items = physicalPlanItems(p);
  final geo = PlanGeometry(p, items);
  result.addAll(parcoursWarnings(p));
  result.addAll(layoutAreaWarnings(p));
  for (final g in rows(p, 'groups')) {
    final error = childChairReservationError(p, g);
    if (error != null) result.add('${g['name']} : $error');
  }
  for (final t in tables(p)) {
    final start = result.length;
    if (unplacedTable(p, t)) {
      targets[start] = [t['id']];
      result.add(
        p['arrangementMode'] == 'Oblique' && t['obliqueUnplacedReason'] != null
            ? t['obliqueUnplacedReason'] as String
            : parcoursActive(p) && t['parcoursUnplacedReason'] != null
            ? '${t['label']} : hors salle, ${t['parcoursUnplacedReason']}. Revoir les réglages du parcours ou le mobilier.'
            : '${t['label']} : hors salle, pas assez de place pour disposer toutes les tables. Réduire le nombre de tables ou revoir les dimensions et les passages.',
      );
      continue;
    }
    if (!fits(p, t, [], passages: false, geometry: geo)) {
      critical.add(result.length);
      result.add(
        !wallClearanceFits(p, t)
            ? compactChairWall(p, t)
                  ? '${t['label']} : dégagement au mur insuffisant. Vérifier les assises et les passages côté mur.'
                  : '${t['label']} : dégagement au mur insuffisant (au moins ${eventWallGap(p).toStringAsFixed(2)} m sans appui autorisé). Décaler la table.'
            : '${t['label']} : assises hors salle. Décaler la table.',
      );
    }
    // Comfort is an indicative model recommendation, independent of occupancy.
    // Capacity and geometry violations remain actionable checks below.
    if (t['kind'] == 'table' &&
        furnitureUse(t) == furnitureUses.first &&
        t['capacity'] > comfortableCapacity(geo.view(t))) {
      notes.add(
        '${t['label']} : capacité définie ${t['capacity']}, repère de confort ${comfortableCapacity(geo.view(t))} places (${(number(eventComfort(p)['seatWidth']) * 100).toStringAsFixed(0)} cm/place, indicatif).',
      );
    }
    final capacity = geo.capacity(t);
    final lost = number(geo.view(t)['_obliqueSeatLoss']).toInt();
    if (lost > 0) {
      notes.add(
        '${t['label']} : $lost place(s) bloquée(s) au mur par l’inclinaison ; $capacity places utilisables.',
      );
    }
    if (t['kind'] == 'table' &&
        furnitureUse(t) == furnitureUses.first &&
        capacity < t['capacity']) {
      notes.add(
        '${t['label']} : ${p['comfort'] != null
            ? 'réglages de confort et places adaptées'
            : adaptedPlaces(t).isEmpty
            ? 'jonction sans assises'
            : 'espace adapté et faces sans assises'} ; $capacity places utilisables sur ${t['capacity']} déclarées.',
      );
    }
    if (occupancy(p, t['id']) > capacity) {
      repairs[result.length] = 'allocation';
      result.add(
        '${t['label']} : capacité utilisable dépassée ($capacity). Réattribuer des places.',
      );
    }
    final people = tablePeople(p, t, geo);
    final positions = placeLabelPositions(
      geo.view(t),
      capacity,
      geo.blocked[t['id']] ?? {},
    );
    for (final place in adaptedPlaces(t)) {
      if (place['slot'] >= capacity) {
        result.add(
          '${t['label']} : emplacement adapté devenu inutilisable. Revoir les places adaptées.',
        );
      }
    }
    for (var slot = 0; slot < people.length; slot++) {
      final person = people[slot];
      if (person == null) continue;
      final seat = person['seat'];
      if (seat['need'] == 'Fauteuil' &&
          t['kind'] != 'pmr' &&
          !adaptedPlaces(geo.view(t)).any((place) => place['slot'] == slot)) {
        result.add(
          '${t['label']} place ${slot + 1} : prévoir un emplacement adapté pour ${person['group']['name']}.',
        );
      }
      final wanted = seat['table'] == t['id']
          ? int.tryParse('${seat['slot']}')
          : null;
      if (wanted != null && wanted != slot) {
        result.add(
          '${t['label']} : emplacement demandé indisponible pour ${person['group']['name']} place ${seat['number']}.',
        );
      }
      final companion = int.tryParse('${seat['companion']}');
      if (companion != null) {
        final adjacent = List.generate(people.length, (n) => n).any(
          (n) =>
              n != slot &&
              n < positions.length &&
              slot < positions.length &&
              people[n]?['group']['id'] == person['group']['id'] &&
              people[n]?['index'] == companion - 1 &&
              positions[n].distanceTo(positions[slot]) <= 1.2,
        );
        if (!adjacent) {
          notes.add(
            '${t['label']} : rapprocher l’accompagnant de la place ${slot + 1}.',
          );
        }
      }
    }
    for (var n = start; n < result.length; n++) {
      targets[n] = [t['id']];
    }
  }
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      final a = items[i], b = items[j];
      final pos = result.length;
      if (a['kind'] == 'zone' && b['kind'] == 'zone') continue;
      if (overlaps(a, b)) {
        if (ignorableOverlapKey(a, b) == null) critical.add(pos);
        if (isSeatingFurniture(a) || isSeatingFurniture(b)) {
          repairs[pos] = 'move';
        }
        final title =
            '${a['label']} / ${b['label']} : chevauchement physique (boîtes englobantes).';
        final key = ignorableOverlapKey(a, b);
        final ignored = key != null && ignoredKeys.contains(key);
        final finding = PreparationFinding(
          title,
          itemIds: [a['id'], b['id']],
          ignoreKey: key,
          ignored: ignored,
        );
        if (ignored) {
          ignoredFindings.add(finding);
        } else {
          if (key != null) advisoryIndices[result.length] = finding;
          result.add(title);
        }
      } else if (barrierComfortConflict(p, a, b) ||
          barrierComfortConflict(p, b, a)) {
        repairs[pos] = 'move';
        final item = barrierComfortConflict(p, a, b) ? a : b;
        final barrier = identical(item, a) ? b : a;
        final gap = _barrierDistance(p, item, barrier);
        final title = doorAccessSpace(p, barrier) != null
            ? "${item['label']} / ${barrier['label']} : dégagement de la porte occupé. Décaler le mobilier."
            : "${a['label']} / ${b['label']} : espace de confort occupé (assises, exposants ou passage). Décaler le mobilier.";
        result.add(title);
        if (gap != null) {
          advisoryIndices[pos] = PreparationFinding(
            title,
            itemIds: [a['id'], b['id']],
            repair: 'move',
            measured: gap.$1,
            requiredGap: gap.$2,
          );
        }
      } else if (a['audienceLayout'] != true &&
          b['audienceLayout'] != true &&
          !unplacedTable(p, a) &&
          !unplacedTable(p, b) &&
          a['kind'] == 'table' &&
          b['kind'] == 'table' &&
          overlaps(a, b, tablePassageGap(p, a, b, geo)) &&
          !geo.internalContact(a, b)) {
        repairs[pos] = 'move';
        final gap = tablePassageGap(p, a, b, geo);
        final measured = straightTableGap(a, b);
        if (measured != null) {
          advisoryIndices[pos] = PreparationFinding(
            "${a['label']} / ${b['label']} : passage inférieur au repère ${gap.toStringAsFixed(2)} m. Décaler.",
            itemIds: [a['id'], b['id']],
            repair: 'move',
            measured: measured,
            requiredGap: gap,
          );
        }
        result.add(
          '${a['label']} / ${b['label']} : passage inférieur au repère ${tablePassageGap(p, a, b, geo).toStringAsFixed(2)} m. Décaler.',
        );
      }
      if (result.length > pos) targets[pos] = [a['id'], b['id']];
    }
  }
  for (final g in rows(p, 'groups')) {
    if (g['waiting'] == true) continue;
    final assigned = (g['alloc'] as List).fold<int>(
      0,
      (s, a) => s + (a['count'] as int),
    );
    if (isStandBooking(g)) {
      final delivered = (g['standAlloc'] as List? ?? []).fold<double>(
        0,
        (s, a) => s + number(a['length']),
      );
      final tablesCount = (g['standAlloc'] as List? ?? []).length;
      if (g['standUnit'] == 'Mètres linéaires'
          ? delivered + .000001 < number(g['requestedMetres'])
          : tablesCount < number(g['requestedTables'], 1)) {
        result.add(
          '${g['name']} : stand incomplet (${standAllocationText(p, g)}).',
        );
      }
      continue;
    }
    if (!freeSeating(p) && assigned != g['count']) {
      targets[result.length] = assignedTables(
        p,
        g,
      ).map((t) => t['id'] as String).toList();
      result.add('${g['name']} : $assigned/${g['count']} places attribuées.');
    }
    if ('${g['needs'] ?? ''}'.isNotEmpty) {
      notes.add(
        '${g['name']} : ${g['needs']} — trajet continu, place adaptée et accompagnant à vérifier sur site ; aucune accessibilité certifiée.',
      );
    }
    for (final s in (g['seats'] as List? ?? []).cast<Json>().take(g['count'])) {
      if ('${s['need'] ?? ''}'.isNotEmpty) {
        notes.add(
          '${g['name']} place ${s['number']} : ${s['need']}. Cheminement et place adaptée à vérifier ; accompagnant ${s['companion'] ?? ''}.',
        );
      }
      final companion = '${s['companion'] ?? ''}';
      final linked = int.tryParse(companion);
      if (companion.isNotEmpty &&
          (linked == null ||
              linked < 1 ||
              linked > g['count'] ||
              linked == s['number'])) {
        result.add(
          '${g['name']} place ${s['number']} : lien d’accompagnant invalide. Corriger dans Préférences.',
        );
      }
    }
    if ((g['seats'] as List? ?? []).length > g['count']) {
      result.add(
        '${g['name']} : détails anonymes au-delà du nouvel effectif. Ouvrir Préférences pour les corriger.',
      );
    }
    if (g['separate'] != null && g['separate'] != '') {
      final other = rows(p, 'groups').where((v) => v['id'] == g['separate']);
      if (other.isNotEmpty &&
          (g['alloc'] as List).any(
            (a) => (other.first['alloc'] as List).any(
              (b) => a['table'] == b['table'],
            ),
          )) {
        targets[result.length] = assignedTables(p, g)
            .where((t) => assignedTables(p, other.first).contains(t))
            .map((t) => t['id'] as String)
            .toList();
        repairs[result.length] = 'allocation';
        result.add(
          '${g['name']} / ${other.first['name']} : contrainte de séparation non satisfaite.',
        );
      }
    }
  }
  return (
    result,
    notes,
    [
      for (var n = 0; n < result.length; n++)
        advisoryIndices[n] ??
            PreparationFinding(
              result[n],
              important: critical.contains(n),
              itemIds: targets[n] ?? const [],
              repair: repairs[n],
            ),
      ...ignoredFindings,
    ],
  );
}

// Private preparation information: displayed only in the reservation views.
List<String> reservationPreferenceChecks(Json p) {
  if (freeSeating(p)) return [];
  final result = <String>[];
  final checked = <String>{};
  for (final group in rows(p, 'groups')) {
    for (final entry in reservationPreferences(p, group).entries) {
      final pair = [group['id'] as String, entry.key]..sort();
      if (!checked.add(pair.join('|'))) continue;
      final other = rows(p, 'groups').firstWhere((g) => g['id'] == entry.key);
      final a = assignedTables(p, group), b = assignedTables(p, other);
      final names = '${group['name']} / ${other['name']}';
      if (a.isEmpty || b.isEmpty) {
        result.add(
          '$names : préférence de proximité non vérifiable, attribution manquante.',
        );
        continue;
      }
      final distance = a
          .expand((t) => b.map((u) => tableDistance(t, u)))
          .reduce(min);
      final target = entry.value == 'near' ? 3.0 : farPreferenceDistance(p);
      if (entry.value == 'near'
          ? distance > target + .000001
          : distance < target - .000001) {
        result.add(
          '$names : préférence ${entry.value == 'near' ? 'proche' : 'loin'} à revoir (${distance.toStringAsFixed(1)} m entre tables, repère ${target.toStringAsFixed(1)} m).',
        );
      }
    }
  }
  for (final group in rows(p, 'groups')) {
    for (final preference in reservationPlacePreferences(group).entries) {
      final places = proximityPlaces(p, preference.key);
      final assigned = assignedTables(p, group);
      if (places.isEmpty) continue;
      final name = proximityTargetName(places.single);
      if (!accessCompatible(p, places.single, group)) {
        result.add(
          '${group['name']} / $name : préférence ignorée, accès incompatible avec le public du groupe.',
        );
        continue;
      }
      if (places.isEmpty || assigned.isEmpty) {
        result.add(
          '${group['name']} / $name : préférence non vérifiable, ${places.isEmpty ? 'élément absent du plan' : 'attribution manquante'}.',
        );
        continue;
      }
      final distance = assigned
          .expand((table) => places.map((place) => tableDistance(table, place)))
          .reduce(min);
      final target = preference.value == 'near'
          ? 3.0
          : farPreferenceDistance(p);
      if (preference.value == 'near'
          ? distance > target + .000001
          : distance < target - .000001) {
        result.add(
          '${group['name']} / $name : préférence ${preference.value == 'near' ? 'proche' : 'loin'} à revoir (${distance.toStringAsFixed(1)} m, repère ${target.toStringAsFixed(1)} m).',
        );
      }
    }
  }
  return result;
}

/// Full-height reservation zones define sectors, filled from left to right.
Json? findPosition(
  Json p,
  Json item,
  List<Json> others, {
  bool fromCorner = false,
  bool fromCenter = false,
  bool fillFromCorner = false,
}) {
  final width = number(p['room']['width']),
      height = number(p['room']['height']);
  final barriers =
      others
          .where(
            (i) =>
                i['kind'] == 'zone' &&
                number(i['y']) <= .6 &&
                number(i['y']) + number(i['h']) >= height - .6,
          )
          .toList()
        ..sort((a, b) => number(a['x']).compareTo(number(b['x'])));
  var start = 0.0;
  final regions = <(double, double)>[];
  for (final barrier in barriers) {
    final left = number(barrier['x']).clamp(0.0, width);
    final right = (number(barrier['x']) + number(barrier['w'])).clamp(
      0.0,
      width,
    );
    if (left > start) regions.add((start, left));
    start = max(start, right);
  }
  if (start < width) regions.add((start, width));
  Json? nearest;
  double distance(Json candidate) =>
      pow(
        number(candidate['x']) + number(candidate['w']) / 2 - width / 2,
        2,
      ).toDouble() +
      pow(
        number(candidate['y']) + number(candidate['h']) / 2 - height / 2,
        2,
      ).toDouble();
  for (final region in regions) {
    final candidate = _findPositionInRegion(
      p,
      item,
      others,
      region.$1,
      region.$2,
      fromCorner: fromCorner,
      fromCenter: fromCenter,
      fillFromCorner: fillFromCorner,
    );
    if (candidate != null) {
      if (!fromCenter) return candidate;
      if (nearest == null || distance(candidate) < distance(nearest)) {
        nearest = candidate;
      }
    }
  }
  return nearest;
}

Json? _findPositionInRegion(
  Json p,
  Json item,
  List<Json> others,
  double minX,
  double maxX, {
  bool fromCorner = false,
  bool fromCenter = false,
  bool fillFromCorner = false,
}) {
  final baseGeometry = PlanGeometry(
    p,
    others.where((v) => v['id'] != item['id']).toList(),
  );
  bool valid(Json candidate, {bool contact = false}) {
    if (number(candidate['x']) < minX - .000001 ||
        number(candidate['x']) + number(candidate['w']) > maxX + .000001) {
      return false;
    }
    if (contact) {
      if (others.any(
        (b) => b['id'] != candidate['id'] && overlaps(candidate, b),
      )) {
        return false;
      }
      return fits(
        p,
        candidate,
        others,
        geometry: PlanGeometry.withItem(baseGeometry, candidate),
      );
    }
    // Grid/spacing candidates do not add a join; reuse the existing assembly graph.
    // Exact joins were checked separately with their complete geometry.
    baseGeometry.blocked[candidate['id']] = wallEdges(p, candidate);
    return fits(p, candidate, others, geometry: baseGeometry);
  }

  final contacts = <Json>[];
  if (!fromCorner &&
      (p['joining'] ?? 'Aucun') != 'Aucun' &&
      item['kind'] == 'table' &&
      item['capacity'] != 0) {
    for (final neighbor in others.where(
      (i) => i['kind'] == 'table' && i['capacity'] != 0,
    )) {
      final candidates = [
        for (final pos in tableJoinPositions(p, item, neighbor))
          {...item, 'x': pos.$1, 'y': pos.$2},
      ];
      for (final candidate in candidates) {
        if (joinedEdges(p, candidate, neighbor) != null &&
            valid(candidate, contact: true)) {
          contacts.add(candidate);
        }
      }
    }
  }
  contacts.sort((a, b) {
    if (fromCenter) {
      double distance(Json c) =>
          pow(
            number(c['x']) +
                number(c['w']) / 2 -
                number(p['room']['width']) / 2,
            2,
          ).toDouble() +
          pow(
            number(c['y']) +
                number(c['h']) / 2 -
                number(p['room']['height']) / 2,
            2,
          ).toDouble();
      final proximity = distance(a).compareTo(distance(b));
      if (proximity != 0) return proximity;
    }
    final vertical = number(item['h']) > number(item['w']);
    final primary = number(a[vertical ? 'x' : 'y'])
        .compareTo(number(b[vertical ? 'x' : 'y']));
    return primary != 0
        ? primary
        : number(a[vertical ? 'y' : 'x'])
              .compareTo(number(b[vertical ? 'y' : 'x']));
  });
  if (fillFromCorner) {
    final width = number(p['room']['width']),
        height = number(p['room']['height']);
    final w = number(item['w']), h = number(item['h']);
    final xs = <double>{minX}, ys = <double>{0};
    // Try exact chair-side setbacks without moving the unseated row ends.
    if (item['kind'] == 'table' &&
        furnitureUse(item) == furnitureUses.first &&
        number(item['angle']) == 0 &&
        p['comfort'] != null &&
        (p['arrangementMode'] ?? 'Standard') == 'Standard') {
      final (left, _, top, _) = _wallMargins(p, item);
      final edges = seatedEdges(item);
      if (edges.containsKey('left')) xs.add(left);
      if (edges.containsKey('top')) ys.add(top);
      // A partial row can fit exactly between the last row and a door
      // even when a 20 cm grid step skips the whole interval.
      if (sharedTableClearance(p, item, item)) {
        final vertical = h > w,
            axis = vertical ? 'x' : 'y',
            size = vertical ? 'w' : 'h';
        for (final t in others) {
          if (!sharedTableClearance(p, t, item) ||
              (number(t['h']) > number(t['w'])) != vertical) {
            continue;
          }
          final end = number(t[axis]) + number(t[size]);
          final next = {...item, 'x': t['x'], 'y': t['y'], axis: end};
          final pos = end + tablePassageGap(p, t, next, baseGeometry);
          if (pos + (vertical ? w : h) <=
              (vertical ? width : height) + .000001) {
            (vertical ? xs : ys).add(pos);
          }
        }
      }
    }
    for (var x = max(.6, minX); x + w <= maxX + .000001; x += .2) {
      xs.add(x);
    }
    for (var y = .6; y + h <= height + .000001; y += .2) {
      ys.add(y);
    }
    // Include exact junctions and wall contacts; they share the same spatial
    // priority as grid positions, rather than jumping ahead of the chosen side.
    for (final contact in contacts) {
      xs.add(number(contact['x']));
      ys.add(number(contact['y']));
    }
    if (wallSides(p).contains('right')) xs.add(width - w);
    if (wallSides(p).contains('bottom')) ys.add(height - h);
    final orderedX = xs.toList()..sort();
    final orderedY = ys.toList()..sort();
    final vertical = h > w;
    for (final primary in vertical ? orderedX : orderedY) {
      for (final secondary in vertical ? orderedY : orderedX) {
        final x = vertical ? primary : secondary;
        final y = vertical ? secondary : primary;
        final candidate = {...item, 'x': x, 'y': y};
        final contact =
            p['joining'] != 'Aucun' &&
            others.any(
              (other) =>
                  other['kind'] == 'table' &&
                  joinedEdges(p, candidate, other) != null,
            );
        if (valid(candidate, contact: contact)) return candidate;
      }
    }
    return null;
  }
  if (contacts.isNotEmpty) return contacts.first;
  if (fromCenter) {
    final width = number(p['room']['width']),
        height = number(p['room']['height']);
    final w = number(item['w']), h = number(item['h']);
    final xs = <double>{(width - w) / 2}, ys = <double>{(height - h) / 2};
    for (var x = max(.6, minX); x + w <= maxX + .000001; x += .2) {
      xs.add(x);
    }
    for (var y = .6; y + h <= height; y += .2) {
      ys.add(y);
    }
    if (wallSides(p).contains('left')) xs.add(0);
    if (wallSides(p).contains('right')) xs.add(width - w);
    if (wallSides(p).contains('top')) ys.add(0);
    if (wallSides(p).contains('bottom')) ys.add(height - h);
    final points = [
      for (final x in xs)
        for (final y in ys) (x, y),
    ];
    double distance((double, double) point) =>
        pow(point.$1 + w / 2 - width / 2, 2).toDouble() +
        pow(point.$2 + h / 2 - height / 2, 2).toDouble();
    points.sort((a, b) {
      final d = distance(a).compareTo(distance(b));
      if (d != 0) return d;
      final y = a.$2.compareTo(b.$2);
      return y != 0 ? y : a.$1.compareTo(b.$1);
    });
    for (final point in points) {
      final candidate = {...item, 'x': point.$1, 'y': point.$2};
      if (valid(candidate)) return candidate;
    }
    return null;
  }
  for (final edge in wallSides(p)) {
    if (fromCorner && edge != 'left' && edge != 'top') continue;
    for (
      var d = .6;
      d < max(number(p['room']['width']), number(p['room']['height']));
      d += .2
    ) {
      final candidate = {
        ...item,
        'x': edge == 'left'
            ? 0.0
            : edge == 'right'
            ? number(p['room']['width']) - number(item['w'])
            : d,
        'y': edge == 'top'
            ? 0.0
            : edge == 'bottom'
            ? number(p['room']['height']) - number(item['h'])
            : d,
      };
      if (item['kind'] == 'table' &&
          item['shape'] != 'cercle' &&
          valid(candidate)) {
        return candidate;
      }
    }
  }
  // Try exact edge-to-edge spacing before the fallback search grid.
  final gap = eventTableGap(p);
  for (final neighbor in others.where(
    (v) => !fromCorner && v['kind'] == 'table' && v['capacity'] != 0,
  )) {
    for (final pos in [
      (
        number(neighbor['x']) + number(neighbor['w']) + gap,
        number(neighbor['y']),
      ),
      (
        number(neighbor['x']),
        number(neighbor['y']) + number(neighbor['h']) + gap,
      ),
      (number(neighbor['x']) - number(item['w']) - gap, number(neighbor['y'])),
      (number(neighbor['x']), number(neighbor['y']) - number(item['h']) - gap),
    ]) {
      final candidate = {...item, 'x': pos.$1, 'y': pos.$2};
      if (sharedTableClearance(p, item, neighbor)) {
        final clearance = tablePassageGap(p, candidate, neighbor, baseGeometry);
        final delta = clearance - gap;
        if (pos.$1 != number(neighbor['x'])) {
          candidate['x'] =
              pos.$1 + (pos.$1 > number(neighbor['x']) ? delta : -delta);
        } else {
          candidate['y'] =
              pos.$2 + (pos.$2 > number(neighbor['y']) ? delta : -delta);
        }
      }
      if (valid(candidate)) return candidate;
    }
  }
  for (var y = .6; y < number(p['room']['height']); y += .2) {
    for (
      var x = max(.6, minX);
      x + number(item['w']) <= maxX + .000001;
      x += .2
    ) {
      final candidate = {...item, 'x': x, 'y': y};
      if (valid(candidate)) return candidate;
    }
  }
  return null;
}

Json snapToJoin(Json p, Json item, List<Json> others) {
  if (item['fixed'] == true || item['kind'] != 'table') {
    return item;
  }
  Json result = item;
  var distance = .14;
  for (final neighbor in others.where(
    (i) => i['id'] != item['id'] && i['kind'] == 'table',
  )) {
    for (final pos in tableJoinPositions(p, item, neighbor)) {
      final d = sqrt(
        pow(number(item['x']) - pos.$1, 2) + pow(number(item['y']) - pos.$2, 2),
      );
      final candidate = {...item, 'x': pos.$1, 'y': pos.$2};
      if (d < distance &&
          joinedEdges(p, candidate, neighbor) != null &&
          fits(p, candidate, others)) {
        distance = d;
        result = candidate;
      }
    }
  }
  for (final edge in wallSides(p)) {
    final candidate = {...item};
    if (edge == 'left') candidate['x'] = 0.0;
    if (edge == 'right') {
      candidate['x'] = number(p['room']['width']) - number(item['w']);
    }
    if (edge == 'top') candidate['y'] = 0.0;
    if (edge == 'bottom') {
      candidate['y'] = number(p['room']['height']) - number(item['h']);
    }
    final d = sqrt(
      pow(number(item['x']) - number(candidate['x']), 2) +
          pow(number(item['y']) - number(candidate['y']), 2),
    );
    if (item['shape'] != 'cercle' &&
        d < distance &&
        fits(p, candidate, others)) {
      distance = d;
      result = candidate;
    }
  }
  return result;
}

/// A detached snapshot shared by the plan, the table list and the result total.
/// No widgets read mutable group allocations from inside a cached layout callback.
List<Json> tableAssignments(Json p, [PlanGeometry? geometry]) {
  final geo = geometry ?? PlanGeometry(p, rows(p, 'items'));
  return tables(p).map((t) {
    final groups = <Json>[];
    for (final g in rows(p, 'groups')) {
      final count = (g['alloc'] as List)
          .where((a) => a['table'] == t['id'])
          .fold<int>(0, (s, a) => s + (a['count'] as int));
      if (count > 0) {
        groups.add({'id': g['id'], 'name': g['name'], 'count': count});
      }
    }
    return {
      'id': t['id'],
      'label': t['label'],
      'capacity': tableOutsideRoom(p, t)
          ? 0
          : max(0, geo.capacity(t) - (t['blockedSlots'] as List? ?? []).length),
      'occupied': groups.fold<int>(0, (s, g) => s + (g['count'] as int)),
      'groups': groups,
    };
  }).toList();
}

Json workspaceStats(Json p, [List<Json>? assignments]) {
  final ts = assignments ?? tableAssignments(p);
  final target = p['attendanceTarget'] as int?;
  final reserved = rows(p, 'groups').fold<int>(
    0,
    (s, g) =>
        s + (isStandBooking(g) || g['waiting'] == true ? 0 : g['count'] as int),
  );
  final capacity = ts.fold<int>(0, (s, t) => s + (t['capacity'] as int));
  final assigned = ts.fold<int>(0, (s, t) => s + (t['occupied'] as int));
  final free = ts.fold<int>(
    0,
    (s, t) => s + max(0, (t['capacity'] as int) - (t['occupied'] as int)),
  );
  final overbooked = ts.fold<int>(
    0,
    (s, t) => s + max(0, (t['occupied'] as int) - (t['capacity'] as int)),
  );
  return {
    'target': target,
    'reservations': rows(p, 'groups').length,
    'reserved': reserved,
    'capacity': capacity,
    'assigned': assigned,
    'free': free,
    'overbooked': overbooked,
    'alerts': <String>[
      if (target != null && reserved > target)
        'Effectif réservé supérieur à l’objectif de ${reserved - target} personne(s).',
      if (reserved > capacity)
        'Effectif réservé supérieur à la capacité utilisable de ${reserved - capacity} personne(s).',
      if (overbooked > 0)
        '$overbooked attribution(s) au-delà de la capacité de certaines tables : à corriger.',
    ],
  };
}

void clearReservations(Json p) => p['groups'] = <Json>[];
const roomClearChoices = <String, String>{
  'tables': 'Mobilier placé',
  'assignments': 'Assignations',
  'zones': 'Zones',
  'infos': 'Espaces informatifs',
  'texts': 'Textes',
  'images': 'Images',
  'arrows': 'Flèches',
  'access': 'Entrées, sorties et portes (PMR, secours…)',
  'obstacles': 'Obstacles et autres objets',
};

void clearRoom(
  Json p,
  Set<String> choices, {
  bool includeLocked = false,
  Set<String>? furnitureIds,
}) {
  final items = rows(p, 'items');
  final removed = items
      .where(
        (i) =>
            (choices.contains('tables') &&
                (furnitureIds == null || furnitureIds.contains(i['id'])) &&
                [
                  'table',
                  'banc',
                  'bench',
                  'chair',
                  'pmr',
                ].contains(i['kind'])) ||
            (choices.contains('zones') && i['kind'] == 'zone') ||
            (choices.contains('infos') && i['kind'] == 'info') ||
            (choices.contains('texts') && i['kind'] == 'text') ||
            (choices.contains('images') && i['kind'] == 'image') ||
            (choices.contains('arrows') && i['kind'] == 'arrow') ||
            (choices.contains('access') &&
                ['entry', 'exit', 'door'].contains(i['kind'])) ||
            (choices.contains('obstacles') &&
                !isPlanAnnotation(i) &&
                ![
                  'table',
                  'banc',
                  'bench',
                  'chair',
                  'pmr',
                  'zone',
                  'entry',
                  'exit',
                  'door',
                ].contains(i['kind'])),
      )
      .map((i) => i['id'])
      .toSet();
  if (!includeLocked) {
    removed.removeAll(
      items.where((i) => i['fixed'] == true).map((i) => i['id']),
    );
  }
  items.removeWhere((i) => removed.contains(i['id']));
  prunePlacePreferences(p);
  for (final group in rows(p, 'groups')) {
    final before = (group['alloc'] as List).length;
    (group['standAlloc'] as List?)?.removeWhere(
      (a) =>
          !tables(p).any((t) => t['id'] == a['table']) ||
          choices.contains('assignments') &&
              (includeLocked || group['locked'] != true),
    );
    (group['alloc'] as List).removeWhere(
      (a) =>
          (choices.contains('assignments') &&
              (includeLocked || group['locked'] != true)) ||
          removed.contains(a['table']),
    );
    for (final seat in (group['seats'] as List? ?? []).cast<Json>()) {
      if (removed.contains(seat['table']) ||
          choices.contains('assignments') &&
              (includeLocked ||
                  group['locked'] != true && seat['fixed'] != true)) {
        seat.remove('table');
        seat.remove('slot');
        seat.remove('fixed');
      }
    }
    if (removed.contains(group['reserved'])) group['reserved'] = '';
    if (before != (group['alloc'] as List).length ||
        (choices.contains('assignments') &&
            (includeLocked || group['locked'] != true))) {
      group['placementReview'] = true;
      if ((group['alloc'] as List).isEmpty) group['locked'] = false;
    }
  }
}

void removeReservation(Json p, String id) {
  rows(p, 'groups').removeWhere((g) => g['id'] == id);
  for (final g in rows(p, 'groups')) {
    if (g['separate'] == id) g['separate'] = '';
    (g['proximity'] as Map?)?.remove(id);
  }
}

void resizeReservation(Json group, int count, {int? previousCount}) {
  if (count < 1) {
    throw const FormatException(
      'Un groupe garde au moins une place ; supprimer le groupe pour tout retirer',
    );
  }
  final oldCount = previousCount ?? group['count'] as int;
  var budget = count;
  final kept = <Json>[];
  for (final a in (group['alloc'] as List).cast<Json>()) {
    final take = min(budget, a['count'] as int);
    if (take > 0) kept.add({...a, 'count': take});
    budget -= take;
  }
  group['alloc'] = kept;
  group['count'] = count;
  if (group['seats'] is List) {
    final seats = (group['seats'] as List)
        .cast<Json>()
        .take(count)
        .map(clone)
        .toList();
    for (var i = 0; i < seats.length; i++) {
      seats[i]['number'] = i + 1;
      final linked = int.tryParse('${seats[i]['companion'] ?? ''}');
      if (linked == null || linked < 1 || linked > count || linked == i + 1) {
        seats[i]['companion'] = '';
      }
    }
    group['seats'] = seats;
  }
  if (oldCount != count) group['placementReview'] = true;
}

void removeAnonymousPlace(Json group, int index) {
  final count = group['count'] as int;
  if (count <= 1) {
    throw const FormatException(
      'Supprimer le groupe pour retirer sa dernière place',
    );
  }
  if (index < 0 || index >= count) {
    throw const FormatException('Numéro de place invalide');
  }
  final existing = (group['seats'] as List? ?? []).cast<Json>();
  final seats = List<Json>.generate(
    count,
    (i) => i < existing.length
        ? clone(existing[i])
        : {
            'number': i + 1,
            'meal': group['meal'],
            'need': '',
            'allergy': '',
            'companion': '',
          },
  );
  seats.removeAt(index);
  for (final s in seats) {
    final linked = int.tryParse('${s['companion'] ?? ''}');
    if (linked == index + 1) {
      s['companion'] = '';
    } else if (linked != null && linked > index + 1) {
      s['companion'] = '${linked - 1}';
    }
  }
  group['seats'] = seats;
  resizeReservation(group, count - 1);
}

Json allocationSummary(Json p) {
  final geo = PlanGeometry(p, rows(p, 'items'));
  final requested = rows(p, 'groups').fold<int>(
    0,
    (s, g) =>
        s + (isStandBooking(g) || g['waiting'] == true ? 0 : g['count'] as int),
  );
  final assigned = tableAssignments(
    p,
    geo,
  ).fold<int>(0, (s, t) => s + (t['occupied'] as int));
  final excluded = tables(p)
      .where((t) => !fits(p, t, rows(p, 'items'), geometry: geo))
      .map((t) => t['label'])
      .toList();
  return {
    'requested': requested,
    'assigned': assigned,
    'remaining': max(0, requested - assigned),
    'excluded': excluded,
  };
}

class AddResult {
  final int placed, remaining;
  const AddResult(this.placed, this.remaining);
}

// A row is grown from its free end. Once blocked, try the parallel row
// at the configured clearance before resorting to a general room search.
class _PlacementRows {
  _PlacementRows(this.p, List<Json> existing)
    : geometry = PlanGeometry(p, [...existing]) {
    for (final item in existing) {
      index(item);
    }
  }
  final Json p;
  PlanGeometry geometry;
  final bins = <(int, int), List<Json>>{};
  final always = <Json>[];
  Iterable<(int, int)> cells(Json t, double gap) sync* {
    final x = number(t['x']), y = number(t['y']);
    for (
      var i = ((x - gap) / 4).floor();
      i <= ((x + number(t['w']) + gap) / 4).floor();
      i++
    ) {
      for (
        var j = ((y - gap) / 4).floor();
        j <= ((y + number(t['h']) + gap) / 4).floor();
        j++
      ) {
        yield (i, j);
      }
    }
  }

  void index(Json t) {
    if (!isSeatingFurniture(t) ||
        number(t['angle']) != 0 ||
        geometry.hasPmr(t) ||
        t['layoutAreaId'] != null ||
        number(t['w']) > 30 ||
        number(t['h']) > 30) {
      always.add(t);
      return;
    }
    for (final cell in cells(t, 0)) {
      (bins[cell] ??= <Json>[]).add(t);
    }
  }

  List<Json> nearby(Json t) {
    if (geometry.hasPmr(t) ||
        p['comfort']?['sharedClearance'] == true ||
        p['arrangementMode'] == 'Oblique' ||
        t['layoutAreaId'] != null ||
        number(t['angle']) != 0) {
      return geometry.items;
    }
    final gap = max(eventTableGap(p), number(eventComfort(p)['chairGap'], .1));
    return {
      ...always,
      for (final cell in cells(t, gap)) ...?bins[cell],
    }.toList();
  }

  Json? head, last;
  void accept(Json item) {
    if (last == null ||
        (item['kind'] == 'chair' || p['joining'] == 'Aucun'
            ? (number(item['h']) > number(item['w'])
                  ? number(last!['x']) != number(item['x'])
                  : number(last!['y']) != number(item['y']))
            : joinedEdges(p, last!, item) == null)) {
      head = item;
    }
    last = item;
    geometry = PlanGeometry.withItem(geometry, item);
    index(item);
  }

  Json? next(Json item) {
    final end = last, start = head;
    if (end == null || start == null) return null;
    final chair = item['kind'] == 'chair' && end['kind'] == 'chair';
    if (!chair &&
        (item['kind'] != 'table' ||
            item['shape'] != 'rectangle' ||
            end['kind'] != 'table' ||
            end['shape'] != 'rectangle' ||
            number(item['angle']) != 0 ||
            number(end['angle']) != 0 ||
            item['usage'] != end['usage'] ||
            !['Petits côtés', 'Les deux', 'Aucun'].contains(p['joining']))) {
      return null;
    }
    final vertical = number(item['h']) > number(item['w']);
    if (vertical != (number(end['h']) > number(end['w']))) return null;
    Json? tryAt(double x, double y) {
      final t = {...item, 'x': x, 'y': y}..remove('unplacedByArrangement');
      if (x < -.000001 ||
          y < -.000001 ||
          x + number(t['w']) > number(p['room']['width']) + .000001 ||
          y + number(t['h']) > number(p['room']['height']) + .000001) {
        return null;
      }
      final geo = PlanGeometry.withItem(geometry, t);
      return fits(p, t, nearby(t), geometry: geo) ? t : null;
    }

    if (chair) {
      final gap = number(eventComfort(p)['chairGap'], .1);
      return tryAt(
            number(end['x']) + number(end['w']) + gap,
            number(end['y']),
          ) ??
          tryAt(
            number(start['x']),
            number(start['y']) +
                number(start['h']) +
                number(eventComfort(p)['rowGap'], .8),
          );
    }
    final pos = tableJoinPositions(p, item, end)[vertical ? 2 : 0];
    final endGap = p['joining'] == 'Aucun'
        ? tablePassageGap(p, end, {...item, 'x': pos.$1, 'y': pos.$2}, geometry)
        : 0.0;
    final extension = tryAt(
      pos.$1 + (vertical ? 0 : endGap),
      pos.$2 + (vertical ? endGap : 0),
    );
    if (extension != null) return extension;
    // Keep the same column across a transverse aisle when starting at a corner.
    if (p['arrangementCorner'] != null && p['arrangementCorner'] != 'Centre') {
      final along = vertical ? 'y' : 'x', span = vertical ? 'h' : 'w';
      final limits =
          always
              .where(
                (v) =>
                    v['kind'] == 'zone' &&
                    number(v[vertical ? 'x' : 'y']) <=
                        number(end[vertical ? 'x' : 'y']) &&
                    number(v[vertical ? 'x' : 'y']) +
                            number(v[vertical ? 'w' : 'h']) >=
                        number(end[vertical ? 'x' : 'y']) +
                            number(end[vertical ? 'w' : 'h']) &&
                    number(v[along]) >= number(end[along]),
              )
              .map((v) => number(v[along]) + number(v[span]))
              .toList()
            ..sort();
      for (final edge in limits) {
        final next = vertical ? tryAt(pos.$1, edge) : tryAt(edge, pos.$2);
        if (next != null) return next;
      }
      if (limits.isNotEmpty) return null;
    }
    final x = number(start['x']), y = number(start['y']);
    final x2 = x + (vertical ? number(start['w']) : 0.0);
    final y2 = y + (vertical ? 0.0 : number(start['h']));
    final gap = tablePassageGap(p, start, {
      ...item,
      'x': x2,
      'y': y2,
    }, geometry);
    return tryAt(x2 + (vertical ? gap : 0), y2 + (vertical ? 0 : gap));
  }
}

AddResult addFurniture(
  Json p,
  List<Json> types, {
  bool all = false,
  int? requestedCount,
  String? layoutDestination,
  Point<double>? preferredCenter,
  bool stageForArrangement = false,
}) {
  var placed = 0, remaining = 0;
  final items = rows(p, 'items');
  for (final type in types.where((t) => t['enabled'] == true)) {
    final available = max(
      0,
      min(type['quantity'] as int, type['limit'] as int) -
          items.where((i) => i['type'] == type['id']).length,
    );
    final requested = all
        ? available
        : min(available, max(0, requestedCount ?? 1));
    final batch =
        !stageForArrangement &&
            requested > 1 &&
            (layoutDestination ?? '').isEmpty &&
            !items.any(isLayoutArea) &&
            ['rectangle', 'chaise'].contains(type['shape'])
        ? _PlacementRows(p, items)
        : null;
    for (var n = 0; n < requested; n++) {
      placementProgress?.call('Ajout du mobilier', n, requested);
      final other = type['shape'] == 'autre';
      final bench = type['shape'] == 'banc';
      final childChair = type['shape'] == 'chaise enfant';
      final chair = ['chaise', 'chaise enfant'].contains(type['shape']),
          pmr = type['shape'] == 'emplacement PMR';
      var labelNumber = bench
          ? items.where((i) => i['kind'] == 'bench').length + 1
          : chair
          ? items.where((i) => i['kind'] == 'chair').length + 1
          : tables(p).length + 1;
      String label() =>
          '${other
              ? 'M'
              : bench
              ? 'Banc '
              : chair
              ? (childChair ? 'CE' : 'C')
              : pmr
              ? 'PMR '
              : 'T'}$labelNumber';
      while (items.any((i) => furnitureShortLabel(i) == label())) {
        labelNumber++;
      }
      final item = {
        'id': uid(),
        'kind': other
            ? 'other'
            : bench
            ? 'bench'
            : chair
            ? 'chair'
            : pmr
            ? 'pmr'
            : 'table',
        'usage': other
            ? 'Service'
            : type['usage'] ??
                  (bench || chair || pmr
                      ? furnitureUses.first
                      : eventAssignmentMode(p) == assignmentModes[1]
                      ? furnitureUses[1]
                      : furnitureUses.first),
        'type': type['id'],
        'label': label(),
        'shape': type['shape'],
        'x': 1.0,
        'y': 1.0,
        'w': pmr
            ? max(number(type['w']), number(eventComfort(p)['pmrSeatWidth']))
            : type['w'],
        'h': pmr
            ? max(number(type['h']), number(eventComfort(p)['pmrDepth']))
            : type['h'],
        'capacity': other
            ? 0
            : chair || pmr
            ? 1
            : type['capacity'],
        'fixed': false,
        'seating': type['seating'],
        'sides': type['sides'] ?? eventSeatingSides(p),
        'seatSide': type['seatSide'] ?? 'Bas',
      };
      if (stageForArrangement) {
        final area = items
            .where((i) => isLayoutArea(i) && i['id'] == layoutDestination)
            .firstOrNull;
        item['x'] = area == null
            ? number(p['room']['width']) + 1
            : number(area['x']) + (number(area['w']) - number(item['w'])) / 2;
        item['y'] = area == null
            ? 0.0
            : number(area['y']) + (number(area['h']) - number(item['h'])) / 2;
        items.add(item);
        placed++;
        continue;
      }
      final positioned =
          batch?.next(item) ??
          (layoutDestination == null && preferredCenter == null
              ? findPosition(p, item, items)
              : findPositionForLayout(
                  p,
                  item,
                  items,
                  layoutDestination ?? '',
                  preferredCenter: placed == 0 ? preferredCenter : null,
                ));
      if (positioned == null) {
        remaining += requested - n;
        break;
      }
      items.add(positioned);
      batch?.accept(positioned);
      placed++;
    }
  }
  return AddResult(placed, remaining);
}

/// Apply only complete proposals: an unplaced table must never be left under
/// a table already moved by a partial proposal.
const arrangementCorners = [
  'Haut gauche',
  'Haut droite',
  'Bas gauche',
  'Bas droite',
  'Centre',
];

double stagePassage(Json zone) =>
    zone['kind'] == 'zone' && zone['stage'] == 'Oui'
    ? number(zone['stageGap'])
    : 0.0;

const lotoDirections = [
  'Perpendiculaires à la scène',
  'Horizontales',
  'Verticales',
];

bool stageName(String label) =>
    RegExp(r'\b(scène|scene|estrade)\b', caseSensitive: false).hasMatch(label);

Json? preferredStage(Json p, [List<Json>? candidates]) {
  final zones = (candidates ?? rows(p, 'items'))
      .where((z) => z['kind'] == 'zone' && z['stage'] != 'Non')
      .toList();
  final selected = p['audienceSettings']?['scene'];
  return zones.where((z) => z['stage'] == 'Oui').firstOrNull ??
      zones.where((z) => selected != null && z['id'] == selected).firstOrNull ??
      zones.where((z) => stageName(z['label']?.toString() ?? '')).firstOrNull;
}

String? defaultStageId(Json p, List<Json> zones, dynamic saved) {
  final marked = zones.where((t) => t['stage'] == 'Oui').firstOrNull;
  final previous = zones
      .where((t) => t['id'] == saved && t['stage'] != 'Non')
      .firstOrNull;
  return (marked ??
          previous ??
          preferredStage(p, zones) ??
          zones.firstOrNull)?['id']
      as String?;
}

Json? lotoStage(Json p) =>
    eventActivities(p).contains('Loto') ? preferredStage(p) : null;

void saveStageChoice(Json p, Json item) {
  if (item['kind'] != 'zone') {
    item.remove('stage');
    return;
  }
  if (item['stage'] != 'Oui') return;
  for (final other in rows(p, 'items')) {
    if (other['kind'] == 'zone' &&
        other['id'] != item['id'] &&
        other['stage'] == 'Oui') {
      other['stage'] = 'Non';
    }
  }
}

bool? lotoVertical(Json p) {
  final stage = lotoStage(p);
  if (stage == null) return null;
  if (p['lotoDirection'] == lotoDirections[1]) return false;
  if (p['lotoDirection'] == lotoDirections[2]) return true;
  final bounds = furnitureAabb(stage);
  final w = number(bounds['w']), h = number(bounds['h']);
  if ((w - h).abs() > .00001) return w > h;
  final x = (number(bounds['x']) + w / 2) / number(p['room']['width']);
  final y = (number(bounds['y']) + h / 2) / number(p['room']['height']);
  return (y - .5).abs() >= (x - .5).abs();
}

int arrange(Json p) {
  if (p['arrangementMode'] != 'Oblique') {
    for (final t in tables(
      p,
    ).where((t) => t['obliqueLayout'] == true && t['fixed'] != true)) {
      t['angle'] = 0.0;
      t.remove('obliqueLayout');
      t.remove('obliqueUnplacedReason');
    }
  }
  if (p['arrangementMode'] == 'Oblique') {
    return arrangeObliqueTables(
      p,
      Map<String, dynamic>.from(p['obliqueSettings'] as Map? ?? {}),
    );
  }
  if (p['arrangementMode'] == 'Scène') {
    return arrangeAudience(
      p,
      Map<String, dynamic>.from(p['audienceSettings'] as Map? ?? {}),
    );
  }
  if (parcoursActive(p)) return arrangeParcours(p);
  clearParcoursLayout(p);
  final vertical = p['_lotoVertical'] as bool? ?? lotoVertical(p);
  if (vertical != null) {
    for (final t in tables(p)) {
      if (t['fixed'] == true ||
          t['kind'] != 'table' ||
          furnitureUse(t) != furnitureUses.first ||
          t['shape'] == 'cercle' ||
          number(t['w']) == number(t['h'])) {
        continue;
      }
      t['angle'] = 0.0;
      if ((number(t['h']) > number(t['w'])) != vertical) rotateTable(t, p);
    }
  }
  final corner = p['arrangementCorner'] ?? arrangementCorners.first;
  final right = corner == 'Haut droite' || corner == 'Bas droite';
  final bottom = corner == 'Bas gauche' || corner == 'Bas droite';
  final working = clone(p);
  final width = number(p['room']['width']),
      height = number(p['room']['height']);
  // Cache doorway rectangles for the search and reflect them with the plan.
  final spaces = <String, Json>{};
  for (final door in rows(p, 'items').where((v) => v['kind'] == 'door')) {
    final space = doorAccessSpace(p, door);
    if (space == null) continue;
    spaces[door['id']] = {
      ...space,
      if (right) 'x': width - number(space['x']) - number(space['w']),
      if (bottom) 'y': height - number(space['y']) - number(space['h']),
      if (right != bottom) 'angle': -number(space['angle']),
    };
  }
  working['_doorSpaces'] = spaces;
  for (final item in rows(working, 'items')) {
    final originalGaps = {
      for (final e in ['left', 'right', 'top', 'bottom'])
        e: tableJoinEdgeGap(p, item, e),
    };
    item['_joinEdgeGaps'] = {
      'left': originalGaps[right ? 'right' : 'left'],
      'right': originalGaps[right ? 'left' : 'right'],
      'top': originalGaps[bottom ? 'bottom' : 'top'],
      'bottom': originalGaps[bottom ? 'top' : 'bottom'],
    };

    if (item['sides'] == 'Un côté') {
      item['seatSide'] ??= number(item['w']) >= number(item['h'])
          ? 'Bas'
          : 'Droite';
    }
    if (right) {
      item['x'] = width - number(item['x']) - number(item['w']);
      item['seatSide'] = switch (item['seatSide']) {
        'Gauche' => 'Droite',
        'Droite' => 'Gauche',
        _ => item['seatSide'],
      };
    }
    if (bottom) {
      item['y'] = height - number(item['y']) - number(item['h']);
      item['seatSide'] = switch (item['seatSide']) {
        'Haut' => 'Bas',
        'Bas' => 'Haut',
        _ => item['seatSide'],
      };
    }
  }
  if (right) {
    working['wallSupport'] = switch (working['wallSupport']) {
      'Mur gauche' => 'Mur droit',
      'Mur droit' => 'Mur gauche',
      _ => working['wallSupport'],
    };
  }
  if (bottom) {
    working['wallSupport'] = switch (working['wallSupport']) {
      'Mur haut' => 'Mur bas',
      'Mur bas' => 'Mur haut',
      _ => working['wallSupport'],
    };
  }
  final polygon = roomPolygon(p['room']);
  if (polygon.isNotEmpty) {
    working['room']['polygon'] = polygon
        .map(
          (point) =>
              '${right ? width - point.x : point.x},${bottom ? height - point.y : point.y}',
        )
        .join(';');
  }
  _arrangeFromTopLeft(working);
  if (vertical != null && (p['arrangementAisle'] ?? '') == '') {
    compactLotoRows(working, vertical);
  }
  final proposed = {for (final item in tables(working)) item['id']: item};
  final result = clone(p);
  for (final item in tables(result)) {
    if (item['fixed'] == true || item['capacity'] == 0) continue;
    final point = proposed[item['id']]!;
    if (point['unplacedByArrangement'] == true) {
      item['unplacedByArrangement'] = true;
      continue;
    }
    item.remove('unplacedByArrangement');
    item['x'] = right
        ? width - number(point['x']) - number(item['w'])
        : point['x'];
    item['y'] = bottom
        ? height - number(point['y']) - number(item['h'])
        : point['y'];
  }
  _parkUnplacedTables(result);
  if (result['_localLayoutArea'] == true && wallSides(result).isNotEmpty) {
    _recoverAreaSeats(result);
  }
  final geometry = PlanGeometry(result, rows(result, 'items'));
  final invalid = tables(result)
      .where(
        (item) =>
            item['fixed'] != true &&
            item['capacity'] != 0 &&
            !unplacedTable(result, item) &&
            !fits(result, item, rows(result, 'items'), geometry: geometry),
      )
      .toList();
  for (final item in invalid) {
    item['unplacedByArrangement'] = true;
  }
  if (invalid.isNotEmpty) _parkUnplacedTables(result);
  final originals = {for (final item in tables(p)) item['id']: item};
  for (final item in tables(result)) {
    if (item['fixed'] == true || item['capacity'] == 0) continue;
    originals[item['id']]!['x'] = item['x'];
    originals[item['id']]!['y'] = item['y'];
    if (item['unplacedByArrangement'] == true) {
      originals[item['id']]!['unplacedByArrangement'] = true;
    } else {
      originals[item['id']]!.remove('unplacedByArrangement');
    }
  }
  return tables(result).where((t) => unplacedTable(result, t)).length;
}

void parkUnplacedTables(Json p) {
  final current = parcoursCurrent(p);
  _parkUnplacedTables(p);
  if (current) p['parcoursPlan']['signature'] = parcoursSignature(p);
}

void _parkUnplacedTables(Json p) {
  final pending =
      tables(p)
          .where(
            (t) => t['unplacedByArrangement'] == true && t['fixed'] != true,
          )
          .toList()
        ..sort(compareFurnitureNumbers);
  final pendingIds = pending.map((t) => t['id']).toSet();
  final occupied = <Json>[
    for (final item in rows(p, 'items'))
      if (!pendingIds.contains(item['id'])) furnitureAabb(item),
  ];
  final width = number(p['room']['width']),
      height = number(p['room']['height']);
  // Parking is a display shelf, so event aisle and seating gaps do not apply.
  const gap = .25;
  var x = width + max(.6, eventTableGap(p)), y = .6, columnWidth = 0.0;
  for (final item in pending) {
    final bounds = furnitureAabb(item);
    final w = number(bounds['w']), h = number(bounds['h']);
    if (y > .6 && y + h > height) {
      x += columnWidth + gap;
      y = .6;
      columnWidth = 0;
    }
    var rectangle = <String, dynamic>{'x': x, 'y': y, 'w': w, 'h': h};
    bool touches(Json other) =>
        x < number(other['x']) + number(other['w']) + gap - .000001 &&
        x + w + gap - .000001 > number(other['x']) &&
        y < number(other['y']) + number(other['h']) + gap - .000001 &&
        y + h + gap - .000001 > number(other['y']);
    while (occupied.any(touches)) {
      x += w + gap;
      rectangle = {'x': x, 'y': y, 'w': w, 'h': h};
    }
    item['x'] = number(item['x']) + x - number(bounds['x']);
    item['y'] = number(item['y']) + y - number(bounds['y']);
    occupied.add(rectangle);
    columnWidth = max(columnWidth, w);
    y += h + gap;
  }
}

/// Natural label order: C2 precedes C10, independently of inventory order.
int compareFurnitureNumbers(Json a, Json b) {
  final left = RegExp(r'\d+|\D+')
      .allMatches(furnitureShortLabel(a))
      .map((m) => m.group(0)!)
      .toList();
  final right = RegExp(r'\d+|\D+')
      .allMatches(furnitureShortLabel(b))
      .map((m) => m.group(0)!)
      .toList();
  for (var i = 0; i < min(left.length, right.length); i++) {
    final x = int.tryParse(left[i]), y = int.tryParse(right[i]);
    final order = x != null && y != null
        ? x.compareTo(y)
        : left[i].toLowerCase().compareTo(right[i].toLowerCase());
    if (order != 0) return order;
  }
  final length = left.length.compareTo(right.length);
  return length != 0
      ? length
      : a['id'].toString().compareTo(b['id'].toString());
}

bool canAlignAlongZone(Json zone) =>
    zone['kind'] == 'zone' &&
    !isLayoutArea(zone) &&
    zone['shape'] != 'cercle' &&
    number(zone['angle']) % 90 == 0;

/// Work in the same reflected coordinates as the standard corner search.
/// A column starts at the aisle and only grows away from it.
Json? _alongAisle(
  Json p,
  Json item,
  Json zone,
  List<Json> placed,
  List<Json> anchored,
) {
  if (item['kind'] != 'table' || number(item['angle']) != 0) return null;
  final aisle = furnitureAabb(zone);
  final horizontal = number(aisle['w']) >= number(aisle['h']);
  final along = horizontal ? 'x' : 'y', across = horizontal ? 'y' : 'x';
  final span = horizontal ? 'w' : 'h', depth = horizontal ? 'h' : 'w';
  final near = number(aisle[across]), far = near + number(aisle[depth]);
  final size = number(item[span]);
  final start = max(0.0, number(aisle[along]));
  final end =
      min(
        number(p['room'][horizontal ? 'width' : 'height']),
        number(aisle[along]) + number(aisle[span]),
      ) -
      size;
  if (end < start - .000001) return null;

  final limit = number(p['room'][horizontal ? 'height' : 'width']);
  bool inside(double front) =>
      front >= -.000001 && front + number(item[depth]) <= limit + .000001;
  if ((p['joining'] ?? 'Aucun') != 'Aucun') {
    for (final previous in anchored) {
      final before = number(previous[across]) < near;
      final edge = horizontal ? (before ? 3 : 2) : (before ? 1 : 0);
      final pos = tableJoinPositions(p, item, previous)[edge];
      final next = {...item, 'x': pos.$1, 'y': pos.$2};
      if (inside(number(next[across])) &&
          !placed.any((other) => overlaps(next, other)) &&
          joinedEdges(p, next, previous) != null &&
          fits(p, next, placed)) {
        return next;
      }
    }
  }

  final bounds = barrierComfortBounds(p, item, zone);
  final offset = number(item[across]) - number(bounds[across]);
  final fronts = [near - number(bounds[depth]) + offset, far + offset];
  final positions = <double>{start, end};
  final geometry = PlanGeometry(p, placed);
  for (var i = 1; start + i * .1 < end; i++) {
    positions.add(start + i * .1);
  }
  for (final previous in anchored) {
    positions.add(
      number(previous[along]) + (number(previous[span]) - size) / 2,
    );
    if (sharedTableClearance(p, item, previous)) {
      final before = number(previous[along]) - size;
      final after = number(previous[along]) + number(previous[span]);
      for (final edge in [before, after]) {
        final probe = {...item, along: edge, across: number(previous[across])};
        final gap = tablePassageGap(p, previous, probe, geometry);
        positions.add(edge == before ? edge - gap : edge + gap);
      }
    }
  }
  final ordered = positions.toList()..sort();
  if (p['arrangementCorner'] == 'Centre') {
    final middle = (start + end) / 2;
    ordered.add(middle);
    ordered.sort((a, b) => (a - middle).abs().compareTo((b - middle).abs()));
  }
  for (final at in ordered) {
    if (at < start - .000001 || at > end + .000001) continue;
    for (final front in fronts) {
      if (!inside(front)) continue;
      final candidate = {...item, along: at, across: front};
      geometry.blocked[item['id']] = wallEdges(p, candidate);
      if (fits(p, candidate, placed, geometry: geometry)) return candidate;
    }
  }
  return null;
}

// Compare the normal result with continuous rows. Never trade capacity for
// alignment, or relax clearance on the sides occupied by chairs.
void compactLotoRows(Json p, bool vertical) {
  if (!['Petits côtés', 'Les deux'].contains(p['joining'])) return;
  final movable =
      tables(p)
          .where(
            (t) => t['fixed'] != true && furnitureUse(t) == furnitureUses.first,
          )
          .toList()
        ..sort(compareFurnitureNumbers);
  if (movable.length < 2 ||
      movable.any((t) => t['kind'] != 'table' || t['shape'] == 'cercle')) {
    return;
  }
  final along = vertical ? 'y' : 'x', across = vertical ? 'x' : 'y';
  final span = vertical ? 'h' : 'w', depth = vertical ? 'w' : 'h';
  final placed = movable
      .where((t) => t['unplacedByArrangement'] != true)
      .toList();
  if (placed.isEmpty) return;
  final fixed = physicalPlanItems(p)
      .where((t) => !movable.contains(t))
      .toList();
  final starts = <double>{for (final t in placed) number(t[along])};
  for (final obstacle in fixed.where((t) => !isSeatingFurniture(t))) {
    final bounds = furnitureAabb(obstacle);
    starts.add(
      number(bounds[along]) +
          number(bounds[span]) +
          (_needsZonePassage(p, obstacle) ? eventCirculation(p) : 0.0) +
          (number(bounds[depth]) > number(bounds[span])
              ? stagePassage(obstacle)
              : 0),
    );
  }
  final lines = <double>{for (final t in placed) number(t[across])};
  final limit = number(p['room'][vertical ? 'width' : 'height']);
  for (var i = 0; i <= min(600, limit * 10); i++) {
    lines.add(i / 10);
  }
  final offsets = lines.toList()..sort();
  final origins = starts.toList()..sort();
  int joins(List<Json> items) {
    var n = 0;
    for (final a in items) {
      if (items.any(
        (b) =>
            a != b &&
            joinedEdges(p, a, b)?.$1 == (vertical ? 'bottom' : 'right'),
      )) {
        n++;
      }
    }
    return n;
  }

  final old = joins(placed);
  if (placed.length == movable.length && old == placed.length - 1) return;
  final result = <Json>[];
  var budget = 6000;
  final minLength = movable.map((t) => number(t[span])).reduce(min);
  final roomLength = number(p['room'][vertical ? 'height' : 'width']);
  final maxInLine = minLength > 0
      ? max(1, ((roomLength + .000001) / minLength).floor())
      : movable.length;
  if (placed.length == movable.length &&
      placed.length - old <= (placed.length / maxInLine).ceil()) {
    return;
  }
  while (result.length < movable.length && budget > 0) {
    final existing = [...fixed, ...result];
    final geo = PlanGeometry(p, existing);
    var best = <Json>[];
    final first = movable[result.length];
    final length = number(p['room'][vertical ? 'height' : 'width']);
    for (final offset in offsets) {
      if (offset + number(first[depth]) > limit + .000001) break;
      for (final start in origins) {
        if (--budget < 0) break;
        if (start + number(first[span]) > length + .000001) break;
        if (start + (best.length + 1) * minLength > length + .000001) break;
        final seed = {...first, along: start, across: offset}
          ..remove('unplacedByArrangement');
        geo.blocked[first['id']] = wallEdges(p, seed);
        if (!fits(p, seed, existing, geometry: geo)) continue;
        final row = [seed];
        var chain = PlanGeometry.withItem(geo, seed);
        while (result.length + row.length < movable.length) {
          final t = movable[result.length + row.length];
          final pos = tableJoinPositions(p, t, row.last)[vertical ? 2 : 0];
          final next = {...t, 'x': pos.$1, 'y': pos.$2}
            ..remove('unplacedByArrangement');
          final extended = PlanGeometry.withItem(chain, next);
          if (joinedEdges(p, next, row.last) == null ||
              !fits(p, next, chain.items, geometry: extended)) {
            break;
          }
          chain = extended;
          row.add(next);
        }
        if (row.length > best.length) best = row;
        break;
      }
      if (budget <= 0 || result.length + best.length == movable.length) break;
    }
    if (best.isEmpty) break;
    result.addAll(best);
  }
  if (result.length < placed.length ||
      result.length == placed.length && joins(result) <= old) {
    return;
  }
  final all = [...fixed, ...result];
  final geo = PlanGeometry(p, all);
  if (result.any((t) => !fits(p, t, all, geometry: geo))) return;
  final before = PlanGeometry(p, [...fixed, ...placed]);
  if (result.fold<int>(0, (n, t) => n + geo.capacity(t)) <
      placed.fold<int>(0, (n, t) => n + before.capacity(t))) {
    return;
  }
  for (var i = 0; i < movable.length; i++) {
    if (i >= result.length) {
      movable[i]['unplacedByArrangement'] = true;
      continue;
    }
    movable[i]
      ..['x'] = result[i]['x']
      ..['y'] = result[i]['y']
      ..remove('unplacedByArrangement');
  }
}

int _arrangeFromTopLeft(Json p) {
  final originals = tables(p);
  final placed = physicalPlanItems(p)
      .where(
        (v) =>
            !isSeatingFurniture(v) ||
            v['fixed'] == true ||
            furnitureUse(v) == 'Service',
      )
      .map((v) => Map<String, dynamic>.from(v))
      .toList();
  final proposals = <String, Json>{};
  if (eventHasPmr(p)) p = {...p, '_placementNeighbors': placed};
  var failed = 0;
  final movable = originals
      .where((v) => v['fixed'] != true && furnitureUse(v) != 'Service')
      .toList();
  movable.sort((a, b) {
    final standOrder = (furnitureUse(b) == furnitureUses[1] ? 1 : 0).compareTo(
      furnitureUse(a) == furnitureUses[1] ? 1 : 0,
    );
    if (standOrder != 0) return standOrder;
    if (furnitureUse(a) == furnitureUses[1] &&
        furnitureUse(b) == furnitureUses[1]) {
      final model = compareStandModels(a, b);
      if (model != 0) return model;
    }
    final area = (number(b['w']) * number(b['h'])).compareTo(
      number(a['w']) * number(a['h']),
    );
    return area != 0 ? area : compareFurnitureNumbers(a, b);
  });
  final aisle = placed
      .where((v) => v['id'] == p['arrangementAisle'] && canAlignAlongZone(v))
      .firstOrNull;
  final anchored = <Json>[];
  final batch =
      aisle == null &&
          p['arrangementCorner'] != 'Centre' &&
          movable.any((t) => t['kind'] == 'table') &&
          ['Petits côtés', 'Les deux', 'Aucun'].contains(p['joining'])
      ? _PlacementRows(p, placed)
      : null;
  for (final t in movable) {
    placementProgress?.call(
      'Disposition du mobilier',
      proposals.length + failed,
      movable.length,
    );
    final aligned = aisle == null
        ? null
        : _alongAisle(p, t, aisle, placed, anchored);
    if (aligned != null) anchored.add(aligned);
    final candidate =
        aligned ??
        batch?.next(t) ??
        findPosition(
          p,
          t,
          placed,
          fromCorner: proposals.isEmpty && p['arrangementCorner'] != null,
          fromCenter: p['arrangementCorner'] == 'Centre',
          fillFromCorner:
              p['arrangementCorner'] != null &&
              p['arrangementCorner'] != 'Centre',
        );
    if (candidate == null) {
      failed++;
    } else {
      proposals[t['id'] as String] = candidate;
      batch?.accept(candidate);
      placed.add(candidate);
    }
  }
  for (final t in originals) {
    final candidate = proposals[t['id']];
    if (candidate != null) {
      t['x'] = candidate['x'];
      t['y'] = candidate['y'];
      t.remove('unplacedByArrangement');
    } else if (t['fixed'] != true && t['capacity'] != 0) {
      t['unplacedByArrangement'] = true;
    }
  }
  return failed;
}

/// Manual collective rotation keeps each table centre and its assignments.
/// Any resulting clearance conflict remains visible and can be undone.
void rotateTables(Json p) {
  for (final t in tables(p)) {
    rotateTable(t, p);
  }
}

void rotateTable(Json t, [Json? p]) {
  if (isPlanAnnotation(t)) {
    t['angle'] = (number(t['angle']) + 90) % 360;
    return;
  }
  if (t['audienceLayout'] == true || number(t['angle']) != 0) {
    t['angle'] = (number(t['angle']) + 90) % 360;
    return;
  }
  if (t['rotation'] == null && p != null) {
    final types = rows(p, 'types').where((type) => type['id'] == t['type']);
    if (types.isNotEmpty) {
      final type = types.first;
      t['rotation'] =
          (number(t['w']) < number(t['h'])) !=
              (number(type['w']) < number(type['h']))
          ? 90
          : 0;
    }
  }
  final w = number(t['w']), h = number(t['h']);
  t['x'] = number(t['x']) + (w - h) / 2;
  t['y'] = number(t['y']) + (h - w) / 2;
  t['w'] = h;
  t['h'] = w;
  if (t['sides'] == 'Un côté') {
    t['seatSide'] = rotateSeatingSide(t['seatSide'] ?? 'Bas', 90);
  }
  t['rotation'] = ((t['rotation'] as int? ?? 0) + 90) % 360;
}

bool propagateFurniture(Json p, Json oldType, Json newType) {
  var resized = false;
  final dimensionsChanged =
      oldType['w'] != newType['w'] ||
      oldType['h'] != newType['h'] ||
      oldType['shape'] != newType['shape'];
  for (final item in rows(
    p,
    'items',
  ).where((i) => i['type'] == newType['id'])) {
    final rotated = item['rotation'] != null
        ? (item['rotation'] as int) % 180 == 90
        : (number(item['w']) < number(item['h'])) !=
              (number(oldType['w']) < number(oldType['h']));
    if (dimensionsChanged) {
      final w = rotated ? newType['h'] : newType['w'];
      final h = rotated ? newType['w'] : newType['h'];
      resized = resized || item['w'] != w || item['h'] != h;
      item['w'] = w;
      item['h'] = h;
      item['rotation'] ??= rotated ? 90 : 0;
    }
    if (oldType['shape'] != newType['shape']) {
      item['kind'] = switch (newType['shape']) {
        'banc' => 'bench',
        'chaise' || 'chaise enfant' => 'chair',
        'emplacement PMR' => 'pmr',
        'autre' => 'other',
        _ => 'table',
      };
    }
    for (final key in ['capacity', 'shape', 'seating']) {
      item[key] = newType[key];
    }
    if (dimensionsChanged) {
      for (final g in rows(p, 'groups')) {
        final allocations = (g['standAlloc'] as List? ?? []);
        for (final a in allocations.where((a) => a['table'] == item['id'])) {
          if (a['whole'] == true) {
            a['offset'] = 0.0;
            a['length'] = standLength(item);
          } else if (number(a['offset']) + number(a['length']) >
              standLength(item)) {
            a['length'] = max(0, standLength(item) - number(a['offset']));
            g['placementReview'] = true;
          }
        }
        allocations.removeWhere(
          (a) => a['table'] == item['id'] && number(a['length']) <= 0,
        );
      }
    }
    if (newType['sides'] != null) item['sides'] = newType['sides'];
    if (newType['seatSide'] != null) {
      item['seatSide'] = rotateSeatingSide(
        newType['seatSide'],
        item['rotation'] as int? ?? (rotated ? 90 : 0),
      );
    }
  }
  final affected = tables(p).where((i) => i['type'] == newType['id']).toList();
  final usage =
      [
        'chaise',
        'chaise enfant',
        'banc',
        'emplacement PMR',
      ].contains(newType['shape'])
      ? furnitureUses.first
      : newType['usage'];
  if (usage != null) {
    // Apply the confirmed model usage and remove only incompatible allocations.
    changeFurnitureUsage(
      p,
      affected.map((i) => i['id'] as String).toSet(),
      usage,
    );
  }
  return resized;
}

bool canResizePlanObject(Json item) =>
    ['zone', 'obstacle', 'entry', 'exit', 'door'].contains(item['kind']) &&
    item['fixed'] != true;

/// Stable visual layering, without changing saved objects or collision checks.
List<Json> planPaintOrder(Json p) {
  final background = physicalPlanItems(p)
      .where((i) => !isSeatingFurniture(i))
      .toList();
  final zones = background.where((i) => i['kind'] == 'zone').toList();
  final positions = {for (var i = 0; i < zones.length; i++) zones[i]['id']: i};
  zones.sort((a, b) {
    final invisible = (a['zoneFill'] == 'Invisible' ? 0 : 1).compareTo(
      b['zoneFill'] == 'Invisible' ? 0 : 1,
    );
    return invisible != 0
        ? invisible
        : positions[a['id']]!.compareTo(positions[b['id']]!);
  });
  var zi = 0;
  final result = <Json>[
    ...rows(p, 'items').where((i) => i['kind'] == 'image'),
    ...rows(p, 'items').where((i) => i['kind'] == 'info'),
    ...rows(p, 'items').where(isLayoutArea),
    for (final item in background)
      if (item['kind'] == 'zone') zones[zi++] else item,
    ...rows(p, 'items').where(isSeatingFurniture),
    ...rows(p, 'items').where((i) => i['kind'] == 'arrow'),
    ...rows(p, 'items').where((i) => i['kind'] == 'text'),
  ];
  final saved = p['planLayerOrder'];
  if (saved is List) {
    final rank = {for (var n = 0; n < saved.length; n++) saved[n]: n};
    final fallback = {
      for (var n = 0; n < result.length; n++) result[n]['id']: saved.length + n,
    };
    result.sort(
      (a, b) => (rank[a['id']] ?? fallback[a['id']]!).compareTo(
        rank[b['id']] ?? fallback[b['id']]!,
      ),
    );
  }
  return result;
}

void resizeZone(
  Json p,
  Json item,
  Json origin,
  double dx,
  double dy,
  String corner, {
  bool preserveAspect = false,
}) {
  if (!canResizePlanObject(item)) return;
  if (number(origin['angle']) != 0 || preserveAspect) {
    final preview = {...item};
    if (resizeRotatedBox(
          preview,
          origin,
          dx,
          dy,
          corner.contains('right'),
          corner.contains('bottom'),
          preserveAspect: preserveAspect,
        ) &&
        furnitureCorners(preview).every(
          (v) =>
              v.x >= 0 &&
              v.y >= 0 &&
              v.x <= number(p['room']['width']) &&
              v.y <= number(p['room']['height']),
        )) {
      item.addAll(preview);
    }
    return;
  }

  final left = corner.contains('left'), top = corner.contains('top');
  final right = number(origin['x']) + number(origin['w']);
  final bottom = number(origin['y']) + number(origin['h']);
  final x = left
      ? (number(origin['x']) + dx).clamp(0.0, right - .2)
      : number(origin['x']);
  final y = top
      ? (number(origin['y']) + dy).clamp(0.0, bottom - .2)
      : number(origin['y']);
  var w = left
      ? right - x
      : (number(origin['w']) + dx).clamp(
          .2,
          max(.2, number(p['room']['width']) - x),
        );
  var h = top
      ? bottom - y
      : (number(origin['h']) + dy).clamp(
          .2,
          max(.2, number(p['room']['height']) - y),
        );
  if (['cercle', 'carré'].contains(item['shape'])) {
    w = h = min(w, h);
  }
  item['x'] = left ? right - w : x;
  item['y'] = top ? bottom - h : y;
  item['w'] = w;
  item['h'] = h;
}

enum PlanMarkerShape { circle, hexagon, triangle, square }

PlanMarkerShape planMarkerShape(String name) => switch (name) {
  'Mobilité / PMR' || 'Emplacement adapté' => PlanMarkerShape.hexagon,
  'Allergie' => PlanMarkerShape.triangle,
  'Chaise enfant' => PlanMarkerShape.square,
  _ => PlanMarkerShape.circle,
};

List<Point<double>> planMarkerVertices(PlanMarkerShape shape) =>
    switch (shape) {
      PlanMarkerShape.hexagon => const [
        Point(.25, 0.0),
        Point(.75, 0.0),
        Point(1.0, .5),
        Point(.75, 1.0),
        Point(.25, 1.0),
        Point(0.0, .5),
      ],
      PlanMarkerShape.triangle => const [
        Point(.5, 0.0),
        Point(1.0, 1.0),
        Point(0.0, 1.0),
      ],
      PlanMarkerShape.square => const [
        Point(0.0, 0.0),
        Point(1.0, 0.0),
        Point(1.0, 1.0),
        Point(0.0, 1.0),
      ],
      PlanMarkerShape.circle => const [],
    };

Map<String, int> planMarkerColors(Json p) {
  final names = <String>{
    'Mobilité / PMR',
    if (mealsEnabled(p)) 'Allergie',
    ...mealTotals(p).keys.map((meal) => 'Repas : $meal'),
    ...tables(p).expand((table) => tableMarkers(p, table['id'])),
  }.toList();
  const fixed = {
    'Mobilité / PMR': 0xff6a1b9a,
    'Chaise enfant': 0xffad1457,
    'Allergie': 0xffb71c1c,
    'Emplacement adapté': 0xff00838f,
    'Repas : Normal': 0xff1565c0,
    'Repas : Végétarien': 0xff2e7d32,
    'Repas : Sans gluten': 0xffef6c00,
    'Repas : Ne mange pas': 0xff37474f,
  };
  const custom = [
    0xffc2185b,
    0xff00acc1,
    0xffb79500,
    0xff6d4c41,
    0xff455a64,
    0xff7cb342,
    0xff5c6bc0,
    0xffd84315,
  ];
  var index = 0;
  final used = fixed.values.toSet();
  int nextCustomColor() {
    while (true) {
      final color = index < custom.length
          ? custom[index]
          : 0xff000000 | (((index * 0x9e3779) & 0x7f7f7f) + 0x303030);
      index++;
      if (used.add(color)) return color;
    }
  }

  return {for (final name in names) name: fixed[name] ?? nextCustomColor()};
}

/// Local marker centres in drawing units. Use the actual slot (including
/// manual assignments), not a second independent guess at the nearest seat.
Map<int, Point<double>> pmrMarkerPositions(
  Json p,
  Json table,
  PlanGeometry geo,
  double scale,
) {
  if (eventComfort(p)['preferMainAisles'] != 'Oui') return {};
  final people = tablePeople(p, table, geo);
  final points = placeLabelPositions(
    geo.view(table),
    people.length,
    geo.blocked[table['id']] ?? {},
  );
  final w = number(table['w']) * scale, h = number(table['h']) * scale;
  final result = <int, Point<double>>{};
  for (var slot = 0; slot < min(people.length, points.length); slot++) {
    if ((people[slot]?['seat']?['need'] ?? '').toString().trim().isEmpty) {
      continue;
    }
    final pos = points[slot] * scale;
    final inset = adaptedPlaces(table).any((a) => a['slot'] == slot)
        ? 20.0
        : 7.0;
    final mx = min(w / 2, inset), my = min(h / 2, inset);
    if (table['shape'] == 'cercle') {
      final center = Point(w / 2, h / 2);
      final delta = pos - center;
      result[slot] =
          center +
          delta *
              (max(0.0, min(w, h) / 2 - inset) / max(.001, delta.magnitude));
    } else {
      result[slot] = Point(pos.x.clamp(mx, w - mx), pos.y.clamp(my, h - my));
    }
  }
  return result;
}

Set<String> tableMarkers(Json p, String id) {
  final markers = <String>{};
  final matching = tables(p).where((t) => t['id'] == id);
  if (matching.isNotEmpty && adaptedPlaces(matching.first).isNotEmpty) {
    markers.add('Emplacement adapté');
  }
  final seats = <Json>[];
  for (final group in rows(p, 'groups')) {
    for (final index in groupTablePeople(group)[id] ?? <int>[]) {
      seats.add(individualSeat(group, index));
      if (index < (group['childChairs'] as int? ?? 0)) {
        markers.add('Chaise enfant');
      }
    }
  }
  for (final seat in seats) {
    if ((seat['need'] ?? '').toString().trim().isNotEmpty) {
      markers.add('Mobilité / PMR');
    }
    if (mealsEnabled(p) &&
        (seat['allergy'] ?? '').toString().trim().isNotEmpty) {
      markers.add('Allergie');
    }
    if (mealsEnabled(p) && (seat['meal'] ?? '').toString().isNotEmpty) {
      markers.add('Repas : ${seat['meal']}');
    }
  }
  return markers;
}

typedef MobilityCounts = ({int wheelchairs, int other, int companions});

MobilityCounts reservationMobility(Json group) {
  var wheelchairs = 0, other = 0;
  final companions = <int>{};
  final n = group['count'] as int;
  for (var i = 0; i < n; i++) {
    final seat = individualSeat(group, i);
    final need = seat['need'];
    if (need == 'Fauteuil') wheelchairs++;
    if (need == 'Autre mobilité') other++;
    final linked = int.tryParse('${seat['companion']}');
    if (linked == null || linked < 1 || linked > n || linked == i + 1) continue;
    final target = individualSeat(group, linked - 1);
    if (need != '' && target['need'] == '') {
      companions.add(linked);
    } else if (need == '' && target['need'] != '') {
      companions.add(i + 1);
    }
  }
  return (
    wheelchairs: wheelchairs,
    other: other,
    companions: companions.length,
  );
}

String? mobilityCountError(int count, MobilityCounts requested) {
  if (requested.wheelchairs < 0 ||
      requested.other < 0 ||
      requested.companions < 0) {
    return 'Les nombres de personnes doivent être positifs ou nuls.';
  }
  final needs = requested.wheelchairs + requested.other;
  if (needs + requested.companions > count) {
    return 'Les personnes ayant besoin d’une aide à la mobilité et leurs accompagnants sont compris dans les $count personnes du groupe. Réduisez les quantités ou augmentez le nombre de personnes.';
  }
  if (needs == 0 && requested.companions > 0) {
    return 'Indiquez qui a besoin d’un accompagnant en renseignant au moins un besoin de mobilité.';
  }
  return null;
}

/// Keep individual identities, meal details and pinned seats. Reuse existing
/// mobility assignments before allocating unassigned places.
void setReservationMobility(Json group, MobilityCounts requested) {
  final n = group['count'] as int;
  final error = mobilityCountError(n, requested);
  if (error != null) throw FormatException(error);
  if (reservationMobility(group) == requested && (group['needs'] ?? '') == '') {
    return;
  }
  final seats = List.generate(n, (i) => individualSeat(group, i));
  final remaining = {
    'Fauteuil': requested.wheelchairs,
    'Autre mobilité': requested.other,
  };
  final assisted = <int>[];
  final available = <int>[];
  final oldLinks = <int, int>{};
  for (var i = 0; i < n; i++) {
    final seat = seats[i];
    final linked = int.tryParse('${seat['companion']}');
    if (linked != null && linked > 0 && linked <= n && linked != i + 1) {
      if (seat['need'] != '' && seats[linked - 1]['need'] == '') {
        oldLinks[linked - 1] = i;
      } else if (seat['need'] == '' && seats[linked - 1]['need'] != '') {
        oldLinks[i] = linked - 1;
      }
    }
  }
  final linkedSeats = {...oldLinks.keys, ...oldLinks.values};
  for (var i = 0; i < n; i++) {
    final seat = seats[i];
    final need = seat['need'];
    if ((remaining[need] ?? 0) > 0) {
      remaining[need] = remaining[need]! - 1;
      assisted.add(i);
    } else {
      if (remaining.containsKey(need)) seat['need'] = '';
      available.add(i);
    }
    if (linkedSeats.contains(i)) seat['companion'] = '';
  }
  final children = group['childChairs'] as int? ?? 0;
  final free = [
    for (final i in available)
      if (i >= children && !oldLinks.containsKey(i)) i,
    for (final i in available)
      if (i >= children && oldLinks.containsKey(i)) i,
    for (final i in available)
      if (i < children) i,
  ];
  var next = 0;
  for (final entry in remaining.entries) {
    for (var j = 0; j < entry.value; j++) {
      final index = free[next++];
      seats[index]['need'] = entry.key;
      assisted.add(index);
    }
  }
  final helpers = [
    for (final i in free.skip(next))
      if (oldLinks.containsKey(i)) i,
    for (final i in free.skip(next))
      if (!oldLinks.containsKey(i)) i,
  ];
  for (var i = 0; i < requested.companions; i++) {
    final index = helpers[i];
    final previous = oldLinks[index];
    final target = previous != null && assisted.contains(previous)
        ? previous
        : assisted[i % assisted.length];
    seats[index]['companion'] = '${target + 1}';
  }
  group['needs'] = '';
  group['companion'] = 'Non';
  // Keep the original individual records. Other participants continue to
  // inherit the group defaults instead of receiving frozen meal choices.
  final original = (group['seats'] as List? ?? []).length;
  final last = seats.lastIndexWhere(
    (s) => s['need'] != '' || s['companion'] != '',
  );
  group['seats'] = seats.take(max(original, last + 1)).toList();
}

String reservationSpecialNeeds(Json group, {bool includeChildren = true}) {
  final counts = <String, int>{};
  for (var i = 0; i < group['count']; i++) {
    final need = (individualSeat(group, i)['need'] ?? '').toString().trim();
    if (need.isEmpty) continue;
    final label = need == 'Fauteuil' ? 'Fauteuil roulant' : need;
    counts[label] = (counts[label] ?? 0) + 1;
  }
  final children = group['childChairs'] as int? ?? 0;
  final companions = reservationMobility(group).companions;
  return [
    for (final entry in counts.entries) '${entry.key} : ${entry.value}',
    if (companions > 0) 'Accompagnants : $companions',
    if (includeChildren && children > 0) 'Chaise enfant : $children',
  ].join('\n');
}

Map<String, String> reservationPreferences(Json p, Json group) {
  final result = <String, String>{};
  final ids = rows(p, 'groups').map((g) => g['id']).toSet();
  for (final entry in (group['proximity'] as Map? ?? {}).entries) {
    if (ids.contains(entry.key) && entry.key != group['id']) {
      result[entry.key as String] = entry.value as String;
    }
  }
  for (final other in rows(p, 'groups')) {
    final mode = (other['proximity'] as Map? ?? {})[group['id']];
    if (mode != null && other['id'] != group['id']) {
      result[other['id'] as String] = mode as String;
    }
  }
  return result;
}

void setReservationPreference(
  Json p,
  Json group,
  String otherId,
  String? mode,
) {
  if (otherId == group['id'] ||
      !rows(p, 'groups').any((g) => g['id'] == otherId)) {
    throw const FormatException('Choisir une autre réservation existante');
  }
  if (mode != null && !['near', 'far'].contains(mode)) {
    throw const FormatException('Préférence invalide');
  }
  for (final other in rows(p, 'groups').where((g) => g['id'] == otherId)) {
    (other['proximity'] as Map?)?.remove(group['id']);
  }
  final preferences = Map<String, dynamic>.from(
    group['proximity'] as Map? ?? {},
  );
  preferences.remove(otherId);
  if (mode != null) preferences[otherId] = mode;
  group['proximity'] = preferences;
}

double tableDistance(Json a, Json b) => sqrt(
  pow(
        number(a['x']) +
            number(a['w']) / 2 -
            number(b['x']) -
            number(b['w']) / 2,
        2,
      ) +
      pow(
        number(a['y']) +
            number(a['h']) / 2 -
            number(b['y']) -
            number(b['h']) / 2,
        2,
      ),
);
List<Json> assignedTables(Json p, Json group) {
  final ids = {
    ...(group['alloc'] as List)
        .where((a) => a['count'] > 0)
        .map((a) => a['table']),
    ...(group['standAlloc'] as List? ?? []).map((a) => a['table']),
  };
  return tables(p).where((t) => ids.contains(t['id'])).toList();
}

double farPreferenceDistance(Json p) =>
    sqrt(
      pow(number(p['room']['width']), 2) + pow(number(p['room']['height']), 2),
    ) /
    2;
double preferenceScore(Json p, Json group, Json table) {
  var score = 0.0;
  final preferences = reservationPreferences(p, group);
  for (final other in rows(p, 'groups')) {
    final mode = preferences[other['id']];
    if (mode == null) continue;
    final positions = assignedTables(p, other);
    if (positions.isEmpty) continue;
    final distance = positions.map((t) => tableDistance(table, t)).reduce(min);
    score += mode == 'near' ? distance : -2 * distance;
  }
  for (final preference in reservationPlacePreferences(group).entries) {
    final places = proximityPlaces(p, preference.key);
    if (places.isEmpty || !accessCompatible(p, places.single, group)) continue;
    final distance = places
        .map((place) => tableDistance(table, place))
        .reduce(min);
    score += preference.value == 'near' ? distance : -2 * distance;
  }
  return score;
}

/// Recheck mobility on the proposed plan without reassigning unrelated groups.
/// Only transfer a complete, verified proposal back from the working copy.
void reconcileMobility(Json p, Set<String> ids) {
  if (ids.isEmpty || freeSeating(p) || !eventHasPmr(p)) return;
  final groups = rows(p, 'groups');
  final items = rows(p, 'items');
  final geo = PlanGeometry(p, items);
  final affected = <String>{
    for (final t in tables(p))
      if (ids.contains(t['id']) &&
          geo.hasPmr(t) &&
          (occupancy(p, t['id']) > geo.capacity(t) ||
              !fits(p, t, items, geometry: geo)))
        t['id'],
  };
  final candidates = <String>{};
  for (final g in groups) {
    if (g['locked'] == true ||
        g['waiting'] == true ||
        isStandBooking(g) ||
        (g['seats'] as List? ?? []).any(
          (s) => s['fixed'] == true || s['slot'] != null,
        )) {
      continue;
    }
    final assignments = groupTablePeople(g);
    if (assignments.keys.any((id) => !ids.contains(id))) continue;
    if (assignments.keys.any(affected.contains) ||
        groupHasPmr(g) &&
            assignments.values.expand((v) => v).length < g['count']) {
      candidates.add(g['id']);
    }
  }
  if (candidates.isEmpty) return;
  final trial = clone(p);
  for (final g in rows(trial, 'groups')) {
    if (!candidates.contains(g['id'])) g['locked'] = true;
  }
  allocate(trial, eligible: ids);
  final proposed = rows(
    trial,
    'groups',
  ).where((g) => candidates.contains(g['id'])).toList();
  final changes = <Json, Json>{};
  for (final g in proposed) {
    final original = groups.firstWhere((v) => v['id'] == g['id']);
    final assigned = groupTablePeople(g).values
        .fold<int>(0, (n, v) => n + v.length);
    if (assigned == g['count']) changes[original] = g;
  }
  if (changes.isEmpty) return;
  final check = {
    ...p,
    'groups': <Json>[for (final g in groups) changes[g] ?? g],
  };
  final finalGeo = PlanGeometry(check, items);
  final touched = {
    for (final g in [...changes.keys, ...changes.values])
      ...groupTablePeople(g).keys,
  };
  for (final t in tables(check).where((t) => touched.contains(t['id']))) {
    if (occupancy(check, t['id']) > finalGeo.capacity(t) ||
        !fits(check, t, items, geometry: finalGeo)) {
      return;
    }
  }
  for (final e in changes.entries) {
    e.key['alloc'] = e.value['alloc'];
    if (e.value['seats'] != null) e.key['seats'] = e.value['seats'];
  }
}

int pendingMobility(Json p) {
  var pending = 0;
  for (final g in rows(p, 'groups')) {
    if (g['waiting'] == true || isStandBooking(g) || !groupHasPmr(g)) continue;
    final placed = groupTablePeople(g).values.expand((v) => v).toSet();
    for (var i = 0; i < g['count']; i++) {
      if (!placed.contains(i) && (individualSeat(g, i)['need'] ?? '') != '') {
        pending++;
      }
    }
  }
  return pending;
}

// Provisional place loss for a stock estimate. Once seats have been assigned
// the actual side widths and explicit adapted spaces determine the capacity.
int pendingTableAllowance(Json p) {
  if (freeSeating(p)) return 0;
  final pending = pendingMobility(p);
  if (pending == 0) return 0;
  final reserved = tables(p)
      .where((t) => !tableOutsideRoom(p, t))
      .fold<int>(
        0,
        (sum, t) =>
            sum +
            (t['kind'] == 'pmr'
                ? max(0, 1 - occupancy(p, t['id']))
                : max(
                    0,
                    adaptedPlaces(t).length - _assignedMobility(p, t).length,
                  )),
      );
  final c = eventComfort(p);
  final width = number(c['seatWidth']);
  if (width <= 0) return 0;
  return max(0, pending - reserved) *
      max(0, ((number(c['pmrSeatWidth']) - width) / width - .000001).ceil());
}

void allocate(Json p, {Set<String>? eligible}) {
  if (rows(p, 'groups').any((g) => g['waiting'] == true)) {
    final original = rows(p, 'groups');
    p['groups'] = original.where((g) => g['waiting'] != true).toList();
    try {
      allocate(p, eligible: eligible);
    } finally {
      p['groups'] = original;
    }
    return;
  }
  if (eligible == null) allocateStands(p);
  if (freeSeating(p)) return;
  if (tables(p).any((t) => t['kind'] != 'table' || t['blockedSlots'] != null) ||
      rows(p, 'groups').any(
        (g) =>
            !isStandBooking(g) &&
            (g['seats'] as List? ?? []).any(
              (s) => s['fixed'] == true && s['slot'] != null,
            ),
      )) {
    allocateNumberedSeats(p, eligible: eligible);
    return;
  }
  final ts =
      tables(p)
          .where(
            (t) =>
                furnitureUse(t) == 'Places assises' &&
                (eligible == null || eligible.contains(t['id'])),
          )
          .toList()
        ..sort((a, b) {
          final row = (number(a['y']) / 1.5).floor().compareTo(
            (number(b['y']) / 1.5).floor(),
          );
          return row == 0 ? number(a['x']).compareTo(number(b['x'])) : row;
        });
  for (final g in rows(
    p,
    'groups',
  ).where((g) => g['locked'] != true && !isStandBooking(g))) {
    g['alloc'] = <Json>[];
  }
  final gs =
      rows(
          p,
          'groups',
        ).where((g) => g['locked'] != true && !isStandBooking(g)).toList()
        ..sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
  if (ts.any((t) => adaptedPlaces(t).isNotEmpty)) {
    int mobility(Json g) => List.generate(
      g['count'],
      (i) => individualSeat(g, i),
    ).where((s) => s['need'] == 'Fauteuil').length;
    gs.sort((a, b) {
      final priority = mobility(b).compareTo(mobility(a));
      return priority == 0
          ? (b['count'] as int).compareTo(a['count'] as int)
          : priority;
    });
  }
  final geo = PlanGeometry(p, rows(p, 'items'));
  final usable = ts
      .where((t) => fits(p, t, rows(p, 'items'), geometry: geo))
      .toList();
  final used = {for (final t in ts) t['id']: occupancy(p, t['id'])};
  final preferences = {
    for (final g in rows(p, 'groups')) g['id']: reservationPreferences(p, g),
  };
  final groupsById = {for (final g in rows(p, 'groups')) g['id']: g};
  final ranks = {for (var i = 0; i < gs.length; i++) gs[i]['id']: i};
  final hasPreferences =
      preferences.values.any((v) => v.isNotEmpty) ||
      gs.any((g) => reservationPlacePreferences(g).isNotEmpty);
  while (gs.isNotEmpty) {
    if (hasPreferences) {
      int linksToPlaced(Json group) =>
          preferences[group['id']]!.keys
              .where((id) => (groupsById[id]!['alloc'] as List).isNotEmpty)
              .length +
          reservationPlacePreferences(group).keys
              .where(
                (id) => groupProximityTargets(
                  p,
                  group,
                ).any((item) => item['id'] == id),
              )
              .length;
      gs.sort((a, b) {
        if (ts.any((t) => adaptedPlaces(t).isNotEmpty)) {
          int wheelchairs(Json group) => List.generate(
            group['count'] as int,
            (i) => individualSeat(group, i),
          ).where((seat) => seat['need'] == 'Fauteuil').length;
          final adaptedPriority = wheelchairs(b).compareTo(wheelchairs(a));
          if (adaptedPriority != 0) return adaptedPriority;
        }
        final linked = linksToPlaced(b).compareTo(linksToPlaced(a));
        if (linked != 0) return linked;
        final degree = preferences[b['id']]!.length.compareTo(
          preferences[a['id']]!.length,
        );
        if (degree != 0) return degree;
        final count = (b['count'] as int).compareTo(a['count'] as int);
        return count != 0 ? count : ranks[a['id']]!.compareTo(ranks[b['id']]!);
      });
    }
    final g = gs.removeAt(0);
    var left = g['count'] as int;
    final forbidden = <String>{};
    for (final other in rows(
      p,
      'groups',
    ).where((v) => v['id'] == g['separate'] || v['separate'] == g['id'])) {
      forbidden.addAll(
        (other['alloc'] as List).map((a) => a['table'] as String),
      );
    }
    final allowed = usable
        .where(
          (t) =>
              (g['reserved'] == null ||
                  g['reserved'] == '' ||
                  t['id'] == g['reserved']) &&
              !forbidden.contains(t['id']),
        )
        .toList();
    final wheelchair = List.generate(
      g['count'],
      (i) => individualSeat(g, i),
    ).where((s) => s['need'] == 'Fauteuil').length;
    if (wheelchair > 0) {
      final ranks = {
        for (var i = 0; i < allowed.length; i++) allowed[i]['id']: i,
      };
      int availableAdapted(Json t) {
        final people = tablePeople(p, t, geo);
        return adaptedPlaces(t)
            .where(
              (place) =>
                  place['slot'] < people.length &&
                  people[place['slot']] == null,
            )
            .length;
      }

      allowed.sort((a, b) {
        final score = min(
          wheelchair,
          availableAdapted(b),
        ).compareTo(min(wheelchair, availableAdapted(a)));
        return score == 0 ? ranks[a['id']]!.compareTo(ranks[b['id']]!) : score;
      });
    }
    if (preferences[g['id']]!.isNotEmpty ||
        reservationPlacePreferences(g).isNotEmpty) {
      final scores = {
        for (final t in allowed) t['id']: preferenceScore(p, g, t),
      };
      final initialOrder = {
        for (var i = 0; i < allowed.length; i++) allowed[i]['id']: i,
      };
      allowed.sort((a, b) {
        final score = scores[a['id']]!.compareTo(scores[b['id']]!);
        return score != 0
            ? score
            : initialOrder[a['id']]!.compareTo(initialOrder[b['id']]!);
      });
    }
    if (groupHasPmr(g) && eventComfort(p)['preferMainAisles'] == 'Oui') {
      final guides = mainAisleGuides(p);
      final mobility =
          List.generate(g['count'] as int, (i) => individualSeat(g, i))
              .where(
                (seat) => (seat['need'] ?? '').toString().trim().isNotEmpty,
              )
              .length;
      final scores = <String, double>{};
      for (final t in allowed) {
        final slots = adaptedPlaces(t).isEmpty
            ? List.generate(geo.capacity(t), (i) => i)
            : adaptedPlaces(t).map((place) => place['slot'] as int).toList();
        scores[t['id']] = slots.isEmpty
            ? double.infinity
            : slots
                  .map((slot) => pmrPlaceDistance(p, t, slot, guides, geo))
                  .reduce(min);
      }
      final order = {
        for (var i = 0; i < allowed.length; i++) allowed[i]['id']: i,
      };
      int available(Json t) => adaptedPlaces(t)
          .where(
            (place) =>
                place['slot'] < geo.capacity(t) &&
                tablePeople(p, t, geo)[place['slot']] == null,
          )
          .length;
      final free = {
        for (final t in allowed) t['id']: min(mobility, available(t)),
      };
      allowed.sort((a, b) {
        final adapted = free[b['id']]!.compareTo(free[a['id']]!);
        if (adapted != 0) return adapted;
        final distance = scores[a['id']]!.compareTo(scores[b['id']]!);
        return distance != 0
            ? distance
            : order[a['id']]!.compareTo(order[b['id']]!);
      });
    }
    if (_pairedEvent(p) &&
        !groupHasPmr(g) &&
        preferences[g['id']]!.isEmpty &&
        reservationPlacePreferences(g).isEmpty &&
        (g['separate'] ?? '') == '') {
      final occupiedRows = {
        for (final t in usable)
          if (used[t['id']]! > 0) geo.root(t['id']),
      };
      final rank = {
        for (var i = 0; i < allowed.length; i++) allowed[i]['id']: i,
      };
      int priority(Json t) {
        final n = used[t['id']]!;
        if (n > 0 && geo.capacity(t) - n == left) return 0;
        if (n > 0) return 1;
        if (occupiedRows.contains(geo.root(t['id']))) return 2;
        return 3;
      }

      allowed.sort((a, b) {
        final cmp = priority(a).compareTo(priority(b));
        return cmp != 0 ? cmp : rank[a['id']]!.compareTo(rank[b['id']]!);
      });
    }
    final whole = allowed
        .where((t) => geo.capacity(t) - used[t['id']]! >= left)
        .toList();
    final mostFree = allowed.isEmpty
        ? 0
        : allowed
              .map((t) => max(0, geo.capacity(t) - used[t['id']]!))
              .reduce(max);
    final anchor =
        whole.firstOrNull ??
        (wheelchair == 0
            ? allowed
                  .where((t) => geo.capacity(t) - used[t['id']]! == mostFree)
                  .firstOrNull
            : null) ??
        allowed.firstOrNull;
    final order = whole.isNotEmpty
        ? [whole.first, ...allowed.where((t) => t != whole.first)]
        : [?anchor, ...allowed.where((t) => t != anchor)];
    final block = whole.isEmpty && _pairedEvent(p) && !groupHasPmr(g)
        ? _joinedBookingBlock(p, allowed, geo, used, left)
        : const <Json>[];
    final remaining = block.isEmpty
        ? [...order]
        : [...block, ...order.where((t) => !block.contains(t))];
    final selected = <Json>[];
    while (left > 0 && remaining.isNotEmpty) {
      if (selected.isNotEmpty && selected.length >= block.length) {
        final ranks = {
          for (var i = 0; i < remaining.length; i++) remaining[i]['id']: i,
        };
        double distance(Json t) =>
            selected.map((a) => tableDistance(t, a)).reduce(min);
        remaining.sort((a, b) {
          final completes = (geo.capacity(b) - used[b['id']]! >= left ? 1 : 0)
              .compareTo(geo.capacity(a) - used[a['id']]! >= left ? 1 : 0);
          if (completes != 0) return completes;
          if (_pairedEvent(p)) {
            bool adjacent(Json t) =>
                selected.any((u) => joinedEdges(p, t, u) != null);
            if (adjacent(a) != adjacent(b)) return adjacent(a) ? -1 : 1;
          }
          final near = distance(a).compareTo(distance(b));
          return near != 0 ? near : ranks[a['id']]!.compareTo(ranks[b['id']]!);
        });
      }
      final t = remaining.removeAt(0);
      var take = min(left, max(0, geo.capacity(t) - used[t['id']]!));
      if (take > 0 && groupHasPmr(g)) {
        // Simulate this part of the group before committing. A wheelchair
        // changes both the remaining seats and the adjacent passage.
        final allocations = g['alloc'] as List;
        final trial = <String, dynamic>{'table': t['id'], 'count': take};
        allocations.add(trial);
        final items = rows(p, 'items');
        while (take > 0) {
          trial['count'] = take;
          final candidate = PlanGeometry(p, items);
          if (candidate.capacity(t) >= used[t['id']]! + take &&
              fits(p, t, items, geometry: candidate)) {
            break;
          }
          take--;
        }
        allocations.removeLast();
      }
      if (take > 0) {
        selected.add(t);
        (g['alloc'] as List).add({'table': t['id'], 'count': take});
        used[t['id']] = used[t['id']]! + take;
        left -= take;
      }
      if (left == 0) break;
    }
    if (left == 0) g['placementReview'] = false;
  }
  if (_pairedEvent(p) && p['joining'] != 'Aucun') {
    _packJoinedGroups(p, usable, geo);
  }
}

// Only redistribute whole, unconstrained bookings. A group already spanning
// tables keeps its seats, including the remaining pair at the end of its row.
void _packJoinedGroups(Json p, List<Json> usable, PlanGeometry geo) {
  final groups = rows(p, 'groups');
  final byTable = <String, List<Json>>{};
  for (final g in groups) {
    for (final a in (g['alloc'] as List).cast<Json>()) {
      (byTable[a['table']] ??= <Json>[]).add(g);
    }
  }
  bool flexible(Json g) =>
      g['locked'] != true &&
      !groupHasPmr(g) &&
      !isStandBooking(g) &&
      (g['alloc'] as List).length == 1 &&
      g['alloc'][0]['count'] == g['count'] &&
      (g['reserved'] ?? '') == '' &&
      (g['separate'] ?? '') == '' &&
      reservationPreferences(p, g).isEmpty &&
      reservationPlacePreferences(g).isEmpty &&
      !groups.any(
        (v) =>
            v['separate'] == g['id'] ||
            reservationPreferences(p, v).containsKey(g['id']),
      ) &&
      !(g['seats'] as List? ?? []).any((s) => s['slot'] != null);
  final partial = usable
      .where(
        (t) =>
            byTable[t['id']]?.length == 1 &&
            t['sides'] == 'Longs côtés' &&
            occupancy(p, t['id']) < geo.capacity(t) &&
            flexible(byTable[t['id']]!.single),
      )
      .toList();
  final done = <String>{};
  for (final a in partial) {
    if (done.contains(a['id'])) continue;
    for (final b in partial) {
      if (a == b || done.contains(b['id']) || !geo.sameAssembly(a, b)) continue;
      final edge = joinedEdges(p, a, b)?.$1;
      if (edge != (number(a['w']) >= number(a['h']) ? 'right' : 'bottom')) {
        continue;
      }
      final x = byTable[a['id']]!.single, y = byTable[b['id']]!.single;
      final first = x['count'] >= y['count'] ? x : y;
      final next = first == x ? y : x;
      final n = first['count'] as int, m = next['count'] as int;
      final fill = geo.capacity(b) - n;
      if (fill <= 0 || m - fill > geo.capacity(a)) continue;
      first['alloc'] = <Json>[
        {'table': b['id'], 'count': n},
      ];
      next['alloc'] = <Json>[
        {'table': b['id'], 'count': min(fill, m)},
        if (m > fill) {'table': a['id'], 'count': m - fill},
      ];
      done.addAll([a['id'], b['id']]);
      break;
    }
  }
}

Map<String, int> mealTotals(Json p) {
  if (!mealsEnabled(p)) return {};
  final totals = {for (final m in p['meals']) m as String: 0};
  for (final g in rows(p, 'groups')) {
    final seats = (g['seats'] as List? ?? []).cast<Json>();
    for (var i = 0; i < g['count']; i++) {
      final meal = i < seats.length
          ? seats[i]['meal'] as String
          : g['meal'] as String;
      totals[meal] = (totals[meal] ?? 0) + 1;
    }
  }
  return totals;
}

List<Point<double>> placeLabelPositions(
  Json table,
  int count,
  Set<String> blocked,
) {
  if (table['_obliqueSeatPositions'] is List<Point<double>>) {
    return (table['_obliqueSeatPositions'] as List<Point<double>>)
        .take(count)
        .toList();
  }
  final positions = <Point<double>>[];
  if (count == 0) return positions;
  if (table['kind'] != 'table') {
    return List.generate(
      count,
      (i) => number(table['w']) >= number(table['h'])
          ? Point(number(table['w']) * (i + .5) / count, number(table['h']) / 2)
          : Point(
              number(table['w']) / 2,
              number(table['h']) * (i + .5) / count,
            ),
    );
  }
  final width = number(table['w']), height = number(table['h']);
  final turns = ((table['rotation'] as int? ?? 0) ~/ 90) % 4;
  if (turns != 0) {
    const names = ['top', 'right', 'bottom', 'left'];
    final original = {
      ...table,
      'rotation': 0,
      'w': turns.isOdd ? height : width,
      'h': turns.isOdd ? width : height,
    };
    if (table['sides'] == 'Un côté') {
      original['seatSide'] = rotateSeatingSide(
        table['seatSide'] ?? 'Bas',
        (4 - turns) * 90,
      );
    }
    final previousBlocked = blocked
        .map((edge) => names[(names.indexOf(edge) + 4 - turns) % 4])
        .toSet();
    for (final point in placeLabelPositions(original, count, previousBlocked)) {
      var x = point.x,
          y = point.y,
          w = number(original['w']),
          h = number(original['h']);
      for (var turn = 0; turn < turns; turn++) {
        final oldX = x;
        x = h - y;
        y = oldX;
        final oldW = w;
        w = h;
        h = oldW;
      }
      positions.add(Point(x, y));
    }
    return positions;
  }
  if (table['shape'] == 'cercle' && table['sides'] != 'Un côté') {
    for (var i = 0; i < count; i++) {
      final angle = 2 * pi * i / count;
      positions.add(
        Point(
          width / 2 + (width / 2 + .25) * cos(angle),
          height / 2 + (height / 2 + .25) * sin(angle),
        ),
      );
    }
    return positions;
  }
  final edges = seatedEdges(table).entries
      .where((edge) => !blocked.contains(edge.key))
      .toList();
  if (edges.isEmpty) return positions;
  final total = edges.fold<double>(0, (sum, edge) => sum + edge.value);
  final counts = edges
      .map((edge) => (count * edge.value / total).floor())
      .toList();
  var left = count - counts.fold<int>(0, (sum, value) => sum + value);
  final remainder = List.generate(edges.length, (i) => i)
    ..sort(
      (a, b) => (count * edges[b].value / total - counts[b]).compareTo(
        count * edges[a].value / total - counts[a],
      ),
    );
  for (final index in remainder) {
    if (left-- > 0) counts[index]++;
  }
  if (adaptedPlaces(table).isNotEmpty) {
    final widths = List.generate(count, (slot) {
      final match = adaptedPlaces(table)
          .where((place) => place['slot'] == slot);
      return match.isEmpty
          ? number(table['_seatWidth'], .6)
          : number(match.first['width'], .9);
    });
    // Partition consecutive numbered places across the available seated edges.
    // Prefer the usual distribution, while leaving the configured widths intact.
    var states = <int, (double, List<int>)>{0: (0, <int>[])};
    for (var edge = 0; edge < edges.length; edge++) {
      final next = <int, (double, List<int>)>{};
      for (final state in states.entries) {
        var extent = 0.0;
        for (var take = 0; take <= count - state.key; take++) {
          if (take > 0) extent += widths[state.key + take - 1];
          if (extent > edges[edge].value + .000001) break;
          final end = state.key + take,
              cost = state.value.$1 + pow(take - counts[edge], 2);
          if (!next.containsKey(end) || cost < next[end]!.$1) {
            next[end] = (cost.toDouble(), [...state.value.$2, take]);
          }
        }
      }
      states = next;
    }
    final proposal = states[count];
    if (proposal != null) {
      for (var edge = 0; edge < counts.length; edge++) {
        counts[edge] = proposal.$2[edge];
      }
    }
  }
  for (var edge = 0; edge < edges.length; edge++) {
    final firstSlot = positions.length;
    final widths = List.generate(counts[edge], (i) {
      final matching = adaptedPlaces(table)
          .where((place) => place['slot'] == firstSlot + i);
      return matching.isEmpty
          ? number(table['_seatWidth'], .6)
          : number(matching.first['width'], .9);
    });
    final extent = widths.fold<double>(0, (sum, width) => sum + width);
    var consumed = 0.0;
    for (var i = 0; i < counts[edge]; i++) {
      final fraction = (consumed + widths[i] / 2) / extent;
      consumed += widths[i];
      positions.add(switch (edges[edge].key) {
        'top' => Point(width * fraction, -.25),
        'bottom' => Point(width * fraction, height + .25),
        'left' => Point(-.25, height * fraction),
        _ => Point(width + .25, height * fraction),
      });
    }
  }
  return positions;
}

List<String?> tablePlaceLabels(Json p, Json table, [PlanGeometry? geometry]) {
  return tablePeople(p, table, geometry)
      .map(
        (person) => person == null
            ? null
            : (person['seat']['name'] ?? '').toString().trim().isEmpty
            ? person['group']['name'] as String
            : person['seat']['name'] as String,
      )
      .toList();
}

List<Json> adaptedPlaces(Json table) =>
    (table['adaptedPlaces'] as List? ?? []).cast<Json>();

Json individualSeat(Json group, int index) {
  final seats = (group['seats'] as List? ?? []).cast<Json>();
  return {
    'number': index + 1,
    'name': '',
    'meal': group['meal'] ?? '',
    // A legacy or imported group-level indication describes one person.
    'need': index == 0 ? group['needs'] ?? '' : '',
    'allergy': group['allergy'] ?? '',
    'companion':
        index == 1 &&
            seats.isEmpty &&
            (group['companion'] == true || group['companion'] == 'Oui') &&
            (group['needs'] ?? '') != ''
        ? '1'
        : '',
    if (index < seats.length) ...seats[index],
  };
}

/// Remove stale position references in an editing draft, preserving identities.
void pruneIndividualPlaces(Json p, Json group) {
  final allowed = assignedTables(p, group);
  for (final seat in (group['seats'] as List? ?? []).cast<Json>()) {
    if (seat['table'] == null) continue;
    final matching = allowed
        .where((table) => table['id'] == seat['table'])
        .toList();
    if (matching.isEmpty) {
      seat.remove('table');
      seat.remove('slot');
    } else if (seat['slot'] != null &&
        (seat['slot'] < 0 ||
            seat['slot'] >= effectiveCapacity(p, matching.first))) {
      seat.remove('slot');
    }
  }
}

Map<String, List<int>> groupTablePeople(Json group) {
  final budget = <String, int>{};
  for (final allocation in (group['alloc'] as List).cast<Json>()) {
    budget[allocation['table']] =
        (budget[allocation['table']] ?? 0) + (allocation['count'] as int);
  }
  final result = {for (final id in budget.keys) id: <int>[]};
  final assigned = <int>{};
  for (var i = 0; i < group['count']; i++) {
    final id = individualSeat(group, i)['table'];
    if (budget.containsKey(id) && result[id]!.length < budget[id]!) {
      result[id]!.add(i);
      assigned.add(i);
    }
  }
  // When the group spans tables, reserve two places together before filling
  // the remaining anonymous seats. Explicit assignments have already won.
  if (group['locked'] != true && budget.length > 1) {
    for (var i = 0; i < group['count']; i++) {
      final linked = int.tryParse(
        "${individualSeat(group, i)['companion'] ?? ''}",
      );
      if (linked == null ||
          linked < 1 ||
          linked > group['count'] ||
          linked == i + 1) {
        continue;
      }
      final pair = {i, linked - 1};
      final missing = pair.difference(assigned);
      if (missing.isEmpty) continue;
      final target = budget.keys
          .where(
            (id) =>
                budget[id]! - result[id]!.length >= missing.length &&
                (missing.length == 2 || result[id]!.any(pair.contains)),
          )
          .firstOrNull;
      if (target != null) {
        result[target]!.addAll(missing);
        assigned.addAll(missing);
      }
    }
  }
  for (var i = 0; i < group['count']; i++) {
    if (assigned.contains(i)) continue;
    for (final id in budget.keys) {
      if (result[id]!.length < budget[id]!) {
        result[id]!.add(i);
        break;
      }
    }
  }
  for (final indices in result.values) {
    indices.sort();
  }
  return result;
}

bool _pairedEvent(Json p) {
  final activities = eventActivities(p);
  return !(activities.any((a) => a == 'Marché de Noël' || a == 'Brocante') ||
      !(activities.contains('Loto') ||
          activities.contains('Repas') ||
          activities.contains('Soirée') && mealsEnabled(p) ||
          activities.contains('Personnalisé') && p['mealService'] == 'Oui'));
}

/// Only change the order in which free places are tried. Seat numbers and
/// their coordinates must stay stable for pinned guests, PMR and exports.
List<int> _seatOrder(
  Json p,
  Json table,
  PlanGeometry geo,
  int capacity,
  bool Function(int) occupied,
) {
  final slots = List.generate(capacity, (i) => i);
  if (capacity < 2 ||
      table['kind'] != 'table' ||
      table['sides'] == 'Un côté' ||
      furnitureUse(table) != furnitureUses.first) {
    return slots;
  }
  if (!_pairedEvent(p)) return slots;
  final blocked = Set<int>.from(table['blockedSlots'] as List? ?? []);
  final points = placeLabelPositions(
    geo.view(table),
    capacity,
    geo.blocked[table['id']] ?? {},
  );
  final w = number(table['w']), h = number(table['h']);
  final remaining = {
    for (final i in slots)
      if (!blocked.contains(i) && i < points.length) i,
  };
  final complete = <int>[], pairs = <int>[];
  void pair(int a, int b) {
    remaining.remove(a);
    remaining.remove(b);
    if (occupied(a) != occupied(b)) {
      complete.add(occupied(a) ? b : a);
    } else if (!occupied(a)) {
      pairs.addAll([a, b]);
    }
  }

  if (table['shape'] == 'cercle') {
    final half = capacity ~/ 2;
    for (var i = 0; i < half; i++) {
      if (remaining.contains(i) && remaining.contains(i + half)) {
        pair(i, i + half);
      }
    }
  } else {
    // Start at the occupied joint, leaving spare pairs at the outer end.
    final far = w >= h ? 'right' : 'bottom';
    final near = w >= h ? 'left' : 'top';
    var reverse = false;
    if (p['joining'] != 'Aucun') {
      for (final other in geo.items) {
        if (other['id'] == table['id'] || other['kind'] != 'table') continue;
        final edge = joinedEdges(p, table, other)?.$1;
        if ((edge == near || edge == far) && occupancy(p, other['id']) > 0) {
          if (edge == near) {
            reverse = false;
            break;
          }
          reverse = true;
        }
      }
    }
    // Long edges first, then any seats at the ends. Unequal widths and
    // rotations can put opposite seats at different numbered offsets.
    for (final horizontal in [w >= h, w < h]) {
      double across(int i) => horizontal ? points[i].y : points[i].x;
      double along(int i) => horizontal ? points[i].x : points[i].y;
      final first = remaining.where((i) => across(i) < 0).toList();
      final other = remaining
          .where((i) => across(i) > (horizontal ? h : w))
          .toList();
      final matches =
          [
            for (final i in first)
              for (final j in other) (i, j, (along(i) - along(j)).abs()),
          ]..sort((a, b) {
            final difference = a.$3.compareTo(b.$3);
            if (difference != 0) return difference;
            if (reverse && horizontal == (w >= h)) {
              return along(b.$1).compareTo(along(a.$1));
            }
            return a.$1.compareTo(b.$1);
          });
      for (final (i, j, _) in matches) {
        if (remaining.contains(i) && remaining.contains(j)) pair(i, j);
      }
    }
  }
  return [...complete, ...pairs, ...remaining];
}

/// Quantities remain the source of truth; individual places follow allocations.
List<Json?> tablePeople(Json p, Json table, [PlanGeometry? geometry]) {
  final geo = geometry ?? PlanGeometry(p, rows(p, 'items'));
  final capacity = effectiveCapacity(p, table, geometry);
  final result = List<Json?>.filled(capacity, null);
  final blockedSlots = Set<int>.from(table['blockedSlots'] as List? ?? []);
  final people = <Json>[];
  for (final group in rows(p, 'groups')) {
    for (final index in groupTablePeople(group)[table['id']] ?? <int>[]) {
      people.add({
        'group': group,
        'index': index,
        'seat': individualSeat(group, index),
      });
    }
  }
  final pending = <Json>[];
  for (final person in people) {
    final seat = person['seat'];
    final slot = seat['table'] == table['id']
        ? int.tryParse('${seat['slot']}')
        : null;
    if (slot != null &&
        slot >= 0 &&
        slot < capacity &&
        !blockedSlots.contains(slot) &&
        result[slot] == null) {
      result[slot] = person;
    } else {
      pending.add(person);
    }
  }
  final spaces = pending.any((person) => (person['seat']['need'] ?? '') != '')
      ? adaptedPlaces(geo.view(table))
      : const <Json>[];
  bool prefer(Json person) =>
      (person['seat']['need'] ?? '').toString().trim().isNotEmpty;
  final order = {for (var i = 0; i < pending.length; i++) pending[i]: i};
  if (spaces.isNotEmpty || eventComfort(p)['preferMainAisles'] == 'Oui') {
    pending.sort((a, b) {
      final priority = (prefer(b) ? 1 : 0).compareTo(prefer(a) ? 1 : 0);
      return priority == 0 ? order[a]!.compareTo(order[b]!) : priority;
    });
  }
  // The portion continuing across a joint belongs at that end of the table.
  if (_pairedEvent(p) && pending.length > 1 && !pending.any(prefer)) {
    final far = number(table['w']) >= number(table['h']) ? 'right' : 'bottom';
    final near = far == 'right' ? 'left' : 'top';
    final contacts = <String, String>{};
    for (final other in geo.items) {
      if (other['kind'] != 'table' || other == table) continue;
      final edge = joinedEdges(p, table, other)?.$1;
      if (edge == near || edge == far) {
        contacts[other['id']] = edge!;
      }
    }
    final start =
        contacts.entries.any((e) => e.value == near && occupancy(p, e.key) > 0)
        ? near
        : far;
    int side(Json person) {
      for (final a in person['group']['alloc']) {
        final edge = contacts[a['table']];
        if (edge != null) return edge == start ? -1 : 1;
      }
      return 0;
    }

    pending.sort((a, b) {
      final cmp = side(a).compareTo(side(b));
      return cmp != 0 ? cmp : order[a]!.compareTo(order[b]!);
    });
  }
  // Place the companion immediately after the person they accompany.
  if (pending.any((v) => (v['seat']['companion'] ?? '') != '')) {
    int priority(Json v) => prefer(v)
        ? 0
        : (v['seat']['companion'] ?? '') != ''
        ? 1
        : 2;
    final previous = {for (var i = 0; i < pending.length; i++) pending[i]: i};
    pending.sort((a, b) {
      final cmp = priority(a).compareTo(priority(b));
      return cmp == 0 ? previous[a]!.compareTo(previous[b]!) : cmp;
    });
  }
  late final orderOfSeats = _seatOrder(
    p,
    table,
    geo,
    capacity,
    (i) => result[i] != null,
  );
  for (final person in pending) {
    var slot = -1;
    if (prefer(person)) {
      final candidates = spaces.toList();
      if (eventComfort(p)['preferMainAisles'] == 'Oui') {
        final guides = mainAisleGuides(p);
        candidates.sort(
          (a, b) => pmrPlaceDistance(
            p,
            table,
            a['slot'],
            guides,
            geo,
          ).compareTo(pmrPlaceDistance(p, table, b['slot'], guides, geo)),
        );
      }
      for (final place in candidates) {
        final n = place['slot'] as int;
        if (n >= 0 &&
            n < capacity &&
            !blockedSlots.contains(n) &&
            result[n] == null) {
          slot = n;
          break;
        }
      }
    }
    if (slot < 0 &&
        prefer(person) &&
        eventComfort(p)['preferMainAisles'] == 'Oui') {
      final guides = mainAisleGuides(p);
      final freeSlots = List.generate(
        capacity,
        (i) => i,
      ).where((i) => !blockedSlots.contains(i) && result[i] == null).toList();
      freeSlots.sort(
        (a, b) => pmrPlaceDistance(
          p,
          table,
          a,
          guides,
          geo,
        ).compareTo(pmrPlaceDistance(p, table, b, guides, geo)),
      );
      if (freeSlots.isNotEmpty) slot = freeSlots.first;
    }
    final linked = int.tryParse("${person['seat']['companion'] ?? ''}");
    if (slot < 0 && linked != null && !prefer(person)) {
      final ref = result.indexWhere(
        (v) =>
            v != null &&
            v['group'] == person['group'] &&
            v['index'] == linked - 1,
      );
      if (ref >= 0) {
        final points = placeLabelPositions(
          geo.view(table),
          capacity,
          geo.blocked[table['id']] ?? {},
        );
        final free = orderOfSeats
            .where(
              (i) =>
                  i < points.length &&
                  result[i] == null &&
                  !blockedSlots.contains(i),
            )
            .toList();
        if (ref < points.length && free.isNotEmpty) {
          slot = free.reduce(
            (a, b) =>
                points[a].distanceTo(points[ref]) <=
                    points[b].distanceTo(points[ref])
                ? a
                : b,
          );
        }
      }
    }
    slot = slot < 0
        ? orderOfSeats
                  .where((i) => !blockedSlots.contains(i) && result[i] == null)
                  .firstOrNull ??
              -1
        : slot;
    if (slot >= 0) result[slot] = person;
  }
  return result;
}

List<Json> assignedPeople(Json p, Json group) {
  final result = List<Json>.generate(
    group['count'],
    (_) => {'table': null, 'slot': null},
  );
  for (final table in tables(p)) {
    final people = tablePeople(p, table);
    for (var slot = 0; slot < people.length; slot++) {
      final person = people[slot];
      if (person != null && person['group']['id'] == group['id']) {
        result[person['index']] = {'table': table, 'slot': slot};
      }
    }
  }
  return result;
}

// RFC-style quoted cells, commas/semicolons, embedded newlines and UTF-8 BOM.
List<List<String>> parseCsv(String input) {
  input = input.replaceFirst('\uFEFF', '');
  final first = input.split('\n').first;
  final delimiter = ';'.allMatches(first).length >= ','.allMatches(first).length
      ? ';'
      : ',';
  final result = <List<String>>[], row = <String>[];
  var cell = '', quoted = false;
  for (var i = 0; i < input.length; i++) {
    final c = input[i];
    if (c == '"') {
      if (quoted && i + 1 < input.length && input[i + 1] == '"') {
        cell += '"';
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == delimiter && !quoted) {
      row.add(cell.trim());
      cell = '';
    } else if (c == '\n' && !quoted) {
      row.add(cell.trim());
      if (row.any((s) => s.isNotEmpty)) result.add(List.of(row));
      row.clear();
      cell = '';
    } else if (c != '\r' || quoted) {
      cell += c;
    }
  }
  if (quoted) throw const FormatException('Guillemet non fermé dans le CSV');
  row.add(cell.trim());
  if (row.any((s) => s.isNotEmpty)) result.add(List.of(row));
  return result;
}

void validateProject(Json p) {
  final ignoredChecks = p['ignoredPreparationChecks'];
  if (ignoredChecks != null &&
      (ignoredChecks is! List ||
          ignoredChecks.length > 1000 ||
          ignoredChecks.any((key) => key is! String || key.length > 4096))) {
    throw const FormatException('Contrôles ignorés invalides.');
  }
  validateLayoutConfiguration(p);
  final layers = p['planLayerOrder'];
  if (layers != null &&
      (layers is! List ||
          layers.any((id) => id is! String) ||
          layers.toSet().length != layers.length)) {
    throw const FormatException('Ordre d’affichage invalide.');
  }

  if (p['icon'] != null && !eventIconNames.contains(p['icon'])) {
    throw const FormatException('Icône d’événement inconnue.');
  }
  validateMixedFurniture(p);
  if (p['comfort'] != null) {
    if (p['comfort'] is! Map) {
      throw const FormatException('Préférences de confort invalides');
    }
    final c = eventComfort(p);
    for (final key in comfortFieldLabels.keys) {
      final value = number(c[key], -1);
      if (!value.isFinite ||
          value <
              (['sharedGap', 'sharedPmrGap'].contains(key)
                  ? .1
                  : ['chairGap', 'sceneGap', 'fanSideGap'].contains(key)
                  ? 0
                  : key == 'exhibitorGap'
                  ? .6
                  : .3) ||
          value >
              ([
                    'tableGap',
                    'wallGap',
                    'exhibitorGap',
                    'parcoursWallGap',
                  ].contains(key)
                  ? 10
                  : 3)) {
        throw FormatException('Valeur de confort invalide : $key');
      }
    }
    if (c['compactChairWall'] != null && c['compactChairWall'] is! bool) {
      throw const FormatException('Réglage de circulation côté mur invalide.');
    }
    if (c['sharedClearance'] is! bool ||
        number(c['sharedPmrGap']) < number(c['sharedGap'])) {
      throw const FormatException(
        'Le dégagement avec fauteuil doit être au moins égal à celui entre deux chaises.',
      );
    }
    if (!['Oui', 'Non'].contains(c['preferMainAisles']) ||
        number(c['pmrSeatWidth']) < number(c['seatWidth']) ||
        number(c['pmrAisleWidth']) < number(c['aisleWidth'])) {
      throw const FormatException('Préférences PMR incohérentes');
    }
  }

  for (final owner in [p, ...rows(p, 'types'), ...rows(p, 'items')]) {
    if (owner['joinGap'] != null &&
            (owner['joinGap'] is! num ||
                !number(owner['joinGap']).isFinite ||
                number(owner['joinGap']) < 0 ||
                number(owner['joinGap']) > 2) ||
        owner['joinGapSides'] != null &&
            !joinGapSideNames.contains(owner['joinGapSides'])) {
      throw const FormatException(
        'Espacement de jonction invalide (0 à 200 cm).',
      );
    }
  }
  if (p['arrangementMode'] != null &&
      ![
        'Standard',
        'Parcours',
        'Scène',
        'Oblique',
      ].contains(p['arrangementMode'])) {
    throw const FormatException('Mode de disposition invalide');
  }
  if (p['obliqueSettings'] != null) {
    if (p['obliqueSettings'] is! Map) {
      throw const FormatException('Réglages obliques invalides.');
    }
    validateObliqueSettings(p, Map<String, dynamic>.from(p['obliqueSettings']));
  }
  if (p['parcoursSettings'] != null) {
    final settings = p['parcoursSettings'];
    if (settings is Map &&
        settings['circulation'] != null &&
        !parcoursCirculations.contains(settings['circulation'])) {
      throw const FormatException('Type de parcours invalide');
    }
    if (settings is Map &&
        settings['wallLayout'] != null &&
        !parcoursWallLayouts.contains(settings['wallLayout'])) {
      throw const FormatException('Appui des rangées invalide');
    }
    if (settings is! Map ||
        !parcoursClosures.contains(settings['closure']) ||
        !parcoursOrientations.contains(settings['orientation']) ||
        !number(settings['exhibitorGap'], -1).isFinite ||
        number(settings['exhibitorGap']) < .6 ||
        number(settings['exhibitorGap']) > 10) {
      throw const FormatException('Réglages du parcours invalides');
    }
  }
  // Generated route guides are advisory: never trust stale imported geometry.
  if (p['parcoursPlan'] != null && !validParcoursPlan(p['parcoursPlan'])) {
    throw const FormatException('Parcours invalide');
  }
  if (p['arrangementCorner'] != null &&
      !arrangementCorners.contains(p['arrangementCorner'])) {
    throw const FormatException('Coin de disposition invalide');
  }
  if (p['tableCards'] != null) {
    final style = p['tableCards'];
    if (style is! Map ||
        (style['message'] != null &&
            (style['message'] is! String || style['message'].length > 400))) {
      throw const FormatException('Personnalisation des fiches invalide');
    }
    if (style['logo'] != null) {
      if (style['logo'] is! String) {
        throw const FormatException('Logo invalide');
      }
      final bytes = base64Decode(style['logo']);
      if (bytes.length < 8 ||
          bytes.length > 5 * 1024 * 1024 ||
          !((bytes[0] == 137 &&
                  bytes[1] == 80 &&
                  bytes[2] == 78 &&
                  bytes[3] == 71) ||
              (bytes[0] == 255 && bytes[1] == 216))) {
        throw const FormatException('Logo PNG ou JPEG attendu');
      }
    }
  }
  if (p['activities'] != null &&
      (p['activities'] is! List ||
          (p['activities'] as List).length > eventActivityChoices.length ||
          (p['activities'] as List).any(
            (a) => !eventActivityChoices.contains(a),
          ))) {
    throw const FormatException('Activités de l’événement invalides');
  }
  if (p['planningNeeds'] != null &&
      (p['planningNeeds'] is! List ||
          (p['planningNeeds'] as List).length > 3 ||
          (p['planningNeeds'] as List).any(
            (n) => !['tables', 'audience', 'stands'].contains(n),
          ))) {
    throw const FormatException('Besoins de préparation invalides');
  }
  if (p['preparationGoal'] != null) {
    final goal = p['preparationGoal'];
    if (goal is! Map ||
        goal.keys.any(
          (k) => !['people', 'audience', 'stands', 'metres'].contains(k),
        ) ||
        goal.entries.any(
          (e) =>
              e.value is! num ||
              !(e.value as num).isFinite ||
              e.value < 0 ||
              e.value > 10000 ||
              e.key != 'metres' && e.value != (e.value as num).roundToDouble(),
        )) {
      throw const FormatException('Objectif de préparation invalide');
    }
  }
  if (p['attendanceTarget'] != null &&
      (p['attendanceTarget'] is! int || p['attendanceTarget'] < 0)) {
    throw const FormatException('Objectif de personnes invalide');
  }
  if (p['joining'] != null && !joiningModes.contains(p['joining'])) {
    throw const FormatException('Mode d’accolement invalide');
  }
  if (p['version'] != 1 ||
      p['id'] is! String ||
      p['name'] is! String ||
      p['room'] is! Map) {
    throw const FormatException('Projet Sallunio/Tableo version 1 attendu');
  }
  if (number(p['room']['width']) <= 0 ||
      number(p['room']['height']) <= 0 ||
      number(p['room']['width']) > 200 ||
      number(p['room']['height']) > 200) {
    throw const FormatException('Dimensions de salle invalides');
  }
  roomPolygon(p['room']);
  if (p['room']['name'] is! String ||
      !number(p['aisle'], -1).isFinite ||
      number(p['aisle'], -1) < .5 ||
      eventTableGap(p) > 3) {
    throw const FormatException('Salle ou passage invalide');
  }
  for (final k in ['items', 'types', 'groups', 'rooms', 'history', 'meals']) {
    if (p[k] is! List) throw FormatException('Champ $k invalide');
  }
  if ((p['meals'] as List).isEmpty ||
      (p['meals'] as List).any((m) => m is! String || m.isEmpty)) {
    throw const FormatException('Liste de repas invalide');
  }
  migrateLegacyProximity(p);
  final typeIds = <String>{};
  for (final t in rows(p, 'types')) {
    if (t['id'] is! String ||
        !typeIds.add(t['id']) ||
        t['name'] is! String ||
        t['source'] is! String ||
        t['enabled'] is! bool ||
        ![
          'rectangle',
          'carré',
          'cercle',
          'banc',
          'chaise',
          'chaise enfant',
          'emplacement PMR',
          'autre',
        ].contains(t['shape']) ||
        !number(t['w']).isFinite ||
        !number(t['h']).isFinite ||
        number(t['w']) <= 0 ||
        number(t['w']) > 200 ||
        number(t['h']) <= 0 ||
        number(t['h']) > 200 ||
        t['capacity'] is! int ||
        t['capacity'] < 0 ||
        t['capacity'] > 100 ||
        t['quantity'] is! int ||
        t['quantity'] < 1 ||
        t['limit'] is! int ||
        t['limit'] < 1 ||
        t['limit'] > t['quantity']) {
      throw const FormatException('Type de mobilier invalide');
    }
  }
  for (final r in rows(p, 'rooms')) {
    if (r['name'] is! String ||
        !number(r['width']).isFinite ||
        !number(r['height']).isFinite ||
        number(r['width']) <= 0 ||
        number(r['height']) <= 0 ||
        number(r['width']) > 200 ||
        number(r['height']) > 200) {
      throw const FormatException('Salle mémorisée invalide');
    }
    roomPolygon(r);
  }
  for (final h in rows(p, 'history')) {
    if (h['date'] is! String ||
        h['room'] is! Map ||
        h['items'] is! List ||
        h['types'] is! List) {
      throw const FormatException('Historique invalide');
    }
  }
  final ids = <String>{};
  for (final t in rows(p, 'items')) {
    if (t['parcoursAccess'] != null &&
            !parcoursZoneAccess.contains(t['parcoursAccess']) ||
        t['parcoursPassage'] != null &&
            !['Non', 'Oui'].contains(t['parcoursPassage'])) {
      throw const FormatException('Rôle de zone dans le parcours invalide');
    }
    if (t['adaptedPlaces'] != null) {
      if (t['adaptedPlaces'] is! List || t['adaptedPlaces'].length > 100) {
        throw const FormatException('Emplacements adaptés invalides');
      }
      final slots = <int>{};
      for (final place in t['adaptedPlaces']) {
        if (place is! Map ||
            place['slot'] is! int ||
            place['slot'] < 0 ||
            place['slot'] >= 100 ||
            !slots.add(place['slot']) ||
            !number(place['width']).isFinite ||
            number(place['width']) < .6 ||
            number(place['width']) > 3 ||
            !number(place['depth']).isFinite ||
            number(place['depth']) < .55 ||
            number(place['depth']) > 3) {
          throw const FormatException('Emplacement adapté invalide');
        }
      }
    }
    if (t['kind'] == 'image') {
      validatePlanImage(t['imageData']);
    }
    if (isPlanAnnotation(t)) {
      if (t['annotationFill'] != null &&
          !['Plein', 'Contour'].contains(t['annotationFill'])) {
        throw const FormatException('Style de forme invalide.');
      }
      if (t['label'] is! String ||
          t['label'].length > 1000 ||
          !number(t['fontSize'], 16).isFinite ||
          number(t['fontSize'], 16) < 6 ||
          number(t['fontSize'], 16) > 120 ||
          !number(t['opacity'], .25).isFinite ||
          number(t['opacity'], .25) < 0 ||
          number(t['opacity'], .25) > 1 ||
          ['labelDx', 'labelDy', 'angle'].any((k) => !number(t[k]).isFinite) ||
          [
            'bold',
            'italic',
            'underline',
          ].any((k) => t[k] != null && t[k] is! bool)) {
        throw const FormatException('Espace informatif ou texte invalide.');
      }
    }
    if (t['note'] != null &&
        (t['note'] is! String || t['note'].length > 1000)) {
      throw const FormatException('Note d’organisation invalide');
    }
    if (t['id'] is! String ||
        !ids.add(t['id']) ||
        t['label'] is! String ||
        t['fixed'] is! bool ||
        ![
          'rectangle',
          'carré',
          'cercle',
          'triangle',
          if (t['kind'] == 'info') 'ovale',
          'banc',
          'chaise',
          'chaise enfant',
          'emplacement PMR',
          'autre',
        ].contains(t['shape']) ||
        (number(t['x'], -1) < 0 &&
            !(obliqueAngle(t) && obliqueInsideRoom(p, t))) ||
        (number(t['y'], -1) < 0 &&
            !(obliqueAngle(t) && obliqueInsideRoom(p, t))) ||
        !number(t['x']).isFinite ||
        !number(t['y']).isFinite ||
        !number(t['w']).isFinite ||
        !number(t['h']).isFinite ||
        number(t['w']) <= 0 ||
        number(t['h']) <= 0 ||
        ![
          ...furnitureKinds,
          'obstacle',
          'zone',
          'info',
          'text',
          'image',
          'arrow',
          'entry',
          'exit',
          'door',
        ].contains(t['kind'])) {
      throw const FormatException('Objet du plan invalide');
    }
    if (t['layoutSettings'] != null &&
        (t['kind'] != 'zone' ||
            t['layoutSettings'] is! Map ||
            ![
              'Standard',
              'Scène',
              'Parcours',
              'Oblique',
            ].contains(t['layoutSettings']['mode']) ||
            t['layoutSettings']['models'] is! List ||
            (t['layoutSettings']['models'] as List).any((v) => v is! String) ||
            (t['layoutSettings']['warnings'] != null &&
                (t['layoutSettings']['warnings'] is! List ||
                    (t['layoutSettings']['warnings'] as List).any(
                      (w) => w is! String,
                    ))))) {
      throw const FormatException('Réglages de zone invalides.');
    }
    final zoneAudience = t['layoutSettings']?['audienceSettings'];
    if (zoneAudience != null &&
        (zoneAudience is! Map ||
            !validAudienceAisleCount(zoneAudience['aisles']))) {
      throw const FormatException(
        'Nombre d’allées invalide dans la zone : choisir de 0 à 10.',
      );
    }
    if (t['zoneExclusion'] != null &&
        (t['kind'] != 'zone' || !['Oui', 'Non'].contains(t['zoneExclusion']))) {
      throw const FormatException('Rôle de zone invalide.');
    }
    if (t['kind'] == 'other' &&
        (t['capacity'] != 0 || furnitureUse(t) != 'Service')) {
      throw const FormatException(
        'Autre mobilier ne possède pas de places ni de stand.',
      );
    }
    final obstacleHeight = t['obstacleHeight'];
    if (obstacleHeight != null &&
        (t['kind'] != 'obstacle' ||
            obstacleHeight is! num ||
            !obstacleHeight.isFinite ||
            obstacleHeight <= 0 ||
            obstacleHeight > 200)) {
      throw const FormatException('Hauteur d’obstacle invalide.');
    }
    final stageGap = t['stageGap'];
    if (stageGap != null &&
        (t['kind'] != 'zone' ||
            stageGap is! num ||
            !stageGap.isFinite ||
            stageGap < 0 ||
            stageGap > 200)) {
      throw const FormatException('Passage devant la scène invalide.');
    }
    final baseZ = t['baseZ'];
    if (baseZ != null &&
        (!hasPlanStyle(t) ||
            baseZ is! num ||
            !baseZ.isFinite ||
            baseZ < 0 ||
            baseZ > 200)) {
      throw const FormatException('Hauteur de départ 3D invalide.');
    }
    final zoneHeight = t['zoneHeight'];
    if (zoneHeight != null &&
        (t['kind'] != 'zone' ||
            zoneHeight is! num ||
            !zoneHeight.isFinite ||
            zoneHeight < 0 ||
            zoneHeight > 200)) {
      throw const FormatException('Hauteur 3D de zone invalide.');
    }
    if (t['stage'] != null &&
        (t['kind'] != 'zone' || !['Oui', 'Non'].contains(t['stage']))) {
      throw const FormatException('Désignation de scène invalide.');
    }
    if (t['mainAisle'] != null &&
        (t['kind'] != 'zone' || !['Oui', 'Non'].contains(t['mainAisle']))) {
      throw const FormatException('Allée principale invalide');
    }
    if (t['doorSign'] != null &&
        (t['kind'] != 'door' ||
            t['doorSign'] is! String ||
            !RegExp(r'^[a-z_]{1,48}$').hasMatch(t['doorSign']))) {
      throw const FormatException('Écriteau de porte invalide.');
    }
    if (t['doorPmr'] != null &&
        (t['kind'] != 'door' || !['Oui', 'Non'].contains(t['doorPmr']))) {
      throw const FormatException('Accès PMR de porte invalide.');
    }
    if (t['accessAudience'] != null &&
        (!isPlanAccess(t) || !accessAudiences.contains(t['accessAudience']))) {
      throw const FormatException('Public autorisé de l’accès invalide');
    }
    if (t['proximityEnabled'] != null &&
        (!canIncludeInProximity(t) ||
            !['Oui', 'Non'].contains(t['proximityEnabled']))) {
      throw const FormatException('Inclusion dans la proximité invalide');
    }
    if (t['kind'] == 'table' &&
        (t['capacity'] is! int || t['capacity'] < 0 || t['capacity'] > 100)) {
      throw const FormatException('Capacité invalide');
    }
  }
  final groupIds = <String>{};
  final tableIds = tables(p).map((t) => t['id']).toSet();
  for (final g in rows(p, 'groups')) {
    if (g['note'] != null &&
        (g['note'] is! String || g['note'].length > 1000)) {
      throw const FormatException('Note d’organisation invalide');
    }
    if (g['childChairs'] != null &&
        (g['childChairs'] is! int ||
            g['childChairs'] < 0 ||
            g['childChairs'] > number(g['count']))) {
      throw const FormatException('Nombre de chaises enfant invalide');
    }
    if (g['id'] is! String ||
        !groupIds.add(g['id']) ||
        !(p['meals'] as List).contains(g['meal']) ||
        g['allergy'] is! String ||
        g['needs'] is! String ||
        g['name'] is! String ||
        g['count'] is! int ||
        g['count'] < 1 ||
        g['count'] > 10000 ||
        g['alloc'] is! List) {
      throw const FormatException('Réservation invalide');
    }
    for (final a in g['alloc']) {
      if (!tableIds.contains(a['table']) ||
          a['count'] is! int ||
          a['count'] < 1) {
        throw const FormatException('Attribution invalide');
      }
    }
    if (g['seats'] != null) {
      if (g['seats'] is! List) {
        throw const FormatException('Places anonymes invalides');
      }
      for (final s in g['seats']) {
        if (s['name'] != null &&
                (s['name'] is! String || s['name'].length > 200) ||
            s['slot'] != null &&
                (s['slot'] is! int || s['slot'] < 0 || s['slot'] >= 100) ||
            s['table'] != null && s['table'] is! String) {
          throw const FormatException(
            'Identité ou emplacement individuel invalide',
          );
        }
        if (s['number'] is! int ||
            s['number'] < 1 ||
            !(p['meals'] as List).contains(s['meal']) ||
            s['need'] is! String ||
            s['allergy'] is! String ||
            s['companion'] is! String) {
          throw const FormatException('Place anonyme invalide');
        }
      }
    }
  }
  for (final g in rows(p, 'groups')) {
    if (g['placeProximity'] != null && g['placeProximity'] is! Map) {
      throw const FormatException('Préférences de lieux invalides');
    }
    for (final entry in (g['placeProximity'] as Map? ?? {}).entries) {
      if (!proximityTargets(p).any((item) => item['id'] == entry.key) ||
          !['near', 'far'].contains(entry.value)) {
        throw const FormatException('Préférence de lieu invalide');
      }
    }
    if (g['proximity'] != null && g['proximity'] is! Map) {
      throw const FormatException('Préférences invalides');
    }
    for (final entry in (g['proximity'] as Map? ?? {}).entries) {
      if (entry.key == g['id'] ||
          !groupIds.contains(entry.key) ||
          !['near', 'far'].contains(entry.value)) {
        throw const FormatException('Relation entre réservations invalide');
      }
    }
  }
}

/// Normalized outlines shared by screen and PDF decorative figures.
List<Point<double>> annotationVertices(Json item) => item['kind'] == 'arrow'
    ? const [
        Point(0, .3),
        Point(.65, .3),
        Point(.65, 0),
        Point(1, .5),
        Point(.65, 1),
        Point(.65, .7),
        Point(0, .7),
      ]
    : item['shape'] == 'triangle'
    ? const [Point(.5, 0), Point(1, 1), Point(0, 1)]
    : const [Point(0, 0), Point(1, 0), Point(1, 1), Point(0, 1)];
bool annotationEllipse(Json item) =>
    ['cercle', 'ovale'].contains(item['shape']);

const planLayerActions = <String, String>{
  'front': 'Mettre au premier plan',
  'forward': 'Avancer d’un niveau',
  'backward': 'Reculer d’un niveau',
  'back': 'Mettre à l’arrière-plan',
};
void changePlanLayer(Json p, Set<String> ids, String action) {
  if (!planLayerActions.containsKey(action)) {
    throw const FormatException('Ordre d’affichage inconnu.');
  }
  final order = planPaintOrder(p).map((i) => i['id'] as String).toList();
  final chosen = order.where(ids.contains).toList();
  if (chosen.isEmpty) return;
  if (action == 'front' || action == 'back') {
    order.removeWhere(ids.contains);
    if (action == 'front') {
      order.addAll(chosen);
    } else {
      order.insertAll(0, chosen);
    }
  } else if (action == 'forward') {
    for (var n = order.length - 2; n >= 0; n--) {
      if (ids.contains(order[n]) && !ids.contains(order[n + 1])) {
        final next = order[n + 1];
        order[n + 1] = order[n];
        order[n] = next;
      }
    }
  } else {
    for (var n = 1; n < order.length; n++) {
      if (ids.contains(order[n]) && !ids.contains(order[n - 1])) {
        final previous = order[n - 1];
        order[n - 1] = order[n];
        order[n] = previous;
      }
    }
  }
  p['planLayerOrder'] = order;
}

/// Absolute rotation from captured geometry; allocation and inventory remain intact.
bool rotatePlanFromOrigins(
  Json p,
  List<Json> origins,
  Point<double> pivot,
  double degrees,
) {
  if (p['planLocked'] == true ||
      p['eventLocked'] == true ||
      !degrees.isFinite ||
      !pivot.x.isFinite ||
      !pivot.y.isFinite) {
    return false;
  }
  final byId = {for (final item in rows(p, 'items')) item['id']: item};
  final proposals = <Json>[];
  final radians = degrees * pi / 180;
  for (final origin in origins) {
    final target = byId[origin['id']];
    if (target == null || target['fixed'] == true) return false;
    final x = number(origin['x']) + number(origin['w']) / 2 - pivot.x;
    final y = number(origin['y']) + number(origin['h']) / 2 - pivot.y;
    final nx =
        pivot.x + x * cos(radians) - y * sin(radians) - number(origin['w']) / 2;
    final ny =
        pivot.y + x * sin(radians) + y * cos(radians) - number(origin['h']) / 2;
    if (!nx.isFinite || !ny.isFinite || nx < -.000001 || ny < -.000001) {
      return false;
    }
    proposals.add({
      'id': origin['id'],
      'x': max(0.0, nx),
      'y': max(0.0, ny),
      'angle': (number(origin['angle']) + degrees) % 360,
    });
  }
  for (final proposal in proposals) {
    byId[proposal['id']]!.addAll(proposal);
  }
  return true;
}

/// Resize in the object's own axes, keeping the opposite world-space corner fixed.
bool resizeRotatedBox(
  Json item,
  Json origin,
  double dx,
  double dy,
  bool right,
  bool bottom, {
  bool preserveAspect = false,
}) {
  final a = number(origin['angle']) * pi / 180;
  final lx = dx * cos(a) + dy * sin(a), ly = -dx * sin(a) + dy * cos(a);
  var w = max(.2, number(origin['w']) + (right ? lx : -lx));
  var h = max(.2, number(origin['h']) + (bottom ? ly : -ly));
  if (['cercle', 'carré'].contains(origin['shape'])) {
    final delta = lx.abs() > ly.abs()
        ? (right ? lx : -lx)
        : (bottom ? ly : -ly);
    w = h = max(.2, number(origin['w']) + delta);
  } else if (preserveAspect) {
    final ow = number(origin['w']), oh = number(origin['h']);
    final fx = (right ? lx : -lx) / ow, fy = (bottom ? ly : -ly) / oh;
    final factor = max(
      max(.2 / ow, .2 / oh),
      1 + (fx.abs() > fy.abs() ? fx : fy),
    );
    w = ow * factor;
    h = oh * factor;
  }
  final oldAnchor = rotatedLocalPoint(
    origin,
    Point(
      right ? 0.0 : number(origin['w']),
      bottom ? 0.0 : number(origin['h']),
    ),
  );
  final updated = {...origin, 'w': w, 'h': h};
  final newAnchor = rotatedLocalPoint(
    updated,
    Point(right ? 0.0 : w, bottom ? 0.0 : h),
  );
  final x = number(origin['x']) + oldAnchor.x - newAnchor.x,
      y = number(origin['y']) + oldAnchor.y - newAnchor.y;
  if (x < -.000001 || y < -.000001 || ![x, y, w, h].every((v) => v.isFinite)) {
    return false;
  }
  item.addAll({'x': max(0.0, x), 'y': max(0.0, y), 'w': w, 'h': h});
  return true;
}
