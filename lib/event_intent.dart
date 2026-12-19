import 'domain.dart';

/// Describes needs, independently of the legacy primary activity label.
class EventIntent {
  EventIntent(Iterable<String> selected) : activities = selected.toSet();
  final Set<String> activities;
  bool get custom => activities.isEmpty || activities.contains('Personnalisé');
  bool get stands =>
      custom ||
      activities.any((a) => ['Brocante', 'Marché de Noël'].contains(a));
  bool get seating =>
      custom ||
      activities.any(
        (a) => ['Repas', 'Loto', 'Soirée', 'Concert / spectacle'].contains(a),
      );
  bool get meals => activities.contains('Repas');
  bool get scene => activities.contains('Concert / spectacle');
  List<String> get bookingModes => [
    if (seating) assignmentModes.first,
    if (stands) assignmentModes[1],
  ];
  String get defaultBooking =>
      stands && !custom ? assignmentModes[1] : assignmentModes.first;
  String get seatingSides => meals
      ? 'Longs côtés'
      : stands && !seating
      ? 'Un côté'
      : 'Longs côtés';
}

/// Keep existing mixed uses reachable, without proposing stands for every meal.
List<String> eventBookingModes(Json event) {
  final intent = EventIntent(eventActivities(event));
  final modes = intent.bookingModes.toSet();
  if (event['activities'] == null) modes.add(eventAssignmentMode(event));
  for (final g in rows(event, 'groups')) {
    modes.add(isStandBooking(g) ? assignmentModes[1] : assignmentModes.first);
  }
  for (final t in tables(event)) {
    if (furnitureUse(t) == furnitureUses[1]) modes.add(assignmentModes[1]);
    if (furnitureUse(t) == furnitureUses.first) {
      modes.add(assignmentModes.first);
    }
  }
  return assignmentModes.where(modes.contains).toList();
}
