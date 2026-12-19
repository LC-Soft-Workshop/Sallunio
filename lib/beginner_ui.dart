part of 'main.dart';

extension _BeginnerWorkspace on _HomeState {
  bool get needsAllocation => rows(p!, 'groups').any(
    (g) =>
        g['waiting'] != true &&
        (isStandBooking(g) || !freeSeating(p!)) &&
        reservationAssigned(g) < reservationRequested(g),
  );
  bool get splitGoals =>
      (p!['planningNeeds'] as List? ?? []).contains('audience') &&
      (p!['planningNeeds'] as List? ?? []).contains('tables');
  bool get suggestZones =>
      !planReadOnly &&
      p!['skipZoneGuide'] != true &&
      (p!['planningNeeds'] as List? ?? []).length > 1 &&
      !rows(p!, 'items').any(isLayoutArea);
  bool get wantsZones =>
      (p!['planningNeeds'] as List? ?? []).length > 1 ||
      rows(p!, 'items').any(isLayoutArea);
  bool get wantsAssignment =>
      !freeSeating(p!) || rows(p!, 'groups').any(isStandBooking);
  bool get documentsReady => exportedPlans[p!['id']] == reviewStamp?.hashCode;
  List<bool> get preparationProgress => [
    true,
    true,
    rows(p!, 'types').isNotEmpty,
    tables(p!).isNotEmpty,
    if (wantsZones)
      rows(p!, 'items').any(isLayoutArea) || p!['skipZoneGuide'] == true,
    tables(p!).isNotEmpty && !tables(p!).any((t) => tableOutsideRoom(p!, t)),
    rows(p!, 'groups').isNotEmpty,
    if (wantsAssignment) rows(p!, 'groups').isNotEmpty && !needsAllocation,
    tables(p!).isNotEmpty && planReview().alerts.isEmpty,
    documentsReady,
  ];
  String get nextPreparationStep {
    if (eventReadOnly) return 'Consulter le plan et les réservations';
    if (!planReadOnly && rows(p!, 'types').isEmpty) {
      return 'Déclarer le mobilier disponible';
    }
    if (suggestZones) return 'Organiser les usages par zone (facultatif)';
    if (!planReadOnly && tables(p!).isEmpty) {
      return wantsZones && rows(p!, 'items').any(isLayoutArea)
          ? 'Choisir les objectifs des zones'
          : 'Préparer le mobilier pour votre objectif';
    }
    if (!planReadOnly && tables(p!).any((t) => unplacedTable(p!, t))) {
      return 'Vérifier le mobilier hors salle';
    }
    if (rows(p!, 'groups').isEmpty) return 'Ajouter les réservations';
    if (needsAllocation) return 'Attribuer $bookingLabel';
    if (planReview().alerts.isNotEmpty) {
      return 'Examiner les contrôles avant l’export';
    }
    return documentsReady ? 'Documents exportés' : 'Préparer les documents PDF';
  }

  Widget preparationSuggestion() {
    final steps = preparationProgress;
    final done = steps.where((v) => v).length;
    return Padding(
      key: const ValueKey('preparation-suggestion'),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          TextButton.icon(
            key: const ValueKey('guide-progress'),
            onPressed: beginnerGuide,
            icon: Icon(
              done == steps.length ? Icons.task_alt : Icons.checklist_rounded,
              size: 19,
            ),
            label: Text('Guide · $done/${steps.length}'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              nextPreparationStep,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (suggestZones && rows(p!, 'types').isNotEmpty)
            TextButton(
              onPressed: () => change(() => p!['skipZoneGuide'] = true),
              child: const Text('Sans zone'),
            ),
          if (MediaQuery.sizeOf(context).width < 900)
            IconButton(
              onPressed: followPreparationStep,
              tooltip: 'Voir cette étape',
              icon: const Icon(Icons.arrow_forward),
            )
          else
            TextButton(
              onPressed: followPreparationStep,
              child: const Text('Voir cette étape'),
            ),
          IconButton(
            tooltip: 'Masquer les suggestions',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () async {
              await widget.store.saveGuidance(false);
              if (mounted) refreshMixed(() {});
            },
          ),
        ],
      ),
    );
  }

  void followPreparationStep() {
    if (eventReadOnly) {
      beginnerGuide();
      return;
    }
    if (!planReadOnly && rows(p!, 'types').isEmpty) {
      refreshMixed(() => page = 1);
      return;
    }
    if (suggestZones) {
      addObject('zone');
      return;
    }
    if (!planReadOnly && tables(p!).isEmpty) {
      if (rows(p!, 'items').any(isLayoutArea)) {
        goalPlanner();
      } else {
        planningHub();
      }
      return;
    }
    if (!planReadOnly && tables(p!).any((t) => unplacedTable(p!, t))) {
      refreshMixed(() => page = 3);
      return;
    }
    if (rows(p!, 'groups').isEmpty || needsAllocation) {
      refreshMixed(() => page = 2);
      return;
    }
    if (planReview().alerts.isNotEmpty) {
      refreshMixed(() => page = 3);
      return;
    }
    fileAction('Export PDF');
  }

  String mobilityPreview(Json draft) {
    final pending = pendingMobility(draft);
    final changed = rows(draft, 'groups')
        .where((g) {
          final old = rows(
            p!,
            'groups',
          ).where((v) => v['id'] == g['id']).firstOrNull;
          return old != null &&
              jsonEncode(old['alloc']) != jsonEncode(g['alloc']);
        })
        .map((g) => g['name'])
        .join(', ');
    return [
      if (changed.isNotEmpty)
        'Attributions proposées pour la mobilité — $changed.',
      if (pending > 0)
        '$pending personne(s) à mobilité réduite restent à placer.',
      'Vérifiez les dégagements dans Contrôles avant de valider.',
    ].join(' ');
  }

  String capacityReport(Json draft) {
    final stats = workspaceStats(draft);
    final goal = stats['target'];
    final seats = stats['capacity'];
    return '$seats places utilisables${goal == null ? '' : ' pour $goal personnes'}${goal != null && seats < goal ? ' · Il manque ${goal - seats} places' : ''}';
  }

  Future<bool> reviewLayout(
    Json draft, {
    List<Json> reports = const [],
    String? correction,
    String? variantName,
    Json? comparisonSource,
  }) async {
    if (arranging) refreshMixed(() => arranging = false);
    final outside = tables(draft)
        .where((t) => tableOutsideRoom(draft, t))
        .length;
    String describe(Json r) {
      String format(dynamic n) =>
          r['unit'] == 'm' ? (number(n) / 100).toStringAsFixed(2) : '$n';
      final target = r['maximum'] == true
          ? ' (meilleur essai)'
          : ' / ${format(r['target'])}';
      return "${r['label']} · ${format(r['actual'])}$target ${r['unit']} · ${r['pieces']} éléments placés · ${r['returned']} remis en stock · ${r['unused']} ajouts non placés";
    }

    final report = capacityReport(draft);
    var recheck = false;
    final findings = preparationFindings(draft);
    final original = jsonEncode(p!);
    final apply = await showDialog<bool>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: Text(
          variantName != null
              ? 'Variante · $variantName'
              : correction == null
              ? 'Aperçu de la disposition'
              : 'Correction proposée',
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (variantName != null && !planReadOnly)
                  const Text(
                    'Les réservations et les attributions actuelles sont conservées. Vérifiez les contrôles avant de remplacer le plan.',
                  ),
                SizedBox(
                  height: 240,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: FurnitureProposalPainter(draft, findings),
                  ),
                ),
                if (correction != null)
                  Text(correction, style: Theme.of(c).textTheme.titleMedium),
                Text(
                  '${tables(draft).length - outside} éléments dans la salle · $outside hors salle',
                ),
                for (final r in reports) Text(describe(r)),
                Text(report),
                if (eventHasPmr(draft)) Text(mobilityPreview(draft)),
                if (tables(draft)
                    .any((t) => furnitureUse(t) == furnitureUses[1]))
                  Text(standSummaryLabel(draft)),
                _ReviewChecks(findings),
              ],
            ),
          ),
        ),
        actions: [
          if (comparisonSource != null)
            TextButton(
              onPressed: () async {
                final selected = await _comparePlans(
                  c,
                  draft,
                  comparisonSource,
                );
                if (!c.mounted ||
                    selected == null ||
                    identical(selected, draft)) {
                  return;
                }
                draft
                  ..clear()
                  ..addAll(selected);
                Navigator.pop(c, false);
                recheck = true;
              },
              child: const Text('Comparer'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          if (!planReadOnly)
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Appliquer'),
            ),
        ],
      ),
    );
    if (recheck && mounted && jsonEncode(p!) == original && !planReadOnly) {
      return reviewLayout(draft, comparisonSource: comparisonSource);
    }
    return mounted &&
        apply == true &&
        !planReadOnly &&
        jsonEncode(p!) == original;
  }

  Future<bool> editPreparationGoal() async {
    if (planReadOnly) return false;
    final goal = p!['preparationGoal'] as Map? ?? {};
    final modes = eventBookingModes(p!);
    final metres = p!['standUnit'] == 'Mètres linéaires';
    final values = await form(
      'Objectif de préparation',
      {
        '_preparationPeople':
            (splitGoals ? null : p!['attendanceTarget']) ?? goal['people'] ?? 0,
        if (splitGoals) '_preparationAudience': goal['audience'] ?? 0,
        '_preparationStands': goal['stands'] ?? 0,
        '_preparationMetres': goal['metres'] ?? 0,
      },
      {
        if (modes.contains(assignmentModes.first))
          '_preparationPeople': splitGoals
              ? 'Places à table'
              : 'Personnes à accueillir (0 : aucune place supplémentaire)',
        if (splitGoals) '_preparationAudience': 'Places devant la scène',
        if (modes.contains(assignmentModes[1]))
          metres ? '_preparationMetres' : '_preparationStands': metres
              ? 'Mètres linéaires à préparer'
              : 'Stands à préparer (une table par stand au départ)',
      },
      integer: {
        if (splitGoals) '_preparationAudience',
        '_preparationPeople',
        '_preparationStands',
      },
      numeric: {'_preparationMetres'},
    );
    if (values == null || !mounted || planReadOnly) return false;
    change(() {
      if (!splitGoals && modes.contains(assignmentModes.first)) {
        p!['attendanceTarget'] = values['_preparationPeople'];
      }
      p!.remove('layoutGoal');
      p!['preparationGoal'] = {
        if (modes.contains(assignmentModes.first))
          'people': values['_preparationPeople'],
        if (splitGoals) 'audience': values['_preparationAudience'],
        if (modes.contains(assignmentModes[1]))
          metres ? 'metres' : 'stands':
              values[metres ? '_preparationMetres' : '_preparationStands'],
      };
    });
    return true;
  }

  Future<void> prepareFurniture({bool maximum = false}) async {
    if (planReadOnly || arranging || p == null) {
      toast('Déverrouillez le plan pour préparer le mobilier.');
      return;
    }
    if (preparingFurniture) return;
    refreshMixed(() => preparingFurniture = true);
    try {
      final original = clone(p!);
      var proposal = await proposeFurnitureInBackground(original);
      var lotoDirection = lotoChoice(original);
      Json trialSource() => {
        ...original,
        if (lotoStage(original) != null) 'lotoDirection': lotoDirection,
      };
      final models = rows(original, 'types');
      final needs = (original['planningNeeds'] as List? ?? []).toSet();
      final split = needs.contains('audience') && needs.contains('tables');
      int? trialGoal;
      String describe(Map<String, int> mix) {
        final parts = <String>[];
        var seats = 0, pieces = 0;
        for (final t in models) {
          final id = t['id'], n = mix[id] ?? 0;
          if (n == 0 || t['usage'] == furnitureUses[1]) continue;
          parts.add("$n × ${t['name']}");
          seats += (n * proposal.values[id]!).round();
          pieces += n;
        }
        return "$pieces élément(s) · +$seats places\n${parts.join(' · ')}";
      }

      if (!mounted || p?['id'] != original['id']) return;
      if (proposal.available.isEmpty && tables(original).isNotEmpty) {
        await arrangeWithOptions();
        return;
      }
      bool limitGoal = true;
      var hasGoal =
          number(original['attendanceTarget']) > 0 ||
          (original['preparationGoal'] as Map? ?? {}).values.any(
            (v) => number(v) > 0,
          );
      final counts = {
        for (final e in proposal.quantities.entries)
          e.key: TextEditingController(text: '${e.value}'),
      };
      void choose(Map<String, int> mix) {
        for (final e in counts.entries) {
          e.value.text = '${mix[e.key] ?? 0}';
        }
      }

      if (!hasGoal || maximum) {
        limitGoal = false;
        choose(proposal.available);
      }
      Json? preview;
      Map<String, int> trialCounts = {};
      var checks = <PreparationFinding>[];
      String? error;
      bool busy = false;
      final route = DialogRoute<Json>(
        context: context,
        barrierDismissible: false,
        builder: (c) => StatefulBuilder(
          builder: (c, update) => PopScope(
            canPop: !busy,
            child: KeyboardDialog(
              title: Text(
                preview == null
                    ? 'Proposition de mobilier'
                    : 'Vérifier la proposition',
              ),
              content: SizedBox(
                width: 580,
                height: wizardPageHeight,
                child: SingleChildScrollView(
                  key: ValueKey(preview == null),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'La proposition utilise le stock autorisé. Aucun mobilier ni réservation existant ne sera supprimé. Les meubles non fixés pourront être redisposés ; vous pourrez modifier le plan ou annuler ensuite.',
                      ),
                      if (rows(original, 'items').any(isLayoutArea))
                        const Text(
                          'Les zones aménageables et leur mobilier sont conservés. Cette proposition utilise l’espace restant hors de ces zones.',
                        ),
                      if (preview == null) ...[
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.pop(c, <String, dynamic>{
                                      '_editGoal': true,
                                    }),
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Modifier l’objectif'),
                            ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => Navigator.pop(c, <String, dynamic>{
                                      '_inventory': true,
                                    }),
                              child: const Text('Revoir le stock'),
                            ),
                          ],
                        ),
                        if (lotoStage(original) != null)
                          lotoDirectionPicker(
                            original,
                            lotoDirection,
                            (v) => update(() => lotoDirection = v),
                          ),
                        if (models.any(
                          (t) =>
                              counts.containsKey(t['id']) &&
                              t['usage'] != furnitureUses[1],
                        ))
                          TextButton.icon(
                            icon: const Icon(Icons.calculate_outlined),
                            label: Text(
                              "Simuler un objectif · ${trialGoal ?? (split ? (original['preparationGoal'] as Map? ?? {})['people'] : original['attendanceTarget']) ?? '—'} personnes",
                            ),
                            onPressed: busy
                                ? null
                                : () async {
                                    final text = await ask(
                                      'Objectif temporaire',
                                      trialGoal?.toString() ?? '',
                                      label: split
                                          ? 'Personnes à table'
                                          : 'Personnes à accueillir',
                                    );
                                    if (!c.mounted || text == null) return;
                                    final goal = int.tryParse(text.trim());
                                    if (goal == null ||
                                        goal < 1 ||
                                        goal > 100000) {
                                      update(
                                        () => error = 'Saisissez un nombre de 1 à 100 000.',
                                      );
                                      return;
                                    }
                                    update(() {
                                      busy = true;
                                      error = null;
                                    });
                                    try {
                                      final trial = clone(original);
                                      if (split) {
                                        trial['preparationGoal'] = {
                                          ...?trial['preparationGoal'] as Json?,
                                          'people': goal,
                                        };
                                      } else {
                                        trial['attendanceTarget'] = goal;
                                      }
                                      final next =
                                          await proposeFurnitureInBackground(
                                            trial,
                                          );
                                      if (c.mounted) {
                                        update(() {
                                          trialGoal = goal;
                                          proposal = next;
                                          limitGoal = true;
                                          hasGoal = true;
                                          choose(next.quantities);
                                        });
                                      }
                                    } catch (_) {
                                      if (c.mounted) {
                                        update(
                                          () => error = 'Calcul impossible. Vérifiez le stock.',
                                        );
                                      }
                                    } finally {
                                      if (c.mounted) {
                                        update(() => busy = false);
                                      }
                                    }
                                  },
                          ),
                        if (hasGoal && counts.isNotEmpty)
                          CheckboxListTile(
                            value: limitGoal,
                            title: const Text(
                              'Limiter les ajouts à mon objectif',
                            ),
                            subtitle: const Text(
                              'Décochez pour essayer tout le stock autorisé des modèles proposés. Les quantités restent modifiables.',
                            ),
                            onChanged: busy
                                ? null
                                : (v) => update(() {
                                    limitGoal = v == true;
                                    for (final entry in counts.entries) {
                                      entry.value.text =
                                          '${limitGoal ? proposal.quantities[entry.key] : proposal.available[entry.key]}';
                                    }
                                    error = null;
                                  }),
                          ),
                        if (limitGoal && proposal.alternative != null) ...[
                          const Text(
                            'Choisissez une combinaison. La place en salle sera vérifiée à l’étape suivante.',
                          ),
                          for (final mix in [
                            proposal.quantities,
                            proposal.alternative!,
                          ])
                            ListTile(
                              leading: Icon(
                                counts.entries.every(
                                      (e) => e.value.text == '${mix[e.key]}',
                                    )
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                              ),
                              title: Text(
                                mix == proposal.quantities
                                    ? 'Proposition 1'
                                    : 'Proposition 2',
                              ),
                              subtitle: Text(describe(mix)),
                              onTap: busy
                                  ? null
                                  : () => update(() {
                                      choose(mix);
                                      error = null;
                                    }),
                            ),
                        ],
                        for (final type in rows(
                          original,
                          'types',
                        ).where((t) => counts.containsKey(t['id'])))
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: TextField(
                              controller: counts[type['id']],
                              enabled: !busy,
                              onChanged: (_) => update(() {}),
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                suffixIcon:
                                    type['shape'] == 'rectangle' &&
                                        type['usage'] != furnitureUses[1] &&
                                        (type['sides'] ?? 'Longs côtés') ==
                                            'Longs côtés'
                                    ? IconButton(
                                        tooltip: 'Simuler ce modèle seul',
                                        icon: const Icon(Icons.grid_view),
                                        onPressed: () => showDialog<void>(
                                          context: c,
                                          builder: (_) => _TableTrial(
                                            trialSource(),
                                            type,
                                            proposal.available[type['id']]!,
                                            proposal.values[type['id']]!
                                                .round(),
                                          ),
                                        ),
                                      )
                                    : null,
                                labelText:
                                    '${type['name']} — quantité à ajouter',
                                helperText:
                                    '${proposal.available[type['id']]} disponible(s) · ${proposal.values[type['id']]} ${type['usage'] == furnitureUses[1] ? (original['standUnit'] == 'Mètres linéaires' ? 'm' : 'stand') : 'place(s)'} par élément',
                              ),
                            ),
                          ),
                        if (counts.isEmpty)
                          const Text(
                            'Aucun modèle compatible disponible. Déclarez le mobilier et sa quantité autorisée dans Mobilier.',
                          ),
                        for (final e in proposal.remaining.entries.where(
                          (e) => e.value > 0,
                        ))
                          Text(
                            'Stock insuffisant : ${e.value.toStringAsFixed(e.key == 'metres' ? 2 : 0)} ${e.key == 'audience'
                                ? 'places devant la scène'
                                : e.key == 'people'
                                ? 'places'
                                : e.key == 'stands'
                                ? 'tables de stand'
                                : 'mètres linéaires'} restent à couvrir.',
                          ),
                        if (limitGoal &&
                            proposal.quantities.values.every((v) => v == 0))
                          const Text(
                            'Aucune quantité supplémentaire calculée. Renseignez l’objectif dans l’événement ou indiquez ici les quantités souhaitées.',
                          ),
                      ] else ...[
                        SizedBox(
                          height: 240,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: FurnitureProposalPainter(preview!, checks),
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.compare_outlined),
                          label: const Text('Comparer les dispositions'),
                          onPressed: () async {
                            final selected = await _comparePlans(
                              c,
                              preview!,
                              trialSource(),
                              goal: trialGoal,
                              options: {
                                'counts': trialCounts,
                                'quantities': proposal.quantities,
                                'alternative': proposal.alternative,
                                'available': proposal.available,
                              },
                            );
                            if (c.mounted && selected != null) {
                              update(() {
                                preview = selected;
                                checks = preparationFindings(selected);
                              });
                            }
                          },
                        ),
                        Text(
                          capacityReport({
                            ...preview!,
                            if (!split && trialGoal != null)
                              'attendanceTarget': trialGoal,
                          }),
                        ),
                        for (final model in models.where(
                          (model) =>
                              tables(preview!)
                                  .any((t) => t['type'] == model['id']),
                        ))
                          Text(
                            "${model['name']} · ${tables(preview!).where((t) => t['type'] == model['id'] && !tableOutsideRoom(preview!, t)).length} dans la salle au total",
                          ),
                        Text(
                          '${tables(preview!).length} éléments de mobilier au total, dont ${tables(preview!).where((t) => tableOutsideRoom(preview!, t)).length} hors salle.',
                        ),
                        Text(
                          '${(preview!['preparationNotAdded'] as int? ?? 0)} élément(s) demandé(s) non ajouté(s), faute d’emplacement compatible.',
                        ),
                        _ReviewChecks(checks),
                        if (eventHasPmr(preview!))
                          Text(mobilityPreview(preview!)),
                        const Text(
                          'Les dégagements et les dimensions peuvent limiter la capacité réelle. L’aperçu n’ajoute aucune réservation.',
                        ),
                      ],
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(c).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(c),
                  child: const Text('Annuler'),
                ),
                if (preview != null)
                  TextButton(
                    onPressed: busy ? null : () => update(() => preview = null),
                    child: const Text('Modifier les quantités'),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(204, 40),
                  ),
                  onPressed: busy || counts.isEmpty
                      ? null
                      : () async {
                          if (preview != null) {
                            Navigator.pop(c, preview);
                            return;
                          }
                          final selectedCounts = <String, int>{};
                          var requested = 0;
                          for (final type in rows(
                            original,
                            'types',
                          ).where((t) => counts.containsKey(t['id']))) {
                            final n = int.tryParse(
                              counts[type['id']]!.text.trim(),
                            );
                            if (n == null ||
                                n < 0 ||
                                n > proposal.available[type['id']]!) {
                              update(
                                () => error =
                                    'Quantité attendue entre 0 et ${proposal.available[type['id']]} pour ${type['name']}.',
                              );
                              return;
                            }
                            selectedCounts[type['id'] as String] = n;
                            requested += n;
                          }
                          if (requested == 0) {
                            update(
                              () => error =
                                  'Choisissez au moins un élément à ajouter.',
                            );
                            return;
                          }
                          update(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            final result = await _placementDialog(
                              c,
                              'Simulation en cours…',
                              'proposal',
                              trialSource(),
                              args: {'counts': selectedCounts},
                              runner: widget.arrangementRunner == null
                                  ? null
                                  : (source) => widget.arrangementRunner!(
                                      buildFurnitureDraft(
                                        source,
                                        selectedCounts,
                                      ),
                                    ),
                            );
                            if (result == null) return;
                            if (c.mounted) {
                              update(() {
                                preview = result;
                                trialCounts = selectedCounts;
                                checks = preparationFindings(result);
                              });
                            }
                          } catch (_) {
                            if (c.mounted) {
                              update(
                                () => error = 'La proposition n’a pas pu être calculée. Le plan actuel est conservé.',
                              );
                            }
                          } finally {
                            if (c.mounted) update(() => busy = false);
                          }
                        },
                  child: Text(
                    preview == null ? 'Calculer la proposition' : 'Appliquer',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final accepted = await Navigator.of(context).push(route);
      await route.completed;
      for (final controller in counts.values) {
        controller.dispose();
      }
      if (accepted?['_inventory'] == true) {
        if (mounted) refreshMixed(() => page = 1);
        return;
      }
      if (accepted?['_editGoal'] == true) {
        preparingFurniture = false;
        if (mounted && await editPreparationGoal()) {
          await prepareFurniture(maximum: maximum);
        }
        return;
      }
      if (accepted == null ||
          !mounted ||
          p!['id'] != original['id'] ||
          planReadOnly) {
        return;
      }
      if (jsonEncode(p!) != jsonEncode(original)) {
        toast(
          'L’événement a changé. Relancez la proposition pour conserver vos dernières modifications.',
        );
        return;
      }
      accepted.remove('preparationNotAdded');
      accepted.remove('preparationSkipArrangement');
      change(() {
        p!.clear();
        p!.addAll(accepted);
      }, reason: 'Avant disposition automatique');
      toast(
        'Proposition appliquée. Le plan reste modifiable ; retour arrière pour annuler.',
        details: arrangementDetails,
      );
    } catch (_) {
      if (mounted) {
        toast('La proposition est indisponible. Le plan actuel est conservé.');
      }
    } finally {
      if (mounted) {
        refreshMixed(() => preparingFurniture = false);
      } else {
        preparingFurniture = false;
      }
    }
  }
}

class FurnitureProposalPainter extends CustomPainter {
  FurnitureProposalPainter(
    this.project, [
    List<PreparationFinding> findings = const [],
  ]) : conflicts = {
         for (final f in findings)
           if (!f.ignored && !f.canIgnore) ...f.itemIds,
       };
  final Set<String> conflicts;
  final Json project;
  @override
  void paint(Canvas canvas, Size size) {
    final items = planPaintOrder(project);
    var left = 0.0,
        top = 0.0,
        right = number(project['room']['width']),
        bottom = number(project['room']['height']);
    for (final item in items) {
      for (final point in furnitureCorners(item)) {
        left = min(left, point.x);
        top = min(top, point.y);
        right = max(right, point.x);
        bottom = max(bottom, point.y);
      }
    }
    final scale = min(
      (size.width - 16) / max(1, right - left),
      (size.height - 16) / max(1, bottom - top),
    );
    canvas.save();
    canvas.translate(
      (size.width - (right - left) * scale) / 2 - left * scale,
      (size.height - (bottom - top) * scale) / 2 - top * scale,
    );
    canvas.scale(scale);
    final room = Rect.fromLTWH(
      0,
      0,
      number(project['room']['width']),
      number(project['room']['height']),
    );
    canvas.drawRect(room, Paint()..color = const Color(0xfff1f7f5));
    canvas.drawRect(
      room,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / scale
        ..color = const Color(0xff42655c),
    );
    for (final item in items) {
      final corners = furnitureCorners(item);
      final path = Path()
        ..addPolygon(corners.map((p) => Offset(p.x, p.y)).toList(), true);
      final furniture = isSeatingFurniture(item);
      final outside = furniture && tableOutsideRoom(project, item);
      final color = outside || conflicts.contains(item['id'])
          ? const Color(0xffb3261e)
          : furniture
          ? const Color(0xff31766a)
          : const Color(0xff688aa0);
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: furniture ? 0.35 : 0.15),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale
          ..color = color,
      );
      if (scale > 16) {
        final text = TextPainter(
          text: TextSpan(
            text: '${item['label'] ?? ''}',
            style: TextStyle(
              color: const Color(0xff142e28),
              fontSize: 9 / scale,
              fontFamily: 'Roboto',
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: max(1, number(item['w'])));
        text.paint(
          canvas,
          Offset(
            number(item['x']),
            number(item['y']) + number(item['h']) / 2 - text.height / 2,
          ),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FurnitureProposalPainter oldDelegate) =>
      oldDelegate.project != project;
}
