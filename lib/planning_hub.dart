part of 'main.dart';

extension _PlanningHub on _HomeState {
  bool get showsStands => eventBookingModes(p!).contains(assignmentModes[1]);
  bool get showsSeats => eventBookingModes(p!).contains(assignmentModes.first);
  String get bookingLabel => showsSeats && showsStands
      ? 'les places ou les stands'
      : showsStands
      ? 'les stands'
      : 'les places';

  Future<void> planningHub() async {
    if (p == null || planReadOnly || arranging || preparingFurniture) return;
    final id = p!['id'];
    final activity = selectedEventType(p!);
    final unit = showsStands && !showsSeats
        ? 'stands ou mètres linéaires'
        : showsStands
        ? 'places ou stands'
        : 'places';
    final hint = switch (activity) {
      'Loto' =>
        lotoStage(p!) == null
            ? 'Indiquez la scène dans les propriétés de la zone pour orienter les tables du loto.'
            : 'Les tables du loto sont perpendiculaires à la scène par défaut.',
      'Concert / spectacle' => 'Disposez les sièges en rangées face à la scène et choisissez les allées.',
      'Repas' => 'Les assises sont incluses dans les tables. Les réservations précisent les repas et les allergies.',
      'Brocante' || 'Marché de Noël' => 'Prévoyez les stands et le passage des visiteurs. Le parcours en S se règle en réorganisant les tables.',
      _ => furnitureGuide(activity),
    };
    final areas = rows(p!, 'items').where(isLayoutArea).toList();
    var scope = '';
    final choice = await showDialog<String>(
      context: context,
      builder: (c) {
        Widget option(String key, IconData icon, String name, String text) =>
            ListTile(
              key: ValueKey('planning-$key'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: Theme.of(c).colorScheme.primary),
              title: Text(name),
              subtitle: Text(text),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, key),
            );
        return KeyboardDialog(
          title: const Text('Aménager la salle'),
          content: SizedBox(
            width: 510,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (areas.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      key: const ValueKey('planning-scope'),
                      initialValue: scope,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Où disposer le mobilier ?',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Toute la salle'),
                        ),
                        const DropdownMenuItem(
                          value: layoutOutside,
                          child: Text('Hors zones d’aménagement'),
                        ),
                        for (final area in areas)
                          DropdownMenuItem(
                            value: area['id'] as String,
                            child: Text(
                              '${area['label']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => scope = v ?? '',
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'Que souhaitez-vous obtenir ?',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  option(
                    'target',
                    Icons.flag_outlined,
                    'Atteindre un objectif',
                    'Calculer le mobilier nécessaire en fonction du nombre de $unit.',
                  ),
                  option(
                    'maximum',
                    Icons.open_in_full,
                    'Rechercher la capacité maximale',
                    'Essayer le stock autorisé dans l’espace choisi.',
                  ),
                  option(
                    'existing',
                    Icons.dashboard_customize_outlined,
                    'Réorganiser le mobilier existant',
                    'Choisir les zones, les modèles et les espacements sans ajouter de mobilier.',
                  ),
                  if (rows(p!, 'items').any(isLayoutArea))
                    TextButton.icon(
                      icon: const Icon(Icons.grid_view),
                      label: const Text('Objectifs par zone'),
                      onPressed: () => Navigator.pop(c, 'zones'),
                    ),
                  const Divider(),
                  Text(hint, style: Theme.of(c).textTheme.bodySmall),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
          ],
        );
      },
    );
    if (!mounted || choice == null || p?['id'] != id || planReadOnly) return;
    if (choice == 'existing') {
      await arrangeWithOptions(zoneId: scope.isEmpty ? null : scope);
      return;
    }
    if (choice == 'zones' || scope.isNotEmpty) {
      await goalPlanner(
        zoneId: scope.isEmpty ? null : scope,
        maximum: choice == 'zones' ? null : choice == 'maximum',
      );
      return;
    }
    if (rows(p!, 'types').isEmpty) {
      refreshMixed(() => page = 1);
      toast(
        'Ajoutez d’abord le mobilier disponible, puis revenez sur le plan.',
      );
      return;
    }
    bool hasGoal() =>
        (showsSeats && number(p!['attendanceTarget']) > 0) ||
        (p!['preparationGoal'] as Map? ?? {}).values.any((v) => number(v) > 0);
    if (choice == 'target' && !hasGoal()) {
      if (!await editPreparationGoal() || !mounted || p?['id'] != id) return;
      if (!hasGoal()) {
        toast(
          'Précisez un objectif positif ou choisissez la capacité maximale.',
        );
        return;
      }
    }
    await prepareFurniture(maximum: choice == 'maximum');
  }
}

// Compare physical arrangements, ignoring generated identifiers and table numbering.
String _layoutFingerprint(Json draft) {
  final items = [
    for (final t in tables(draft))
      jsonEncode([
        t['type'],
        t['kind'],
        for (final k in ['x', 'y', 'w', 'h', 'angle'])
          number(t[k]).toStringAsFixed(3),
      ]),
  ]..sort();
  return jsonEncode(items);
}

Json compareFurnitureDrafts(Json source, Json args) {
  final seen = {args['fingerprint']};
  final results = <Json>[];
  final counts = args['counts'] == null
      ? null
      : Map<String, int>.from(args['counts']);
  final originalCorner =
      source['arrangementCorner'] ?? arrangementCorners.first;
  void attempt(
    String label,
    Map<String, int>? mix,
    String corner, {
    bool comfort = false,
  }) {
    if (results.length >= 2) return;
    try {
      final trial = clone(source)..['arrangementCorner'] = corner;
      if (comfort) {
        final settings = eventComfort(trial);
        trial['comfort'] = {
          ...settings,
          for (final k in ['tableGap', 'sharedGap', 'sharedPmrGap', 'rowGap'])
            k: number(settings[k]) + .2,
        };
      }
      final draft = mix == null ? trial : buildFurnitureDraft(trial, mix);
      if (draft['preparationSkipArrangement'] != true) arrangeProject(draft);
      if (seen.add(_layoutFingerprint(draft))) {
        if (comfort) {
          if (source['comfort'] is Map) {
            draft['comfort'] = clone(source['comfort']);
          } else {
            draft.remove('comfort');
          }
        }
        results.add({'name': label, 'draft': draft});
      }
    } on FormatException {
      // A variant can be infeasible even when the first proposal fits.
    }
  }

  if (counts != null) {
    for (final key in ['quantities', 'available', 'alternative']) {
      if (args[key] == null) continue;
      final mix = Map<String, int>.from(args[key]);
      if (!mix.values.any((n) => n > 0) ||
          counts.keys.every((k) => counts[k] == mix[k])) {
        continue;
      }
      attempt(
        switch (key) {
          'alternative' => 'Autre combinaison',
          'quantities' => 'Objectif',
          _ => 'Stock autorisé',
        },
        mix,
        originalCorner,
      );
    }
  }
  if ((source['arrangementMode'] ?? 'Standard') == 'Standard' ||
      counts != null) {
    if (usesSeatedTables(source) ||
        selectedEventType(source) == 'Concert / spectacle') {
      attempt('Confort · +20 cm', counts, originalCorner, comfort: true);
    }
    for (final corner
        in arrangementCorners.reversed
            .where((v) => v != originalCorner)
            .take(2)) {
      attempt('Départ · $corner', counts, corner);
    }
  }
  return {'variants': results};
}

Future<Json?> _comparePlans(
  BuildContext context,
  Json draft,
  Json source, {
  Json options = const {},
  int? goal,
}) async {
  final Json? output;
  try {
    output = await _placementDialog(
      context,
      'Comparaison des dispositions…',
      'compare',
      source,
      args: {...options, 'fingerprint': _layoutFingerprint(draft)},
    );
  } catch (_) {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => KeyboardDialog(
          title: const Text('Comparaison indisponible'),
          content: const Text(
            'Le calcul des variantes a échoué. Votre premier aperçu reste disponible.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Retour'),
            ),
          ],
        ),
      );
    }
    return null;
  }
  if (output == null || !context.mounted) return null;
  final variants = [
    <String, dynamic>{'name': 'Mon essai', 'draft': draft},
    ...rows(output, 'variants'),
  ];
  final cards = <Widget>[];
  for (final option in variants) {
    final project = option['draft'] as Json;
    final checks = preparationFindings(project);
    final painter = FurnitureProposalPainter(project, checks);
    final problems = checks
        .where((f) => !f.ignored && (f.important || f.repair != null))
        .length;
    final inside = tables(project)
        .where((t) => !tableOutsideRoom(project, t))
        .toList();
    final stands = inside
        .where((t) => furnitureUse(t) == furnitureUses[1])
        .toList();
    final stats = workspaceStats(project);
    final target = goal ?? stats['target'];
    final capacity = stats['capacity'] as int;
    final delta = target == null || target <= 0
        ? ''
        : capacity >= target
        ? ' · objectif atteint'
        : ' · manque ${target - capacity}';
    final outside = tables(project).length - inside.length;
    final name = option['name'] as String;
    cards.add(
      SizedBox(
        width: 264,
        child: Card.outlined(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleMedium),
                SizedBox(
                  height: 125,
                  width: double.infinity,
                  child: CustomPaint(painter: painter),
                ),
                if (stands.length != inside.length || stands.isEmpty)
                  Text('$capacity places$delta'),
                if (stands.isNotEmpty)
                  Text(
                    '${stands.length} stands · ${stands.fold<double>(0, (n, t) => n + standLength(t)).toStringAsFixed(2)} m',
                  ),
                Text(
                  '${inside.where((t) => t["kind"] == "table").length} tables · $outside hors salle',
                ),
                Text(
                  '$problems conflit(s)',
                  style: TextStyle(
                    color: problems == 0
                        ? null
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (c) => KeyboardDialog(
                          title: Text(name),
                          content: SizedBox(
                            width: 820,
                            height: 460,
                            child: InteractiveViewer(
                              maxScale: 8,
                              child: CustomPaint(painter: painter),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('Fermer'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('Vue 2D'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => RoomViewer(
                            project: clone(project),
                            conflicts: painter.conflicts,
                          ),
                        ),
                      ),
                      child: const Text('Vue 3D'),
                    ),
                  ],
                ),
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(context, project),
                  child: const Text('Choisir cet essai'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  return showDialog<Json>(
    context: context,
    builder: (c) => KeyboardDialog(
      title: const Text('Comparer les dispositions'),
      content: SizedBox(
        width: 810,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                cards.length == 1
                    ? 'Aucune autre disposition distincte trouvée avec ces réglages.'
                    : 'Choisissez un essai pour le vérifier avant de l’appliquer.',
              ),
              Wrap(alignment: WrapAlignment.center, children: cards),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Retour'),
        ),
      ],
    ),
  );
}
