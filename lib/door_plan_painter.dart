import 'dart:math';

import 'package:flutter/material.dart';

import 'domain.dart';

class DoorPlanPainter extends CustomPainter {
  DoorPlanPainter(
    this.project,
    this.doors,
    this.scale, {
    required this.swings,
    required this.clearance,
    required this.dark,
    super.repaint,
  });
  final Json project;
  final List<Json> doors;
  final double scale;
  final bool swings, clearance, dark;

  @override
  void paint(Canvas canvas, Size size) {
    final marks = [
      for (final door in doors)
        if (doorPlanGeometry(project, door) case final mark?)
          (mark, door['doorPmr'] == 'Oui'),
    ];
    if (clearance) {
      canvas.save();
      final room = project['room'] as Json;
      final outline = roomPolygon(room);
      if (outline.isEmpty) {
        canvas.clipRect(
          Rect.fromLTWH(
            0,
            0,
            number(room['width']) * scale,
            number(room['height']) * scale,
          ),
        );
      } else {
        canvas.clipPath(
          Path()..addPolygon([
            for (final p in outline) Offset(p.x, p.y) * scale,
          ], true),
        );
      }
      for (final (mark, pmr) in marks) {
        final tint = pmr
            ? (dark ? const Color(0xffcbb5ef) : const Color(0xff7954a6))
            : (dark ? const Color(0xff94d3cf) : const Color(0xff277c80));
        final path = Path()
          ..addPolygon([
            for (final p in furnitureCorners(mark.clearance))
              Offset(p.x, p.y) * scale,
          ], true);
        canvas.drawPath(path, Paint()..color = tint.withValues(alpha: .15));
        final pen = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = tint;
        for (final contour in path.computeMetrics()) {
          for (double d = 0; d < contour.length; d += 7) {
            canvas.drawPath(
              contour.extractPath(d, min(d + 4, contour.length)),
              pen,
            );
          }
        }
      }
      canvas.restore();
    }
    if (!swings) return;
    for (final (mark, _) in marks) {
      final arc = mark.swing;
      if (arc == null) continue;
      final pivot = Offset(arc.hinge.x, arc.hinge.y) * scale;
      final radius = arc.radius * scale;
      final end = pivot + Offset.fromDirection(arc.start + arc.sweep, radius);
      final box = Rect.fromCircle(center: pivot, radius: radius);
      // A fine halo keeps the line legible over both the grid and the door.
      for (final halo in [true, false]) {
        final ink = halo
            ? Colors.white.withValues(alpha: .85)
            : const Color(0xff253d50);
        final pen = Paint()
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..color = ink
          ..strokeWidth = halo ? 2.7 : 1.15;
        canvas.drawArc(box, arc.start, arc.sweep, false, pen);
        canvas.drawLine(pivot, end, pen..strokeWidth = halo ? 4 : 2.4);
        canvas.drawCircle(pivot, halo ? 3.2 : 2.3, Paint()..color = ink);
      }
    }
  }

  @override
  bool shouldRepaint(DoorPlanPainter oldDelegate) => true;
}
