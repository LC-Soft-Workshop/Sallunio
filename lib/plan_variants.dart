part of 'main.dart';

// Keep participant records, inventory, locks and the room directory with the event.
const _variantKeys = [
  'items',
  'planLayerOrder',
  'joining',
  'joinGap',
  'joinGapSides',
  'wallSupport',
  'comfort',
  'aisle',
  'seatingSides',
  'parcoursSettings',
  'parcoursPlan',
  'audienceSettings',
  'obliqueSettings',
  'obliqueWarnings',
  'layoutGoal',
  'layoutSelection',
  'layoutRoutes',
  'layoutGeneralSettings',
  'arrangementMode',
  'arrangementCorner',
  'lotoDirection',
  'arrangementAisle',
  'layoutUnplacedCount',
];

Json _variantFields(Json event) => {
  'width': event['room']['width'],
  'height': event['room']['height'],
  for (final key in _variantKeys)
    if (event.containsKey(key)) key: event[key],
};
Json planVariant(Json event) => clone(_variantFields(event));

Json applyPlanVariant(Json event, Json saved) {
  if (event['eventLocked'] == true || event['planLocked'] == true) {
    throw const FormatException(
      'Déverrouillez le plan pour appliquer une variante.',
    );
  }
  return _variantPreview(event, saved);
}

Json _variantPreview(Json event, Json saved) {
  if (saved['width'] != event['room']['width'] ||
      saved['height'] != event['room']['height']) {
    throw const FormatException(
      'Les dimensions de la salle ont changé. La variante reste disponible mais ne peut pas être appliquée.',
    );
  }
  final draft = clone(event), plan = clone(saved);
  for (final key in _variantKeys) {
    if (plan.containsKey(key)) {
      draft[key] = plan[key];
    } else {
      draft.remove(key);
    }
  }
  final current = {for (final t in tables(draft)) t['id']: t};
  final stock = {for (final model in rows(event, 'types')) model['id']: model};
  final used = <String, int>{};
  for (final t in current.values) {
    final id = t['type'];
    if (id == null || id == '') continue;
    final model = stock[id];
    if (model == null) {
      throw FormatException(
        'Le modèle de ${t["label"]} manque dans le mobilier actuel.',
      );
    }
    final count = used.update(id, (v) => v + 1, ifAbsent: () => 1);
    if (count >
        min(
          number(model['quantity']),
          number(model['limit'], number(model['quantity'])),
        )) {
      throw FormatException(
        'Stock insuffisant pour ${model["name"]}. Vérifiez la quantité autorisée.',
      );
    }
  }
  for (final g in rows(event, 'groups')) {
    for (final id in [
      g['reserved'],
      for (final key in ['alloc', 'standAlloc', 'seats'])
        for (final a in (g[key] as List? ?? [])) a['table'],
    ]) {
      if (id == null || id == '') continue;
      if (current[id] == null ||
          (furnitureUse(current[id]!) == furnitureUses[1]) !=
              isStandBooking(g) ||
          furnitureUse(current[id]!) == 'Service') {
        throw FormatException(
          'Une place ou un stand de ${g["name"]} est absent ou incompatible. Revoyez cette attribution avant de changer de plan.',
        );
      }
    }
  }
  // The same cleanup runs on commit. Refuse the change if it would silently
  // discard a reservation's preference for a missing entrance or zone.
  prunePlacePreferences(draft);
  validateProject(draft);
  if (jsonEncode(event['groups']) != jsonEncode(draft['groups'])) {
    throw const FormatException(
      'Les attributions ne sont plus compatibles avec ce plan.',
    );
  }
  return draft;
}

extension _VariantTools on _HomeState {
  Future<void> resolveVariant(Json event) async {
    final match = await widget.store.activeVariant(
      event,
      jsonEncode(_variantFields(event)),
    );
    if (match == null) return;
    event['activeVariantId'] = match['id'];
    variantLabels[(event['id'] as String, match['id'] as String)] = (
      match['name'] as String,
      match['data'] as String,
    );
    variantStamp = null;
  }

  String? get variantLabel {
    final event = p!;
    final id = event['activeVariantId'];
    if (id is! String) return null;
    final entry = variantLabels[(event['id'] as String, id)];
    if (entry == null) return null;
    if (variantStamp != reviewStamp || variantStamp == null) {
      variantStamp = reviewStamp;
      activePlanLabel = entry.$2 == jsonEncode(_variantFields(event))
          ? entry.$1
          : '${entry.$1} · modifiée';
    }
    return activePlanLabel;
  }

  Widget variantCaption(String name) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Variante · $name',
      child: ConstrainedBox(
        key: const ValueKey('active-variant'),
        constraints: const BoxConstraints(maxWidth: 320),
        child: Text(
          'Variante · $name',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> manageVariants() async {
    if (p == null) return;
    final event = p!, id = event['id'] as String;
    try {
      while (mounted && p == event) {
        final entries = await widget.store.planVariants(id);
        if (!mounted || p != event) return;
        final action = await showDialog<(String, Json?)>(
          context: context,
          builder: (c) => KeyboardDialog(
            title: const Text('Variantes du plan'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Enregistrez plusieurs plans pour cet événement. Les réservations restent communes. Les variantes sont conservées sur ce PC uniquement.',
                    ),
                    const SizedBox(height: 12),
                    if (entries.isEmpty)
                      const Text('Aucune variante enregistrée.'),
                    for (final entry in entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          entry['id'] == event['activeVariantId']
                              ? Icons.check_circle
                              : Icons.layers_outlined,
                        ),
                        title: Text(entry['name']),
                        subtitle: Text(
                          entry['created']
                              .toString()
                              .replaceFirst('T', ' ')
                              .split('.')
                              .first,
                        ),
                        onTap: () => Navigator.pop(c, ('preview', entry)),
                        trailing: IconButton(
                          tooltip: 'Supprimer cette variante',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: planReadOnly
                              ? null
                              : () => Navigator.pop(c, ('remove', entry)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Fermer'),
              ),
              FilledButton.icon(
                onPressed: planReadOnly
                    ? null
                    : () => Navigator.pop(c, ('save', null)),
                icon: const Icon(Icons.add),
                label: const Text('Enregistrer le plan actuel'),
              ),
            ],
          ),
        );
        if (!mounted || p != event || action == null) return;
        if (action.$1 == 'save') {
          final name = await ask(
            'Enregistrer une variante',
            '',
            label: 'Nom de la variante',
          );
          if (!mounted || p != event || planReadOnly) return;
          if (name != null) {
            final saved = planVariant(event);
            await widget.store.addVariant(id, name, saved);
            final entry = (await widget.store.planVariants(id))
                .firstWhere((e) => e['name'] == name.trim());
            if (!mounted || p != event || planReadOnly) return;
            final key = entry['id'] as String;
            variantLabels[(id, key)] = (name.trim(), jsonEncode(saved));
            refreshMixed(() => event['activeVariantId'] = key);
            await persist();
          }
          continue;
        }
        final entry = action.$2!;
        if (action.$1 == 'remove') {
          if (await confirm(
                'Supprimer cette variante ?',
                '« ${entry["name"]} » sera supprimée. Le plan actuel et les réservations seront conservés.',
              ) &&
              mounted &&
              p == event &&
              !planReadOnly) {
            await widget.store.deleteVariant(id, entry['id']);
            variantLabels.remove((id, entry['id'] as String));
            if (mounted &&
                p == event &&
                event['activeVariantId'] == entry['id']) {
              refreshMixed(() => event.remove('activeVariantId'));
              await persist();
            }
          }
          continue;
        }
        final stored = await widget.store.readVariant(id, entry['id']);
        if (!mounted || p != event) return;
        final draft = planReadOnly
            ? _variantPreview(event, stored)
            : applyPlanVariant(event, stored);
        if (!await reviewLayout(draft, variantName: entry['name'])) continue;
        if (!mounted || p != event || planReadOnly) return;
        final key = entry['id'] as String;
        variantLabels[(id, key)] = (
          entry['name'] as String,
          jsonEncode(_variantFields(draft)),
        );
        draft['activeVariantId'] = key;
        variantStamp = null;
        change(() {
          event
            ..clear()
            ..addAll(draft);
          selected = null;
          selectedTables.clear();
          selectedObjects.clear();
          rotationMode = false;
          page = 0;
        }, reason: 'Avant changement de variante');
        toast('Variante appliquée. Les réservations ont été conservées.');
        return;
      }
    } catch (e) {
      if (mounted) toast('Variante indisponible. ${operationError(e)}');
    }
  }

  List<Widget> planViewActions() => [
    Tooltip(
      message: 'Variantes du plan',
      child: FilledButton.tonalIcon(
        key: const ValueKey('open-variants'),
        icon: const Icon(Icons.layers_outlined, size: 19),
        label: const Text('Variantes'),
        onPressed: manageVariants,
      ),
    ),
    const SizedBox(width: 8),
    FilledButton.tonalIcon(
      key: const ValueKey('open-3d'),
      onPressed: () {
        final snapshot = clone(p!);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RoomViewer(
              project: snapshot,
              conflicts: planReview().conflicts,
            ),
          ),
        );
      },
      icon: const Icon(Icons.view_in_ar_outlined, size: 19),
      label: const Text('Vue 3D'),
    ),
  ];

  void togglePlanFocus() {
    refreshMixed(() {
      focusPlan = !focusPlan;
      focusTools = false;
    });
  }

  Widget immersivePlan() {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (unsavedEvents.isNotEmpty) saveWarning(),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  plan(),
                  Positioned(
                    top: focusBarBottom ? null : 8,
                    bottom: focusBarBottom ? 8 : null,
                    left: 8,
                    right: 8,
                    child: Center(
                      child: Material(
                        elevation: 4,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(26),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (variantLabel case final name?)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: variantCaption(name),
                                ),
                              ...planViewActions(),
                              IconButton(
                                key: const ValueKey('plan-focus'),
                                tooltip:
                                    'Quitter le plein écran — Échap ou F11',
                                onPressed: togglePlanFocus,
                                icon: const Icon(Icons.fullscreen_exit),
                              ),
                              IconButton(
                                tooltip: 'Déplacer la barre',
                                icon: Icon(
                                  focusBarBottom
                                      ? Icons.vertical_align_top
                                      : Icons.vertical_align_bottom,
                                ),
                                onPressed: () => refreshMixed(
                                  () => focusBarBottom = !focusBarBottom,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Outils du plan',
                                isSelected: focusTools,
                                onPressed: () => refreshMixed(
                                  () => focusTools = !focusTools,
                                ),
                                icon: const Icon(Icons.build_outlined),
                              ),
                              IconButton(
                                tooltip: 'Déplacer la vue',
                                isSelected: panMode,
                                onPressed: toggleNavigationMode,
                                icon: const Icon(Icons.pan_tool_outlined),
                              ),
                              IconButton(
                                key: const ValueKey('plan-zoom-out'),
                                tooltip: 'Dézoomer',
                                onPressed: () => zoomPlan(.8),
                                icon: const Icon(Icons.remove),
                              ),
                              IconButton(
                                tooltip: 'Ajuster à la salle',
                                onPressed: resetPlanView,
                                icon: const Icon(Icons.fit_screen),
                              ),
                              IconButton(
                                key: const ValueKey('plan-zoom-in'),
                                tooltip: 'Zoomer',
                                onPressed: () => zoomPlan(1.25),
                                icon: const Icon(Icons.add),
                              ),
                              IconButton(
                                key: const ValueKey('plan-arrange-button'),
                                tooltip: planReadOnly
                                    ? 'Plan verrouillé'
                                    : 'Aménager la salle',
                                onPressed: planReadOnly || arranging
                                    ? null
                                    : planningHub,
                                icon: Icon(
                                  planReadOnly
                                      ? Icons.lock_outline
                                      : Icons.auto_awesome_outlined,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
