import 'package:flutter/material.dart';

import 'domain.dart';
import 'event_intent.dart';
import 'keyboard_dialog.dart';
import 'room_preview.dart';
import 'room_library.dart';

bool _customUse(Json event, String use) {
  final needs = event['planningNeeds'] as List?;
  return selectedEventType(event) == 'Personnalisé' &&
      (needs == null || needs.isEmpty || needs.contains(use));
}

bool usesSeatedTables(Json event) =>
    _customUse(event, 'tables') ||
    ['Repas', 'Loto', 'Soirée'].contains(selectedEventType(event)) ||
    tables(event).any(
      (t) => t['kind'] == 'table' && furnitureUse(t) == furnitureUses.first,
    ) ||
    rows(event, 'types').any(
      (t) =>
          t['enabled'] != false &&
          ['rectangle', 'cercle', 'carré'].contains(t['shape']) &&
          t['usage'] == furnitureUses.first,
    );

/// Relevant to actual uses, including mixed events; never deletes settings.
bool relevantComfortField(Json event, String key) {
  final stands =
      eventAssignmentMode(event) == assignmentModes[1] ||
      eventActivities(event)
          .any((a) => ['Marché de Noël', 'Brocante'].contains(a)) ||
      rows(event, 'groups').any(isStandBooking) ||
      tables(event).any((t) => furnitureUse(t) == furnitureUses[1]) ||
      rows(
        event,
        'types',
      ).any((t) => t['enabled'] != false && t['usage'] == furnitureUses[1]) ||
      _customUse(event, 'stands');
  if (const {
    'seatWidth',
    'seatDepth',
    'tableGap',
    'wallGap',
    'sharedPmrGap',
    'sharedGap',
    'wallChairClearance',
  }.contains(key)) {
    return usesSeatedTables(event);
  }
  if (['exhibitorGap', 'parcoursWallGap'].contains(key)) {
    return stands;
  }
  final shapes = rows(
    event,
    'types',
  ).where((t) => t['enabled'] != false).map((t) => t['shape']).toSet();
  final kinds = tables(event).map((t) => t['kind']).toSet();
  if (['childChairWidth', 'childChairDepth'].contains(key)) {
    return shapes.contains('chaise enfant');
  }
  if (key == 'benchSeatWidth') {
    return shapes.contains('banc') || kinds.contains('bench');
  }
  if (const {'sceneGap', 'fanSideGap', 'stageGap'}.contains(key) &&
      preferredStage(event) == null) {
    return false;
  }
  if (key == 'stageGap') return stands || usesSeatedTables(event);
  if (['chairGap', 'rowGap', 'sceneGap', 'fanSideGap'].contains(key)) {
    return _customUse(event, 'audience') ||
        shapes.contains('banc') ||
        shapes.contains('chaise') ||
        kinds.contains('chair') ||
        kinds.contains('bench') ||
        eventActivities(event).contains('Concert / spectacle');
  }

  return true;
}

// Keep the stored activity key compatible with previous backups.
String activityLabel(String activity) => activity == 'Concert / spectacle'
    ? 'Concert / spectacle / conférence'
    : activity;

IconData activityIcon(String activity) => switch (activity) {
  'Repas' => Icons.restaurant,
  'Brocante' => Icons.storefront_outlined,
  'Marché de Noël' => Icons.park_outlined,
  'Loto' => Icons.casino_outlined,
  'Concert / spectacle' => Icons.theater_comedy_outlined,
  'Soirée' => Icons.celebration_outlined,
  _ => Icons.tune,
};
String activityDescription(String activity) => switch (activity) {
  'Repas' => 'Tables et places assises pour les convives.',
  'Brocante' => 'Emplacements et tables pour les exposants.',
  'Marché de Noël' => 'Stands pour les exposants et passage des visiteurs.',
  'Loto' => 'Places assises pour les joueurs.',
  'Concert / spectacle' =>
    'Chaises ou bancs face à la scène ou à l’intervenant.',
  'Soirée' => 'Accueil de participants ; repas facultatifs à préciser ensuite.',
  'Personnalisé' =>
    'Combiner repas, spectacle, stands… et adapter tous les réglages.',
  _ => 'Choisir librement les usages et les réglages.',
};

String furnitureGuide(String activity) => switch (activity) {
  'Concert / spectacle' => 'Pour les rangées face à la scène, ajoutez des chaises ou des bancs directement sur le plan.',
  'Brocante' || 'Marché de Noël' => 'Pour les exposants, choisissez des tables avec l’usage « Stand / exposition ».',
  'Personnalisé' => 'Les tables incluent leurs places assises. Vous pouvez aussi placer des chaises et des bancs indépendants sur le même plan, avec ou sans zones.',
  _ => 'Ajoutez seulement les tables. Réglez leurs places dans « Assises ». Les chaises et bancs ajoutés séparément créent des places supplémentaires.',
};

class EventSetupDialog extends StatefulWidget {
  const EventSetupDialog({
    super.key,
    this.rooms = const [],
    this.initialRoom,
    this.defineRoom,
  });
  final Json? initialRoom;
  final List<Json> rooms;
  final Future<Json?> Function(Json?)? defineRoom;
  @override
  State<EventSetupDialog> createState() => _EventSetupDialogState();
}

class EventTypeSelector extends StatelessWidget {
  const EventTypeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String? value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => RadioGroup<String>(
    groupValue: value,
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
    child: Column(
      children: [
        for (final option in eventActivityChoices)
          RadioListTile<String>(
            visualDensity: const VisualDensity(vertical: -2),
            value: option,
            controlAffinity: ListTileControlAffinity.leading,
            title: Row(
              children: [
                Icon(
                  activityIcon(option),
                  size: 24,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(activityLabel(option)),
                      Text(
                        activityDescription(option),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _EventSetupDialogState extends State<EventSetupDialog> {
  final name = TextEditingController();
  final people = TextEditingController();
  final stands = TextEditingController();
  final audienceCount = TextEditingController();
  late Json? chosenRoom = widget.initialRoom;
  List<Json> get features =>
      (chosenRoom?['_features'] as List? ?? []).cast<Json>();
  bool copyRoomStock = true;
  final Map<String, String> allowances = {};
  int? allowance(Json model) =>
      int.tryParse(allowances[model['id']] ?? '${model["quantity"]}');
  String? allowanceError(Json model) {
    final n = allowance(model);
    return n == null || n < 0 || n > model['quantity']
        ? 'De 0 à ${model["quantity"]}'
        : null;
  }

  List<Json> get roomStock =>
      (chosenRoom?['_models'] as List? ?? []).cast<Json>();
  bool get mixedSeats =>
      custom && needs.contains('tables') && needs.contains('audience');
  String? selectedType;
  String get type => selectedType ?? 'Personnalisé';
  final needs = <String>{'tables'};
  bool automaticName = true;
  String current = 'event';
  String placement = 'Attribué', unit = standUnits.first, meal = 'Non';
  String sides = seatingModes.first, assignment = assignmentModes.first;
  String? error;
  bool get custom => type == 'Personnalisé';
  EventIntent get intent => custom
      ? EventIntent([
          if (needs.contains('tables')) 'Soirée',
          if (needs.contains('audience')) 'Concert / spectacle',
          if (needs.contains('stands')) 'Brocante',
        ])
      : EventIntent([type]);
  bool get withMeals => type == 'Repas' || meal == 'Oui';
  String get resolvedName =>
      name.text.trim().isEmpty ? activityLabel(type) : name.text.trim();
  bool get splitOptions => custom && needs.length > 1;
  bool get editingOptions => current == (splitOptions ? 'options' : 'goal');
  List<String> get steps => [
    'event',
    if (custom) 'needs',
    if (splitOptions) 'options',
    'goal',
    'review',
  ];
  @override
  void dispose() {
    name.dispose();
    people.dispose();
    stands.dispose();
    audienceCount.dispose();
    super.dispose();
  }

  void changeType(String value) => setState(() {
    final selectedTypeBeforeChange = selectedType;
    selectedType = value;
    if (automaticName || name.text.trim().isEmpty) {
      automaticName = true;
      name.text = activityLabel(type);
    }
    if (selectedTypeBeforeChange != value) {
      meal = type == 'Repas' ? 'Oui' : 'Non';
      sides = intent.seatingSides;
      assignment = intent.defaultBooking;
    }
    error = null;
  });
  Future<void> next() async {
    if (current == 'event' && selectedType == null) {
      setState(() => error = 'Choisissez un type d’événement pour continuer.');
      return;
    }
    if (current == 'needs' && needs.isEmpty) {
      setState(
        () => error = 'Choisissez au moins un besoin pour préparer les questions suivantes.',
      );
      return;
    }
    if (current == 'goal') {
      for (final input in [
        if (intent.seating) people,
        if (mixedSeats) audienceCount,
        if (intent.stands) stands,
      ]) {
        final text = input.text.trim().replaceAll(',', '.');
        final value = double.tryParse(text);
        final metres = input == stands && unit == 'Mètres linéaires';
        if (text.isNotEmpty &&
            (value == null ||
                !value.isFinite ||
                value < 0 ||
                value > 10000 ||
                (!metres && int.tryParse(input.text.trim()) == null))) {
          setState(
            () => error = metres
                ? 'Indiquez un métrage de 0 à 10 000, ou laissez vide.'
                : 'Indiquez un nombre entier de 0 à 10 000, ou laissez vide.',
          );
          return;
        }
      }
    }
    final index = steps.indexOf(current);
    if (index < steps.length - 1) {
      setState(() {
        current = steps[index + 1];
        error = null;
      });
      return;
    }
    if (copyRoomStock && roomStock.any((m) => allowanceError(m) != null)) {
      setState(
        () => error = 'Vérifiez les quantités autorisées pour cette salle.',
      );
      return;
    }
    final personCount = intent.seating
        ? int.tryParse(people.text.trim())
        : null;
    final standCount = intent.stands
        ? double.tryParse(stands.text.trim().replaceAll(',', '.'))
        : null;
    final room = await widget.defineRoom?.call(chosenRoom);
    if (!mounted || (widget.defineRoom != null && room == null)) return;
    if (room != null &&
        features.any((i) => !obliqueInsideRoom({'room': room}, i))) {
      setState(
        () => error = 'Un élément permanent dépasse de la salle. Vérifiez ses dimensions.',
      );
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      if (features.isNotEmpty)
        'items': [for (final i in features) clone(i)..['id'] = uid()],
      'room': ?room,
      if (chosenRoom?['_libraryId'] != null)
        'roomLibraryId': chosenRoom!['_libraryId'],
      if (copyRoomStock && roomStock.isNotEmpty)
        'types': [
          for (final m in roomStock)
            eventRoomModel(
              m,
              chosenRoom?['_libraryId'],
              allowed: allowance(m),
              stands: intent.stands && !intent.seating,
            ),
        ],
      'name': resolvedName,
      'joining': 'Petits côtés',
      'activity': type,
      'activities': [type],
      'planningNeeds': custom
          ? needs.toList()
          : [
              if (intent.seating) intent.scene ? 'audience' : 'tables',
              if (intent.stands) 'stands',
            ],
      'mealService': withMeals ? 'Oui' : 'Non',
      'defaultSides': sides,
      'assignmentMode': intent.bookingModes.contains(assignment)
          ? assignment
          : intent.defaultBooking,
      'standUnit': unit,
      'seatingAssignment': placement,
      'attendanceTarget': mixedSeats ? null : personCount,
      'preparationGoal': {
        'people': ?personCount,
        if (mixedSeats) 'audience': ?int.tryParse(audienceCount.text.trim()),
        unit == 'Mètres linéaires' ? 'metres' : 'stands': ?standCount,
      },
    });
  }

  Widget choice(
    String label,
    String selected,
    List<String> options,
    ValueChanged<String> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in options)
            ChoiceChip(
              label: Text(switch (option) {
                'Attribué' => 'Places attribuées',
                'Libre' => 'Places assises au choix',
                _ => option,
              }),
              selected: option == selected,
              onSelected: (_) => setState(() => change(option)),
            ),
        ],
      ),
      const SizedBox(height: 16),
    ],
  );
  Widget summaryItem(IconData icon, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(value)),
      ],
    ),
  );

  Widget reviewCard() {
    final theme = Theme.of(context);
    String target(TextEditingController c, String unit) => c.text.trim().isEmpty
        ? 'Objectif à préciser'
        : '${c.text.trim()} $unit';
    return Card(
      margin: const EdgeInsets.only(bottom: 18),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Icon(activityIcon(type))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(resolvedName, style: theme.textTheme.titleMedium),
                      if (resolvedName != activityLabel(type))
                        Text(activityLabel(type)),
                    ],
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Modifier'),
                  onPressed: () => setState(() {
                    current = 'event';
                    error = null;
                  }),
                ),
              ],
            ),
            const Divider(),
            if (intent.seating) ...[
              if (custom ? needs.contains('tables') : !intent.scene)
                summaryItem(
                  Icons.table_restaurant_outlined,
                  "Tables · ${target(people, 'personnes')} · $sides",
                ),
              if (intent.scene)
                summaryItem(
                  Icons.theater_comedy_outlined,
                  "Devant la scène · ${target(mixedSeats ? audienceCount : people, 'places')}",
                ),
              summaryItem(
                Icons.event_seat_outlined,
                placement == 'Libre'
                    ? 'Places assises au choix'
                    : 'Places attribuées',
              ),
            ],
            if (intent.stands)
              summaryItem(
                Icons.storefront_outlined,
                "Exposants · ${target(stands, unit == 'Mètres linéaires' ? 'mètres linéaires' : 'stands')} · Réservation par ${unit == 'Tables' ? 'table' : 'métrage'}",
              ),
            summaryItem(
              Icons.restaurant_outlined,
              withMeals ? 'Repas prévus' : 'Sans repas',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => KeyboardDialog(
    title: eventWizardTitle(
      selectedType == null
          ? 'Créer un événement — étape 1'
          : 'Créer un événement — étape ${steps.indexOf(current) + 1} sur ${steps.length}',
    ),
    content: SizedBox(
      width: eventWizardWidth,
      height: wizardPageHeight,
      child: WizardScroll(
        key: ValueKey('event-page-$current'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (current == 'event') ...[
              TextField(
                controller: name,
                autofocus: true,
                onChanged: (_) => automaticName = name.text.trim().isEmpty,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.event_outlined),
                  labelText: 'Nom de l’événement (facultatif)',
                  helperText: 'Si laissé vide, le nom reprend le type choisi.',
                ),
              ),
              const SizedBox(height: 16),
              if (error == null)
                const Text('Quel événement préparez-vous ? Un seul choix.')
              else
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              EventTypeSelector(value: selectedType, onChanged: changeType),
            ],
            if (current == 'needs') ...[
              const Text(
                'Que souhaitez-vous aménager ? Plusieurs besoins possibles dans le mode Personnalisé.',
              ),
              for (final entry in {
                'tables': 'Tables pour repas ou jeux',
                'audience': 'Sièges devant une scène',
                'stands': 'Stands pour exposants',
              }.entries)
                CheckboxListTile(
                  value: needs.contains(entry.key),
                  title: Text(entry.value),
                  secondary: Icon(
                    entry.key == 'stands'
                        ? Icons.storefront_outlined
                        : entry.key == 'audience'
                        ? Icons.theater_comedy_outlined
                        : Icons.table_restaurant_outlined,
                  ),
                  onChanged: (v) => setState(() {
                    v == true ? needs.add(entry.key) : needs.remove(entry.key);
                    assignment = intent.defaultBooking;
                    error = null;
                  }),
                ),
              const Text(
                'Vous pouvez combiner tables, chaises et bancs sur le même plan, avec ou sans zones d’aménagement.',
              ),
            ],
            if (editingOptions && intent.seating) ...[
              choice(
                'Comment sont attribuées les places assises ?',
                placement,
                ['Attribué', 'Libre'],
                (v) => placement = v,
              ),
              Text(
                custom
                    ? needs.contains('tables')
                          ? 'Les tables incluent leurs assises. Ajoutez des chaises séparées uniquement pour les rangées de spectateurs.'
                          : 'Ajoutez des chaises ou des bancs face à la scène.'
                    : furnitureGuide(type),
              ),
              if (custom ? needs.contains('tables') : !intent.scene)
                ExpansionTile(
                  title: const Text('Réglages des tables'),
                  children: [
                    choice(
                      'Côtés assis par défaut',
                      sides,
                      seatingModes,
                      (v) => sides = v,
                    ),
                  ],
                ),
            ],
            if (editingOptions && intent.stands) ...[
              choice(
                'Comment les exposants réservent-ils ?',
                unit,
                standUnits,
                (v) => unit = v,
              ),
              const Text(
                'Les quantités et les besoins particuliers de chaque exposant se précisent dans sa réservation.',
              ),
            ],
            if (editingOptions && type != 'Repas')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Prévoir aussi des repas'),
                subtitle: const Text(
                  'Active les repas et les allergies dans les réservations.',
                ),
                value: meal == 'Oui',
                onChanged: (v) =>
                    setState(() => meal = v == true ? 'Oui' : 'Non'),
              ),
            if (current == 'goal') ...[
              const SizedBox(height: 12),
              Text(
                'Objectif facultatif',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              const SizedBox(height: 16),
              if (intent.seating)
                TextField(
                  controller: people,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.groups_outlined),
                    labelText: mixedSeats
                        ? 'Places à table (facultatif)'
                        : 'Nombre de personnes attendu (facultatif)',
                  ),
                ),
              if (mixedSeats) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: audienceCount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Places devant la scène (facultatif)',
                  ),
                ),
                const Text(
                  'Les mêmes personnes peuvent participer aux deux activités. Ces places ne sont pas additionnées au nombre de participants.',
                ),
              ],
              if (intent.stands) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: stands,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.storefront_outlined),
                    labelText: unit == 'Mètres linéaires'
                        ? 'Mètres linéaires à préparer (facultatif)'
                        : 'Nombre de stands attendu (facultatif)',
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                intent.stands
                    ? 'Le calcul utilise le stock autorisé. Vous pourrez ajuster le nombre de tables par stand.'
                    : 'Laissez ce champ vide pour estimer ensuite la capacité avec votre stock. Vous pourrez modifier l’objectif à tout moment.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (current == 'review') ...[
              reviewCard(),
              if (widget.rooms.isNotEmpty)
                DropdownButtonFormField<Json>(
                  isExpanded: true,
                  initialValue: chosenRoom,
                  decoration: const InputDecoration(
                    labelText: 'Salle de départ',
                  ),
                  items: [
                    const DropdownMenuItem<Json>(
                      value: null,
                      child: Text('Nouvelle salle'),
                    ),
                    for (final r in widget.rooms)
                      DropdownMenuItem<Json>(
                        value: r,
                        child: Text(
                          "${r['name']} · ${r['width']} × ${r['height']} m · ${r['_from'] ?? ''}",
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    chosenRoom = v;
                    allowances.clear();
                    copyRoomStock = true;
                    error = null;
                  }),
                ),
              if (chosenRoom != null)
                RoomPreview(option: chosenRoom!)
              else
                summaryItem(
                  Icons.meeting_room_outlined,
                  'Nouvelle salle · Vous indiquerez ses dimensions à l’étape suivante.',
                ),
              if (roomStock.isNotEmpty)
                CheckboxListTile(
                  value: copyRoomStock,
                  onChanged: (v) => setState(() {
                    copyRoomStock = v == true;
                    error = null;
                  }),
                  title: const Text(
                    'Reprendre le mobilier appartenant à la salle',
                  ),
                  subtitle: const Text(
                    'Le mobilier reste en stock, sans placement ni réservation.',
                  ),
                ),
              if (roomStock.isNotEmpty && copyRoomStock) ...[
                if (roomStock.every((m) => allowanceError(m) == null))
                  summaryItem(
                    Icons.inventory_2_outlined,
                    "Mobilier retenu pour cet événement · ${roomStock.fold<int>(0, (n, m) => n + allowance(m)!)} sur ${roomStock.fold<int>(0, (n, m) => n + (m['quantity'] as int))}",
                  ),
                const Text(
                  'Quantités autorisées pour cet événement. Saisissez 0 pour désactiver un modèle.',
                ),
                for (final m in roomStock)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            "${m['name']} · ${m['quantity']} en stock",
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 130,
                          child: TextFormField(
                            key: ValueKey(
                              'room-limit-${chosenRoom.hashCode}-${m["id"]}',
                            ),
                            initialValue:
                                allowances[m['id']] ?? '${m["quantity"]}',
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Autorisé',
                              isDense: true,
                              errorText: allowanceError(m),
                            ),
                            onChanged: (v) => setState(() {
                              allowances[m['id']] = v.trim();
                              error = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (custom && needs.length > 1)
                const Text(
                  'Plusieurs usages : le guide vous proposera des zones aménageables, sans les imposer.',
                ),
              if (intent.bookingModes.length > 1)
                ExpansionTile(
                  title: const Text('Autres réglages'),
                  children: [
                    if (intent.bookingModes.length > 1)
                      choice(
                        'Usage principal des nouvelles réservations',
                        assignment,
                        intent.bookingModes,
                        (v) => assignment = v,
                      ),
                  ],
                ),
              summaryItem(
                Icons.explore_outlined,
                'Après la création, la boussole « Me guider » vous aidera à préparer le plan. Vous pourrez ajuster le mobilier à la main.',
              ),
            ],
            if (error != null && current != 'event')
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      if (current != 'event')
        TextButton(
          onPressed: () => setState(() {
            current = steps[steps.indexOf(current) - 1];
            error = null;
          }),
          child: const Text('Précédent'),
        ),
      FilledButton(
        style: wizardNextStyle(context),
        onPressed: next,
        child: Text(current == 'review' ? 'Définir la salle' : 'Suivant'),
      ),
    ],
  );
}
