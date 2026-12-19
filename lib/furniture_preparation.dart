import 'dart:math';
import 'dart:isolate';

import 'domain.dart';
import 'seat_mix.dart';

class FurniturePreparation {
  FurniturePreparation(
    this.quantities,
    this.available,
    this.values,
    this.remaining, [
    this.alternative,
  ]);
  final Map<String, int> quantities, available;
  final Map<String, double> values;
  final Map<String, double> remaining;
  final Map<String, int>? alternative;
}

/// Theoretical needs only. Real fit is checked separately on a disposable draft.
FurniturePreparation proposeFurniture(Json project) {
  final goal = project['preparationGoal'] as Map? ?? {};
  final needs = (project['planningNeeds'] as List? ?? []).toSet();
  final split = needs.contains('audience') && needs.contains('tables');
  String seatUnit(String? kind) =>
      split && ['chair', 'bench', 'pmr'].contains(kind) ? 'audience' : 'people';
  final remaining = <String, double>{
    'people': max(
      0,
      split
          ? number(goal['people'])
          : number(project['attendanceTarget'], number(goal['people'])),
    ),
    if (split) 'audience': max(0, number(goal['audience'])),
    'stands': max(0, number(goal['stands'])),
    'metres': max(0, number(goal['metres'])),
  };
  final geometry = PlanGeometry(project, rows(project, 'items'));
  if (remaining['people']! > 0 && needs.contains('tables') && !split) {
    remaining['people'] = remaining['people']! + pendingTableAllowance(project);
  }
  for (final item in tables(
    project,
  ).where((i) => !tableOutsideRoom(project, i))) {
    if (furnitureUse(item) == furnitureUses.first) {
      final unit = seatUnit(item['kind']);
      remaining[unit] = max(0, remaining[unit]! - geometry.capacity(item));
    }
    if (furnitureUse(item) == furnitureUses[1]) {
      remaining['stands'] = max(0, remaining['stands']! - 1);
      remaining['metres'] = max(0, remaining['metres']! - standLength(item));
    }
  }
  final quantities = <String, int>{}, available = <String, int>{};
  final values = <String, double>{};
  final candidates = <Json>[];
  final audienceOnly = needs.contains('audience') && !needs.contains('tables');
  for (final type in rows(
    project,
    'types',
  ).where((t) => t['enabled'] == true)) {
    if (['autre', 'chaise enfant', 'emplacement PMR'].contains(type['shape'])) {
      continue;
    }
    final left = max(
      0,
      min(type['quantity'] as int, type['limit'] as int) -
          rows(project, 'items').where((i) => i['type'] == type['id']).length,
    );
    if (left == 0) continue;
    final probe = clone(project)..['items'] = <Json>[];
    probe['room'] = {'name': 'Essai fictif', 'width': 200.0, 'height': 200.0};
    if (addFurniture(probe, [type]).placed == 0) continue;
    final item = tables(probe).single;
    final stand = furnitureUse(item) == furnitureUses[1];
    if (!stand &&
        (audienceOnly && item['kind'] == 'table' ||
            !split &&
                !audienceOnly &&
                needs.contains('tables') &&
                item['kind'] != 'table')) {
      continue;
    }
    final unit = stand
        ? (remaining['metres']! > 0 ? 'metres' : 'stands')
        : seatUnit(item['kind']);
    final value = stand
        ? (unit == 'metres' ? standLength(item) : 1.0)
        : PlanGeometry(probe, rows(probe, 'items')).capacity(item).toDouble();
    if (value <= 0) continue;
    final id = type['id'] as String;
    available[id] = left;
    quantities[id] = 0;
    values[id] = value;
    candidates.add({
      'id': id,
      'unit': unit,
      'value': value,
      'name': type['name'],
    });
  }
  candidates.sort((a, b) {
    final order = number(b['value']).compareTo(number(a['value']));
    return order != 0 ? order : '${a['name']}'.compareTo('${b['name']}');
  });
  final alternate = <String, int>{};
  for (final unit in ['people', 'audience']) {
    final target = remaining[unit] ?? 0;
    if (target <= 0) continue;
    final stock = <String, int>{
      for (final c in candidates)
        if (c['unit'] == unit) c['id'] as String: available[c['id']]!,
    };
    final sizes = values.map((k, v) => MapEntry(k, v.round()));
    final mix = seatMix(target.ceil(), stock, sizes);
    int places(Map<String, int> counts) =>
        counts.entries.fold<int>(0, (n, e) => n + sizes[e.key]! * e.value);
    if (stock.length > 1 && places(mix) >= target) {
      final reversed = {
        for (final id in stock.keys.toList().reversed) id: stock[id]!,
      };
      var other = seatMix(target.ceil(), reversed, sizes, preferMore: true);
      if (stock.keys.every((k) => other[k] == mix[k])) {
        Map<String, int>? fallback;
        for (final e in mix.entries) {
          final trial = seatMix(target.ceil(), {
            ...stock,
            e.key: e.value - 1,
          }, sizes);
          if (places(trial) >= target &&
              (fallback == null || places(trial) < places(fallback))) {
            fallback = trial;
          }
        }
        if (fallback != null) other = fallback;
      }
      if (stock.keys.any((id) => mix[id] != other[id])) {
        for (final id in stock.keys) {
          alternate[id] = other[id] ?? 0;
        }
      }
    }
    quantities.addAll(mix);
    remaining[unit] = max(
      0,
      target -
          mix.entries.fold<double>(0, (n, e) => n + values[e.key]! * e.value),
    );
  }
  for (final candidate in candidates) {
    if (['people', 'audience'].contains(candidate['unit'])) continue;
    final id = candidate['id'] as String, unit = candidate['unit'] as String;
    final count = min(available[id]!, (remaining[unit]! / values[id]!).ceil());
    quantities[id] = count;
    remaining[unit] = max(0, remaining[unit]! - count * values[id]!);
  }
  return FurniturePreparation(
    quantities,
    available,
    values,
    remaining,
    alternate.isEmpty ? null : {...quantities, ...alternate},
  );
}

Json buildFurnitureDraft(Json original, Map<String, int> quantities) {
  final draft = clone(original);
  var failed = 0;
  final hasAreas = rows(draft, 'items').any(isLayoutArea);
  for (final type in rows(draft, 'types')) {
    final count = quantities[type['id']] ?? 0;
    if (count > 0) {
      failed += addFurniture(
        draft,
        [type],
        requestedCount: count,
        stageForArrangement: true,
        layoutDestination: hasAreas ? layoutOutside : null,
      ).remaining;
    }
  }
  final needs = (draft['planningNeeds'] as List? ?? []).toSet();
  draft['arrangementMode'] =
      needs.contains('audience') && !needs.contains('tables')
      ? 'Scène'
      : 'Standard';
  draft['layoutSelection'] = {
    'area': hasAreas ? layoutOutside : '',
    'models': tables(draft).map(layoutModelKey).toSet().toList(),
  };
  draft['preparationNotAdded'] = failed;
  draft['preparationSkipArrangement'] = !tables(draft).any(
    (t) =>
        t['fixed'] != true &&
        furnitureUse(t) != 'Service' &&
        layoutInScope(draft, hasAreas ? layoutOutside : '', t),
  );
  return draft;
}

Future<FurniturePreparation> proposeFurnitureInBackground(Json project) =>
    Isolate.run(() => proposeFurniture(project));
Future<Json> buildFurnitureDraftInBackground(
  Json project,
  Map<String, int> quantities,
) => Isolate.run(() => buildFurnitureDraft(project, quantities));
