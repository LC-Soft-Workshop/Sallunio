part of 'main.dart';

class _PlanChoices extends StatelessWidget {
  const _PlanChoices(
    this.options,
    this.value,
    this.choose, {
    this.zone = false,
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> choose;
  final bool zone;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final width =
            box.maxWidth < 350 ||
                MediaQuery.textScalerOf(context).scale(14) > 19
            ? box.maxWidth
            : (box.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in options.entries)
              SizedBox(
                width: width,
                child: Semantics(
                  selected: entry.key == value,
                  button: true,
                  child: Material(
                    color: entry.key == value
                        ? colors.secondaryContainer
                        : colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: entry.key == value
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      key: ValueKey('choice-${entry.key}'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => choose(entry.key),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            if (zone)
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: Color(
                                    zoneColors[_zoneTemplates[entry.key]!.$1]!,
                                  ),
                                ),
                                child: Icon(
                                  _zoneTemplates[entry.key]!.$2,
                                  size: 21,
                                  color: Colors.black87,
                                ),
                              )
                            else
                              _PlanGlyph(entry.key),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.value,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge,
                                  ),
                                  if (zone)
                                    Text(
                                      _zoneTemplates[entry.key]!.$3,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            if (entry.key == value)
                              Icon(
                                Icons.check_circle,
                                size: 16,
                                color: colors.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

const _zoneTemplates = {
  'Zone réservée': ('Bleu', Icons.block, 'Bar, cuisine, vestiaire'),
  'Zone aménageable': ('Vert', Icons.table_restaurant, 'Repas, stands, sièges'),
  'Allée': ('Jaune', Icons.swap_horiz, 'Passage sans mobilier'),
  'Scène': ('Violet', Icons.theater_comedy_outlined, 'Orienter le public'),
};

extension _ConflictHelp on _HomeState {
  Widget conflictHelp(Json item, List<PreparationFinding> findings) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('conflict-help-${item['id']}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: colors.errorContainer.withValues(alpha: .42),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item['label']} · À vérifier',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colors.error,
              ),
            ),
            TextButton(
              onPressed: () => refreshMixed(
                () => hiddenConflictId = hiddenConflictId == item['id']
                    ? null
                    : item['id'],
              ),
              child: Text(
                hiddenConflictId == item['id']
                    ? 'Visualiser le dégagement'
                    : 'Masquer le surlignage',
              ),
            ),
            if (findings.isEmpty)
              const Text(
                'Vérifiez les limites de la salle et les dégagements du mobilier.',
              ),
            for (final f in findings) ...[
              const Divider(),
              Text(f.title),
              if (passageDetail(f) case final detail?)
                Text(
                  detail,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              if (!planReadOnly &&
                  f.repair == 'move' &&
                  tables(p!).any(
                    (t) =>
                        f.itemIds.contains(t['id']) && movableForRepair(p!, t),
                  ))
                TextButton(
                  onPressed: () => offerRepair(f),
                  child: const Text('Proposer une correction'),
                ),
            ],
            TextButton(
              onPressed: () => refreshMixed(() => page = 3),
              child: const Text('Voir les contrôles'),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _conflictMark(Json region, double scale) => Positioned(
  left: number(region['x']) * scale,
  top: number(region['y']) * scale,
  width: number(region['w']) * scale,
  height: number(region['h']) * scale,
  child: IgnorePointer(
    child: Transform.rotate(
      angle: number(region['angle']) * pi / 180,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x24ee6655),
          border: Border.all(color: const Color(0xffc4483b), width: 2),
          shape: region['shape'] == 'cercle'
              ? BoxShape.circle
              : BoxShape.rectangle,
        ),
      ),
    ),
  ),
);

bool _hasSeatSpace(Json i) =>
    i['kind'] == 'table' &&
    furnitureUse(i) == furnitureUses.first &&
    number(i['capacity']) > 0;

Widget _seatSpace(
  Json table,
  PlanGeometry geometry,
  double scale,
  Color color,
) {
  final view = geometry.view(table);
  final points = placeLabelPositions(
    view,
    geometry.capacity(table),
    geometry.blocked[table['id']] ?? {},
  );
  final adapted = {for (final p in adaptedPlaces(view)) p['slot']: p};
  final width = number(view['w']), height = number(view['h']);
  final round = view['shape'] == 'cercle' && view['sides'] != 'Un côté';
  final seats = <(Rect, double, bool)>[];
  var margin = 0.0;
  for (final (index, point) in points.indexed) {
    final pmr = adapted[index];
    final span = pmr == null
        ? number(view['_seatWidth'], .6)
        : number(pmr['width'], .9);
    final depth = pmr == null
        ? number(view['_seatDepth'], view['seating'] == 'Bancs' ? .4 : .55)
        : number(pmr['depth'], 1.2);
    margin = max(margin, (span + depth) * scale);
    final double angle;
    final Offset center;
    if (round) {
      final a = atan2(point.y - height / 2, point.x - width / 2);
      angle = a + pi / 2;
      center =
          Offset(width / 2, height / 2) +
          Offset.fromDirection(a, (width + depth) / 2);
    } else if (point.x < 0 || point.x > width) {
      angle = pi / 2;
      center = Offset(point.x < 0 ? -depth / 2 : width + depth / 2, point.y);
    } else {
      angle = 0;
      center = Offset(point.x, point.y < 0 ? -depth / 2 : height + depth / 2);
    }
    seats.add((
      Rect.fromCenter(
        center: center * scale,
        width: span * scale,
        height: depth * scale,
      ),
      angle,
      pmr != null,
    ));
  }
  return Positioned.fill(
    left: -margin,
    top: -margin,
    right: -margin,
    bottom: -margin,
    child: IgnorePointer(
      child: CustomPaint(
        key: ValueKey('seat-space-${table['id']}'),
        painter: _SeatSpacePainter(seats, margin, color),
      ),
    ),
  );
}

class _SeatSpacePainter extends CustomPainter {
  const _SeatSpacePainter(this.seats, this.margin, this.color);
  final List<(Rect, double, bool)> seats;
  final double margin;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(margin, margin);
    final fill = Paint();
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    for (final (rect, angle, pmr) in seats) {
      final tint = pmr ? const Color(0xff9865cc) : color;
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.rotate(angle);
      final shape = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: rect.width,
          height: rect.height,
        ),
        const Radius.circular(3),
      );
      canvas.drawRRect(shape, fill..color = tint.withValues(alpha: .13));
      canvas.drawRRect(shape, border..color = tint.withValues(alpha: .53));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SeatSpacePainter old) =>
      margin != old.margin ||
      color != old.color ||
      !listEquals(old.seats, seats);
}
