import 'package:flutter/material.dart';

import 'domain.dart';

const comfortProfileNames = ['Compact', 'Standard', 'Spacieux'];

Json comfortPreset(Json event, String name) {
  final base = comfortableDefaults(event);
  return switch (name) {
    'Compact' => {
      ...base,
      'sharedClearance': true,
      'chairGap': .05,
      'rowGap': .75,
      'exhibitorGap': 1.2,
    },
    'Spacieux' => {
      ...base,
      'chairGap': .2,
      'rowGap': 1.1,
      'aisleWidth': 1.5,
      'pmrAisleWidth': 1.8,
      'wallGap': number(base['seatDepth']) + 1.5,
      'tableGap': number(base['seatDepth']) * 2 + 1.5,
      'exhibitorGap': 1.8,
      'parcoursWallGap': 1.0,
    },
    _ => base,
  };
}

/// Top view of two occupied table edges and the free strip between them.
class ComfortSketch extends StatelessWidget {
  const ComfortSketch({
    super.key,
    required this.seat,
    required this.gap,
    required this.shared,
  });
  final double seat, gap;
  final bool shared;
  @override
  Widget build(BuildContext context) {
    if (!seat.isFinite ||
        !gap.isFinite ||
        seat <= 0 ||
        gap < 0 ||
        seat > 3 ||
        gap > 10) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final seatFlex = (seat * 100).round().clamp(1, 300);
    final gapFlex = (gap * 100).round().clamp(1, 1000);
    Widget chair(int turns) => Expanded(
      flex: seatFlex,
      child: RotatedBox(
        quarterTurns: turns,
        child: Icon(
          Icons.chair_alt_outlined,
          color: scheme.onSurfaceVariant,
          size: 22,
        ),
      ),
    );
    Widget table() => Container(
      width: 34,
      height: 38,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
    );
    String distance(double value) =>
        value.toStringAsFixed(2).replaceAll('.', ',');
    return Column(
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 42,
            width: 320,
            child: Row(
              children: [
                table(),
                chair(3),
                Expanded(
                  flex: gapFlex,
                  child: Container(
                    height: 38,
                    color: scheme.secondaryContainer.withValues(alpha: .5),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Icon(Icons.swap_horiz),
                    ),
                  ),
                ),
                chair(1),
                table(),
              ],
            ),
          ),
        ),
        Text(
          'Deux assises de ${distance(seat)} m + ${shared ? "dégagement" : "allée"} de ${distance(gap)} m',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
