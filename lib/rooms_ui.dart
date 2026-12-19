part of 'main.dart';

extension _Rooms on _HomeState {
  Future<void> useRoom(Json template) async {
    if (planReadOnly) return;
    final original = clone(p!);
    bool stock = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Copier dans l’événement actuel'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 520,
                  child: RoomPreview(
                    option: roomOption(template, 'Mes salles'),
                  ),
                ),
                Text(
                  "L’événement « ${original['name']} » prendra ces dimensions. Ses éléments et ses réservations seront conservés. Les éléments permanents de la salle seront ajoutés sans doubler les éléments identiques.",
                ),
                if (rows(template, 'types').isNotEmpty)
                  CheckboxListTile(
                    value: stock,
                    onChanged: (v) => update(() => stock = v == true),
                    title: const Text(
                      'Ajouter le mobilier de la salle au stock',
                    ),
                    subtitle: const Text(
                      'Les modèles déjà présents gardent leurs quantités.',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Aperçu'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true || planReadOnly) return;
    try {
      final draft = applyRoomCopy(original, template, includeStock: stock);
      if (!await reviewLayout(draft) ||
          jsonEncode(p!) != jsonEncode(original)) {
        return;
      }
      change(() {
        p!.clear();
        p!.addAll(draft);
        page = 0;
        restorePlanView();
      });
    } catch (e) {
      if (mounted) toast(operationError(e));
    }
  }

  Future<void> openEmptyLibrary() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (c) => Scaffold(
          appBar: AppBar(title: const Text('Sallunio')),
          body: StatefulBuilder(
            builder: (c, rebuild) => libraryPage(rebuild: rebuild),
          ),
        ),
      ),
    );
  }

  Future<bool> storeRooms(List<Json> next, [StateSetter? rebuild]) async {
    try {
      await widget.store.saveLibrary(next);
      if (!mounted) return false;
      refreshMixed(() {});
      rebuild?.call(() {});
      return true;
    } catch (e) {
      if (mounted) toast('Salle non enregistrée. ${operationError(e)}');
      return false;
    }
  }

  Future<void> saveCurrentRoom() async {
    if (p == null) return;
    final origin = clone(p!);
    final features = rows(
      origin,
      'items',
    ).where((i) => permanentKinds.contains(i['kind'])).toList();
    final selected = features
        .where((i) => !isLayoutArea(i))
        .map((i) => i['id'] as String)
        .toSet();
    final models = rows(
      origin,
      'types',
    ).where((t) => t['source'] == 'Salle').toList();
    final current = widget.store.roomLibrary;
    Json? target;
    bool dimensions = true, permanent = true, stock = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Enregistrer dans Mes salles'),
          content: SizedBox(
            width: 510,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${origin['room']['name']} · ${origin['room']['width']} × ${origin['room']['height']} m",
                  ),
                  if (current.isNotEmpty) ...[
                    DropdownButtonFormField<Json>(
                      isExpanded: true,
                      initialValue: target,
                      decoration: const InputDecoration(
                        labelText: 'Destination',
                      ),
                      items: [
                        const DropdownMenuItem<Json>(
                          value: null,
                          child: Text('Créer une nouvelle salle'),
                        ),
                        for (final r in current)
                          DropdownMenuItem<Json>(
                            value: r,
                            child: Text(
                              "Mettre à jour · ${r['room']['name']} (${r['room']['width']} × ${r['room']['height']} m)",
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => update(() {
                        target = v;
                        dimensions = v == null;
                        permanent = v == null;
                        stock = v == null;
                      }),
                    ),
                    if (target != null) ...[
                      const Text(
                        'Seules les rubriques cochées seront remplacées. Les événements existants restent inchangés.',
                      ),
                      CheckboxListTile(
                        value: dimensions,
                        onChanged: (v) => update(() => dimensions = v == true),
                        title: const Text('Dimensions et contour'),
                      ),
                      CheckboxListTile(
                        value: permanent,
                        onChanged: (v) => update(() => permanent = v == true),
                        title: const Text('Éléments permanents'),
                      ),
                    ],
                  ],
                  if (permanent)
                    const Text(
                      'Cochez les éléments permanents à réutiliser. Les réservations restent dans cet événement.',
                    ),
                  if (permanent)
                    for (final i in features)
                      CheckboxListTile(
                        value: selected.contains(i['id']),
                        onChanged: (v) => update(() {
                          if (v == true) {
                            selected.add(i['id']);
                          } else {
                            selected.remove(i['id']);
                          }
                        }),
                        title: Text(
                          "${i['label']} · ${objectLabels[i['kind']]}",
                        ),
                      ),
                  if (models.isNotEmpty || target != null)
                    CheckboxListTile(
                      title: const Text('Inclure le mobilier de la salle'),
                      subtitle: Text(
                        models.isEmpty
                            ? 'Le stock de la fiche sera vidé.'
                            : models
                                  .map((t) => "${t['quantity']} × ${t['name']}")
                                  .join('\n'),
                      ),
                      value: stock,
                      onChanged: (v) => update(() => stock = v == true),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: target != null && !dimensions && !permanent && !stock
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true) return;
    try {
      final template = roomFromEvent(
        origin,
        previous: target,
        dimensions: dimensions,
        features: permanent,
        stock: stock,
        included: selected,
      );
      if (target != null) {
        final old = target!;
        if (dimensions) {
          template['room']['name'] = old['room']['name'];
          for (final k in ['alias', 'address']) {
            if (old['room'].containsKey(k)) {
              template['room'][k] = old['room'][k];
            } else {
              template['room'].remove(k);
            }
          }
        }
        final diff = <String>[
          if (dimensions)
            "Dimensions et contour · ${old['room']['width']} × ${old['room']['height']} → ${template['room']['width']} × ${template['room']['height']} m",
          if (permanent)
            "Éléments permanents · ${rows(old, 'items').length} → ${rows(template, 'items').length}",
          if (stock) ...[
            'Mobilier de la salle',
            for (final m in rows(template, 'types'))
              "${m['name']} · ${rows(old, 'types').where((o) => o['id'] == m['id']).firstOrNull?['quantity'] ?? 0} → ${m['quantity']}",
            for (final m in rows(old, 'types').where(
              (o) => !rows(template, 'types').any((t) => t['id'] == o['id']),
            ))
              "Retirer ${m['name']} · ${m['quantity']}",
          ],
        ];
        if (!await confirm(
              "Mettre à jour ${old['room']['name']} ?",
              diff.join('\n'),
            ) ||
            !mounted) {
          return;
        }
        final list = [...current]..[current.indexOf(old)] = template;
        if (await storeRooms(list) && mounted) {
          toast('Fiche de salle mise à jour.');
        }
        return;
      }
      final next = mergeRooms(current, [template]);
      if (next.length == current.length) {
        toast('Cette salle est déjà enregistrée.');
        return;
      }
      await storeRooms(next);
      if (mounted && widget.store.roomLibrary.length > current.length) {
        toast('Salle enregistrée dans Mes salles.');
      }
    } catch (e) {
      toast(operationError(e));
    }
  }

  Future<void> roomFile(Json? entry, StateSetter? rebuild) async {
    final save = entry != null;
    final initial =
        '${widget.store.directory}${Platform.pathSeparator}salle.sallunio.json';
    final title = save ? 'Exporter la salle' : 'Importer une salle';
    final path = await ask(
      title,
      initial,
      label: 'Chemin du fichier',
      browse: FileRequest(
        title: title,
        initialPath: initial,
        extension: 'sallunio.json',
        description: 'Salle Sallunio (*.sallunio.json)',
        save: save,
      ),
    );
    if (path == null || !mounted) return;
    try {
      if (save) {
        if (File(path).existsSync() &&
            !await confirm('Remplacer le fichier ?', path)) {
          return;
        }
        await writeTextSafely(path, encodeRoom(entry));
        if (mounted) toast('Salle exportée.');
      } else {
        final room = decodeRoom(await readImportFile(path));
        if (!mounted) return;
        final next = mergeRooms(widget.store.roomLibrary, [room]);
        if (next.length == widget.store.roomLibrary.length) {
          toast('Cette salle est déjà enregistrée.');
          return;
        }
        if (await confirm('Importer cette salle ?', roomSummary(next.last))) {
          await storeRooms(next, rebuild);
        }
      }
    } catch (e) {
      if (mounted) toast('$title impossible. ${operationError(e)}');
    }
  }

  String roomSummary(Json entry) => [
    "${entry['room']['name']} · ${entry['room']['width']} × ${entry['room']['height']} m",
    "${rows(entry, 'items').length} éléments permanents · ${rows(entry, 'types').length} modèles de mobilier",
    for (final m in rows(entry, 'types')) "${m['quantity']} × ${m['name']}",
  ].join('\n');

  Future<void> editRoomEntry(
    Json? original,
    StateSetter? rebuild, {
    bool duplicate = false,
  }) async {
    final base = original == null ? newProject('Salle') : clone(original);
    if (duplicate) base['room']['name'] = "${base['room']['name']} (copie)";
    final edited = await roomForm(
      base['room'],
      original == null ? 'Nouvelle salle' : 'Propriétés de la salle',
    );
    if (edited == null || !mounted) return;
    try {
      final entry = roomTemplate(
        base..['room'] = edited,
        included: rows(base, 'items').map((i) => i['id'] as String).toSet(),
        id: duplicate ? null : base['id'],
      );
      final list = [...widget.store.roomLibrary];
      if (base['preview'] is List &&
          original?['room']['width'] == edited['width'] &&
          original?['room']['height'] == edited['height'] &&
          original?['room']['polygon'] == edited['polygon']) {
        entry['preview'] = base['preview'];
      }
      if (original == null || duplicate) {
        list.add(entry);
      } else {
        list[list.indexOf(original)] = entry;
      }
      await storeRooms(list, rebuild);
    } catch (e) {
      toast(operationError(e));
    }
  }

  Widget libraryPage({StateSetter? rebuild}) => ListView(
    children: [
      heading(
        'Mes salles',
        'Chaque événement reçoit sa propre copie. Une modification ici ne change aucun événement existant.',
        [
          FilledButton.icon(
            onPressed: () => editRoomEntry(null, rebuild),
            icon: const Icon(Icons.add),
            label: const Text('Nouvelle salle'),
          ),
          if (p != null)
            TextButton(
              onPressed: saveCurrentRoom,
              child: const Text('Enregistrer la salle actuelle'),
            ),
          TextButton(
            onPressed: () => roomFile(null, rebuild),
            child: const Text('Importer une salle'),
          ),
        ],
      ),
      if (widget.store.roomLibrary.isEmpty)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Ajoutez une salle pour la retrouver à la création de vos prochains événements.',
          ),
        ),
      for (final entry in widget.store.roomLibrary)
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoomPreview(option: roomOption(entry, 'Mes salles')),
                Wrap(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text('Gérer le mobilier'),
                      onPressed: () => manageRoomStock(entry, rebuild),
                    ),
                    if (p != null)
                      TextButton(
                        onPressed: () => createEvent(template: entry),
                        child: const Text('Créer un événement ici'),
                      ),
                    if (p != null)
                      TextButton(
                        onPressed: planReadOnly ? null : () => useRoom(entry),
                        child: const Text('Copier dans l’événement actuel'),
                      ),
                    TextButton(
                      onPressed: () => editRoomEntry(entry, rebuild),
                      child: const Text('Modifier'),
                    ),
                    TextButton(
                      onPressed: () =>
                          editRoomEntry(entry, rebuild, duplicate: true),
                      child: const Text('Dupliquer'),
                    ),
                    TextButton(
                      onPressed: () => roomFile(entry, rebuild),
                      child: const Text('Exporter'),
                    ),
                    TextButton(
                      onPressed: () async {
                        if (await confirm(
                          'Retirer cette salle ?',
                          "${entry['room']['name']} sera retirée de la bibliothèque. Les événements existants sont conservés.",
                        )) {
                          await storeRooms(
                            [...widget.store.roomLibrary]..remove(entry),
                            rebuild,
                          );
                        }
                      },
                      child: const Text('Supprimer'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ],
  );
}
