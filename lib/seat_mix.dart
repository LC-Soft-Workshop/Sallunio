import 'dart:math';

class _Step {
  final int value, count, total;
  final _Step? prev;
  const _Step(this.value, this.count, this.total, this.prev);
}

/// Bounded knapsack. First minimise surplus, then number of pieces.
/// Grouping equal capacities keeps the search independent of model count.
Map<String, int> seatMix(
  int goal,
  Map<String, int> stock,
  Map<String, int> capacity, {
  bool preferMore = false,
}) {
  if (goal <= 0) return {};
  final bySize = <int, int>{};
  for (final e in stock.entries) {
    final size = capacity[e.key] ?? 0;
    if (size > 0 && e.value > 0) bySize[size] = (bySize[size] ?? 0) + e.value;
  }
  if (bySize.isEmpty) return {};
  // Express long linear requests in whole common units before searching.
  final divisor = bySize.keys.reduce((a, b) => a.gcd(b));
  if (divisor > 1) {
    return seatMix(
      (goal + divisor - 1) ~/ divisor,
      stock,
      capacity.map((k, v) => MapEntry(k, v ~/ divisor)),
      preferMore: preferMore,
    );
  }
  if (goal > 20000) {
    // For very large centimetre targets reserve a prefix, then optimise the remainder.
    final rest = {...stock}, prefix = <String, int>{};
    var left = goal;
    for (final size in bySize.keys.toList()..sort((a, b) => b.compareTo(a))) {
      for (final id in stock.keys.where((id) => capacity[id] == size)) {
        if (left <= 20000) break;
        final take = min(stock[id]!, (left - 20000 + size - 1) ~/ size);
        if (take == 0) continue;
        rest[id] = stock[id]! - take;
        prefix[id] = take;
        left -= take * size;
      }
    }
    if (left <= 20000) {
      for (final e in seatMix(
        left,
        rest,
        capacity,
        preferMore: preferMore,
      ).entries) {
        prefix[e.key] = (prefix[e.key] ?? 0) + e.value;
      }
    }
    return prefix;
  }
  final upper = goal + bySize.keys.reduce(max) - 1;
  final best = List<_Step?>.filled(upper + 1, null);
  best[0] = const _Step(0, 0, 0, null);
  for (final size in bySize.keys.toList()..sort((a, b) => b.compareTo(a))) {
    var left = min(bySize[size]!, upper ~/ size);
    for (var block = 1; left > 0; block *= 2) {
      final amount = min(block, left);
      left -= amount;
      final weight = size * amount;
      for (var i = upper; i >= weight; i--) {
        final prev = best[i - weight];
        if (prev != null &&
            (best[i] == null ||
                (preferMore
                    ? best[i]!.total < prev.total + amount
                    : best[i]!.total > prev.total + amount))) {
          best[i] = _Step(size, amount, prev.total + amount, prev);
        }
      }
    }
  }
  int at = min(goal, upper);
  while (at < upper && best[at] == null) {
    at++;
  }
  while (at > 0 && best[at] == null) {
    at--;
  }
  final required = <int, int>{};
  for (var step = best[at]; step != null && step.value > 0; step = step.prev) {
    required[step.value] = (required[step.value] ?? 0) + step.count;
  }
  final result = <String, int>{};
  for (final e in stock.entries) {
    final size = capacity[e.key] ?? 0;
    final count = min(e.value, required[size] ?? 0);
    if (count > 0) {
      result[e.key] = count;
      required[size] = required[size]! - count;
    }
  }
  return result;
}
