part of 'main.dart';

extension _RoomStockTools on _HomeState {
  Future<void> manageRoomStock(Json room, StateSetter? rebuild) async {
    final draft = clone(room);
    final stock = rows(draft, 'types');
    final scope = newProject('Mobilier de salle')..addAll(draft);
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          Future<void> edit([Json? model]) async {
            final result = await furnitureModelForm(
              scope,
              model,
              library: true,
            );
            if (!c.mounted || result == null) return;
            update(() {
              if (model == null) {
                stock.add(result);
              } else {
                stock[stock.indexOf(model)] = result;
              }
            });
          }

          return KeyboardDialog(
            title: Text("Mobilier · ${room['room']['name']}"),
            content: SizedBox(
              width: 600,
              height: 390,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Indiquez le stock appartenant à la salle. Les événements existants gardent leurs propres quantités.',
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter du mobilier'),
                    onPressed: () => edit(),
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: [
                        if (stock.isEmpty)
                          const Text(
                            'Aucun mobilier enregistré pour cette salle.',
                          ),
                        for (final m in stock)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text("${m['quantity']} × ${m['name']}"),
                            subtitle: Text(
                              "${m['shape']} · ${m['w']} × ${m['h']} m${['rectangle', 'cercle', 'carré'].contains(m['shape']) && m['usage'] != 'Service' ? ' · ${m["capacity"]} places' : ''}",
                            ),
                            onTap: () => edit(m),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Modifier le modèle',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => edit(m),
                                ),
                                IconButton(
                                  tooltip: 'Retirer du stock de la salle',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    if (await confirm(
                                          'Retirer ce modèle ?',
                                          "${m['name']} sera retiré de la fiche de salle. Les événements existants ne changeront pas.",
                                        ) &&
                                        c.mounted) {
                                      update(() => stock.remove(m));
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                      ],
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
                child: const Text('Enregistrer le stock'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || accepted != true) return;
    final list = [...widget.store.roomLibrary];
    final i = list.indexOf(room);
    if (i < 0) {
      toast('La fiche a changé. Rouvrez la salle.');
      return;
    }
    list[i] = draft;
    await storeRooms(list, rebuild);
  }

  Future<void> refreshRoomInventory() async {
    if (planReadOnly || p == null) return;
    final original = clone(p!);
    final rooms = widget.store.roomLibrary;
    Json? source = rooms
        .where((r) => r['id'] == original['roomLibraryId'])
        .firstOrNull;
    source ??= await showDialog<Json>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('Depuis quelle salle ?'),
        content: SizedBox(
          width: 470,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final r in rooms)
                ListTile(
                  leading: const Icon(Icons.meeting_room_outlined),
                  title: Text(r['room']['name']),
                  subtitle: Text(
                    "${r['room']['width']} × ${r['room']['height']} m · ${rows(r, 'types').length} modèles",
                  ),
                  onTap: () => Navigator.pop(c, r),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    try {
      final result = RoomInventoryUpdate(original, source);
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => KeyboardDialog(
          title: Text("Actualiser depuis ${source!['room']['name']}"),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Seul le stock de cet événement sera actualisé. Le plan et les réservations resteront en place.',
                  ),
                  const SizedBox(height: 12),
                  if (result.changes.isEmpty)
                    const Text('Aucune modification à appliquer.'),
                  for (final line in result.changes) Text('• $line'),
                  if (result.warnings.isNotEmpty) ...[
                    const Divider(),
                    Text(
                      'À vérifier',
                      style: Theme.of(c).textTheme.titleMedium,
                    ),
                    for (final line in result.warnings) Text('⚠ $line'),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(result.changes.isEmpty ? 'Fermer' : 'Annuler'),
            ),
            if (result.changes.isNotEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Appliquer'),
              ),
          ],
        ),
      );
      if (!mounted || accepted != true || planReadOnly) return;
      if (jsonEncode(p!) != jsonEncode(original)) {
        toast('L’événement a changé. Relancez l’actualisation.');
        return;
      }
      change(() {
        p!['types'] = result.draft['types'];
        p!['roomLibraryId'] = result.draft['roomLibraryId'];
      }, reason: 'Avant actualisation du mobilier');
      toast('Stock actualisé. Le plan est conservé.');
    } catch (e) {
      if (mounted) toast(operationError(e));
    }
  }
}
