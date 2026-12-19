part of 'main.dart';

const _toolNames = {
  'select': 'Sélectionner',
  'pan': 'Déplacer la vue',
  'magnet': 'Magnétisme',
  'add': 'Ajouter',
  'settings': 'Salle et confort',
  'edit': 'Modifier',
  'rotate': 'Pivoter',
  'display': 'Affichage',
  'center': 'Recentrer',
};

class _StockPicture extends CustomPainter {
  final Json model;
  final Color color;
  _StockPicture(this.model, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final w = number(model['w']), h = number(model['h']);
    if (w <= 0 || h <= 0) return;
    final scale = min(size.width / (w + 1), size.height / (h + 1));
    final center = size.center(Offset.zero);
    final body = Rect.fromCenter(
      center: center,
      width: w * scale,
      height: h * scale,
    );
    final paint = Paint()..color = color.withValues(alpha: .21);
    final path = Path();
    if (model['shape'] == 'cercle') {
      path.addOval(body);
    } else {
      path.addRRect(RRect.fromRectAndRadius(body, const Radius.circular(3)));
    }
    canvas.drawPath(path, paint);
    paint
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    canvas.drawPath(path, paint);
    if (furnitureUse(model) != furnitureUses.first) return;
    final seats = placeLabelPositions(
      {...model, 'kind': 'table'},
      model['capacity'] as int,
      {},
    );
    paint.style = PaintingStyle.fill;
    for (final seat in seats) {
      canvas.drawCircle(
        body.topLeft + Offset(seat.x, seat.y) * scale,
        min(3, scale * .17),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_StockPicture old) => true;
}

extension _OrganizerCards on _HomeState {
  Widget stockCard(Json model, int placed) {
    final colors = Theme.of(context).colorScheme;
    final enabled = model['enabled'] == true;
    final allowed = min(model['quantity'] as int, model['limit'] as int);
    final remaining = enabled ? max(0, allowed - placed) : 0;
    final shape = model['shape'];
    final sides = model['sides'] ?? eventSeatingSides(p!);
    final seatingLabel = shape == 'cercle' && sides != 'Un côté'
        ? 'Tout autour'
        : sides;
    final icon = switch (shape) {
      'chaise' => Icons.chair_alt,
      'chaise enfant' => Icons.child_care,
      'emplacement PMR' => Icons.accessible,
      'banc' => Icons.weekend_outlined,
      'autre' => Icons.category_outlined,
      _ => null,
    };
    final description = switch (shape) {
      'autre' => 'Autre mobilier, sans place ni réservation',
      'banc' =>
        '${(max(number(model['w']), number(model['h'])) / number(eventComfort(p!)['benchSeatWidth'])).floor()} places selon Confort',
      'chaise' => '1 place indépendante',
      'chaise enfant' => 'Stock pour les familles',
      'emplacement PMR' => '1 emplacement pour fauteuil',
      _ when furnitureUse(model) == furnitureUses.first =>
        "${model['capacity']} places incluses · ${model['seating'] ?? 'Chaises'} · $seatingLabel",
      _ => furnitureUse(model),
    };
    return Card(
      key: ValueKey("stock-${model['id']}"),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Checkbox(
                  value: enabled,
                  semanticLabel: "Utiliser ${model['name']}",
                  onChanged: planReadOnly
                      ? null
                      : (v) => change(() => model['enabled'] = v),
                ),
                SizedBox(
                  width: 72,
                  height: 56,
                  child: icon == null
                      ? CustomPaint(
                          painter: _StockPicture({
                            ...model,
                            'sides': model['sides'] ?? eventSeatingSides(p!),
                          }, colors.primary),
                        )
                      : Icon(icon, color: colors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${model['name']} • $shape • ${model['w']} × ${model['h']} m",
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text("${model['source']} · $description"),
                      if (!enabled) const Text('Modèle désactivé'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final pair in [
                      ('Stock total', model['quantity']),
                      ('Autorisé', allowed),
                      ('Sur le plan', placed),
                      ('Restant', remaining),
                    ])
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: pair.$1 == 'Restant' && remaining > 0
                              ? colors.secondaryContainer
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Text(
                              pair.$1,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            Text(
                              '${pair.$2}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      onPressed: planReadOnly ? null : () => typeEdit(model),
                      child: const Text('Modifier'),
                    ),
                    FilledButton.tonal(
                      onPressed: planReadOnly || remaining == 0
                          ? null
                          : () => addTable(model),
                      child: const Text('Ajouter au plan'),
                    ),
                    TextButton(
                      onPressed: planReadOnly || remaining == 0
                          ? null
                          : () => addTables([model], all: true),
                      child: const Text('Ajouter tout'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget reservationBadges(Json group) {
    final assigned = reservationAssigned(group);
    final complete = assigned + .000001 >= reservationRequested(group);
    final pending = group['waiting'] == true;
    final free = !isStandBooking(group) && freeSeating(p!);
    final needs = reservationMobility(group);
    final colors = Theme.of(context).colorScheme;
    Widget badge(IconData icon, String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        if (pending)
          badge(Icons.schedule, 'En attente', colors.onSurfaceVariant)
        else if (free)
          badge(Icons.event_seat_outlined, 'Placement libre', colors.primary)
        else if (complete)
          badge(Icons.check_circle_outline, 'Attribution complète', Colors.teal)
        else if (assigned > 0)
          badge(
            Icons.pie_chart_outline,
            'Attribution partielle',
            Colors.orange.shade700,
          )
        else
          badge(
            Icons.radio_button_unchecked,
            'À placer',
            colors.onSurfaceVariant,
          ),
        if (needs.wheelchairs + needs.other > 0)
          badge(
            Icons.accessible,
            '${needs.wheelchairs + needs.other} PMR',
            colors.tertiary,
          ),
        if (needs.companions > 0)
          badge(
            Icons.people_outline,
            '${needs.companions} accompagnant(s)',
            colors.primary,
          ),
      ],
    );
  }
}
