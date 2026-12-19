import 'dart:math';

import 'package:flutter/material.dart';

import 'domain.dart';
import 'room_library.dart';

double roomFloorArea(Json room) {
  final outline = roomPolygon(room);
  if (outline.isEmpty) return number(room['width']) * number(room['height']);
  var twiceArea = 0.0;
  for (var i = 0; i < outline.length; i++) {
    final a = outline[i], b = outline[(i + 1) % outline.length];
    twiceArea += a.x * b.y - a.y * b.x;
  }
  return twiceArea.abs() / 2;
}

class RoomPreview extends StatelessWidget {
  const RoomPreview({super.key, required this.option})
    : eventTitle = null,
      details = null;
  RoomPreview.event({
    super.key,
    required Json event,
    required String activity,
    this.details,
  }) : eventTitle = "${event['name']} · $activity",
       option = {...event['room'] as Json, '_sourceItems': event['items']};
  final String? eventTitle;
  final Widget Function(String arrangement)? details;
  final Json option;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = eventTitle != null;
    List<Json> optionalRows(String key) =>
        (option[key] as List? ?? const []).cast<Json>();
    final items = optionalRows(source ? '_sourceItems' : '_features');
    final features = items
        .where((i) => permanentKinds.contains(i['kind']))
        .toList();
    final furniture = source ? roomSilhouettes(option, items) : <Json>[];
    final models = optionalRows('_models')
        .where((m) => m['source'] == 'Salle')
        .toList();
    String meters(dynamic value) =>
        number(value)
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'\.?0+$'), '')
            .replaceAll('.', ',');
    final name = option['name'] as String;
    final painter = _RoomPainter(option, features, furniture);
    Widget drawing() => RepaintBoundary(
      child: CustomPaint(painter: painter, child: const SizedBox.expand()),
    );
    final counts = <String, int>{};
    for (final f in furniture) {
      final k = f['kind'] as String;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    if (!source) {
      for (final m in models) {
        final k = switch (m['shape']) {
          'chaise' => 'chair',
          'chaise enfant' => 'child',
          'banc' => 'bench',
          'emplacement PMR' => 'pmr',
          'autre' => 'other',
          _ => 'table',
        };
        counts[k] = (counts[k] ?? 0) + (m['quantity'] as int);
      }
    }
    String countLabel(String k, int count) {
      if (k == 'child') {
        return count == 1 ? '1 chaise enfant' : '$count chaises enfant';
      }
      final noun = switch (k) {
        'chair' => 'chaise',
        'bench' => 'banc',
        'pmr' => 'emplacement',
        'table' => 'table',
        _ => 'meuble',
      };
      return '$count $noun${count > 1 ? 's' : ''}${k == 'pmr' ? ' PMR' : ''}';
    }

    final arrangement = counts.entries
        .map((e) => countLabel(e.key, e.value))
        .join(' · ');
    final stock = models.isEmpty
        ? 'Aucun mobilier enregistré pour cette salle'
        : 'Mobilier disponible · $arrangement';
    final seats = theoreticalRoomSeats(models);
    Widget capacity() => Row(
      children: [
        Icon(
          Icons.event_seat_outlined,
          size: 18,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            seats == 1
                ? '1 place assise théorique'
                : '$seats places assises théoriques',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    );
    final note = eventTitle != null
        ? '$name · ${meters(option["width"])} × ${meters(option["height"])} m'
        : '';
    final contents = arrangement.isEmpty
        ? 'Aucun mobilier dans la salle'
        : arrangement;
    final summary =
        details?.call(contents) ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${meters(option["width"])} × ${meters(option["height"])} m · ${meters(roomFloorArea(option))} m² · ${features.length} élément${features.length == 1 ? '' : 's'} ${source
                  ? 'sur le plan'
                  : features.length == 1
                  ? 'permanent'
                  : 'permanents'}',
            ),
            const SizedBox(height: 6),
            Text(
              stock,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (models.isNotEmpty) capacity(),
            if (models.isNotEmpty)
              Text(
                models
                    .map((m) => "${m['quantity']} × ${m['name']}")
                    .join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        );
    void enlarge() {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(eventTitle ?? name),
          content: SizedBox(
            width: 800,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: min(440.0, MediaQuery.sizeOf(c).height * .46),
                    width: double.infinity,
                    child: InteractiveViewer(maxScale: 8, child: drawing()),
                  ),
                  if (eventTitle != null) Text('Sur le plan · $contents'),
                  if (note.isNotEmpty) Text(note),
                  if (features.isNotEmpty)
                    Text(
                      '${eventTitle != null ? 'Sur le plan d’origine' : 'Éléments repris'} · ${features.map((i) => i["label"] ?? objectLabels[i["kind"]]).join(", ")}',
                    ),
                  if (eventTitle == null) ...[
                    const Divider(),
                    Text(stock, style: theme.textTheme.titleSmall),
                    if (models.isNotEmpty) ...[
                      capacity(),
                      Text(
                        'Total des places aux tables, sur les chaises et les bancs de la salle. La disposition et les passages peuvent réduire ce nombre.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                  for (final m in models)
                    Text("${m['quantity']} × ${m['name']}"),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (c, box) {
          final stacked = box.maxWidth < 410;
          final thumb = Tooltip(
            message: 'Agrandir le plan de ${eventTitle ?? name}',
            child: Material(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: enlarge,
                child: SizedBox(
                  width: stacked || (eventTitle != null && details == null)
                      ? double.infinity
                      : eventTitle == null
                      ? min(230.0, box.maxWidth * .36)
                      : min(190.0, box.maxWidth * .3),
                  height: eventTitle == null
                      ? 132
                      : details == null
                      ? 165
                      : 106,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      drawing(),
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(3),
                            child: Icon(Icons.zoom_in, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          if (eventTitle != null && details == null) return thumb;
          return stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [thumb, const SizedBox(height: 6), summary],
                )
              : Row(
                  children: [
                    thumb,
                    const SizedBox(width: 14),
                    Expanded(child: summary),
                  ],
                );
        },
      ),
    );
  }
}

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.room, this.features, this.furniture);
  final Json room;
  final List<Json> features, furniture;
  @override
  void paint(Canvas canvas, Size size) {
    final w = number(room['width']), h = number(room['height']);
    if (w <= 0 || h <= 0 || size.shortestSide <= 20) return;
    final scale = min((size.width - 20) / w, (size.height - 20) / h);
    final pts = roomPolygon(room);
    final outline = Path();
    if (pts.isEmpty) {
      outline.addRect(Rect.fromLTWH(0, 0, w, h));
    } else {
      outline.addPolygon([for (final p in pts) Offset(p.x, p.y)], true);
    }
    canvas.save();
    canvas.translate(
      (size.width - w * scale) / 2,
      (size.height - h * scale) / 2,
    );
    canvas.scale(scale);
    canvas.drawPath(outline, Paint()..color = const Color(0xfffbfcff));
    canvas.save();
    canvas.clipPath(outline);
    final grid = Paint()
      ..color = const Color(0xffe6ebf0)
      ..strokeWidth = .7 / scale;
    final step = max(1, (14 / scale).ceil());
    for (var x = step; x < w; x += step) {
      canvas.drawLine(Offset(x.toDouble(), 0), Offset(x.toDouble(), h), grid);
    }
    for (var y = step; y < h; y += step) {
      canvas.drawLine(Offset(0, y.toDouble()), Offset(w, y.toDouble()), grid);
    }
    for (final item in [...features, ...furniture]) {
      final movable = isSeatingFurniture(item);
      final fill = planFill(item);
      if (fill == 'Invisible') continue;
      final color = switch (item['kind']) {
        'entry' => const Color(0xffb7e5cd),
        'exit' => const Color(0xffffdf94),
        'door' => const Color(0xffffc5a5),
        _ => movable ? const Color(0xff91b9cd) : Color(planStyleColor(item)),
      };
      final a = number(item['w']), b = number(item['h']);
      final rect = Rect.fromCenter(center: Offset.zero, width: a, height: b);
      final shape = Path();
      if (item['shape'] == 'cercle') {
        shape.addOval(rect);
      } else {
        shape.addRect(rect);
      }
      canvas.save();
      canvas.translate(number(item['x']) + a / 2, number(item['y']) + b / 2);
      canvas.rotate(number(item['angle']) * pi / 180);
      if (fill != 'Contour seul') {
        canvas.drawPath(shape, Paint()..color = color);
      }
      final ink = Paint()
        ..color = movable
            ? const Color(0xff345a70)
            : Color(planOutlineColor(color.toARGB32()))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / scale;
      canvas.drawPath(shape, ink);
      if (fill.startsWith('Hachures')) {
        canvas.save();
        canvas.clipPath(shape);
        for (double x = rect.left - b; x < rect.right; x += 8 / scale) {
          canvas.drawLine(Offset(x, rect.top), Offset(x + b, rect.bottom), ink);
          if (fill == 'Hachures croisées') {
            canvas.drawLine(
              Offset(x, rect.bottom),
              Offset(x + b, rect.top),
              ink,
            );
          }
        }
        canvas.restore();
      }
      if (!movable && a * scale > 24 && b * scale > 13) {
        final text = TextPainter(
          text: TextSpan(
            text: '${item["label"] ?? ""}',
            style: TextStyle(
              color: const Color(0xff172c38),
              fontSize: 11 / scale,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: a - 4 / scale);
        text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      }
      canvas.restore();
    }
    canvas.restore();
    canvas.drawPath(
      outline,
      Paint()
        ..color = const Color(0xff506277)
        ..strokeWidth = 1.5 / scale
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoomPainter old) => true;
}
