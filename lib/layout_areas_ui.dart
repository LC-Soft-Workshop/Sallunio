part of 'main.dart';

List<Json> movableLayoutItems(Json project, String scope) =>
    tables(project)
        .where(
          (t) =>
              t['fixed'] != true &&
              (t['kind'] == 'other' || furnitureUse(t) != 'Service') &&
              layoutInScope(project, scope, t),
        )
        .toList();

extension _LayoutAreaEditors on _HomeState {
  String supportChoiceLabel(String value) => switch (value) {
    'Mur gauche' => 'Gauche',
    'Mur droit' => 'Droite',
    'Mur haut' => 'Haut',
    'Mur bas' => 'Bas',
    'Gauche + droit' => 'Gauche + droite',
    'Tous les murs' => 'Toutes les limites',
    _ => value,
  };

  Widget layoutSelectionControls(
    String areaId,
    Set<String> selectedModels,
    void Function(String, Set<String>) changed, {
    bool expanded = false,
  }) {
    final areas = rows(p!, 'items').where(isLayoutArea).toList();
    final area = areas.where((i) => i['id'] == areaId).firstOrNull;
    final inventory = {for (final t in rows(p!, 'types')) t['id']: t['name']};
    final grouped = <String, List<Json>>{};
    final movable = movableLayoutItems(p!, areaId);
    for (final item in movable) {
      (grouped[layoutModelKey(item)] ??= []).add(item);
    }
    final relevant = movable.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '1. Où disposer le mobilier ?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(
          '${areaId == layoutOutside ? 'Hors zones d’aménagement' : area?['label'] ?? 'Toute la salle'} · $relevant élément(s) dans ce périmètre',
        ),
        DropdownButtonFormField<String>(
          key: ValueKey('layout-area-$areaId'),
          initialValue: areaId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Zone à aménager'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Toute la salle')),
            if (areas.isNotEmpty)
              const DropdownMenuItem(
                value: layoutOutside,
                child: Text('Hors zones d’aménagement'),
              ),
            for (final a in areas)
              DropdownMenuItem(
                value: a['id'] as String,
                child: Text(a['label'] as String),
              ),
          ],
          onChanged: (id) {
            final saved =
                layoutSavedSettings(p!, {'area': id})['models'] as List?;
            changed(
              id!,
              saved?.cast<String>().toSet() ??
                movableLayoutItems(p!, id)
                      .where((t) => t['kind'] != 'other')
                      .map(layoutModelKey)
                      .toSet(),
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          areaId == ''
              ? 'Toute la salle : les modèles cochés sont redisposés en préservant les zones aménagées pour d’autres modèles. Les zones d’exclusion sont évitées.'
              : areaId == layoutOutside
              ? 'Les zones d’aménagement et leur mobilier sont préservés. Seul le mobilier extérieur est disposé dans l’espace restant.'
              : 'Seul le mobilier dont le centre est dans cette zone est disposé. Ajoutez-le directement dans la zone ou glissez-le dedans. La zone doit être rectangulaire et non pivotée.',
        ),
        ExpansionTile(
          key: const ValueKey('layout-selection'),
          initiallyExpanded: expanded,
          title: const Text('Zone et mobilier à disposer'),
          subtitle: Text(
            '2. Choisir le mobilier · ${movable.where((t) => selectedModels.contains(layoutModelKey(t))).length} élément(s) sélectionné(s)',
          ),
          children: [
            for (final entry in grouped.entries)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${inventory[entry.key] ?? furnitureTooltip(p!, entry.value.first).split('\n').first}',
                ),
                subtitle: Text(
                  '${entry.value.where((t) => layoutInScope(p!, areaId, t)).length} dans le périmètre${entry.value.first['kind'] == 'other' ? ' · sans place ni réservation' : ''}',
                ),
                value: selectedModels.contains(entry.key),
                onChanged: (yes) {
                  final next = {...selectedModels};
                  if (yes == true) {
                    next.add(entry.key);
                  } else {
                    next.remove(entry.key);
                  }
                  changed(areaId, next);
                },
              ),
            if (grouped.isNotEmpty)
              TextButton(
                onPressed: () => changed(areaId, grouped.keys.toSet()),
                child: const Text('Tout sélectionner'),
              ),
            const Text(
              'Les éléments fixés et les tables de service restent en place.',
            ),
            if (movable.any((t) => t['kind'] == 'other'))
              const Text(
                'Autre mobilier reste facultatif et ne crée aucune place.',
              ),
            if (area != null &&
                parcoursAvailable(p!) &&
                movable.any(
                  (t) => t['kind'] == 'table' && t['usage'] != 'Places assises',
                ))
              const Text(
                'Sans accès dans la zone, le parcours utilise une entrée à gauche et une sortie à droite.',
              ),
          ],
        ),
      ],
    );
  }

  Widget furnitureDestinationField(
    String destination,
    ValueChanged<String> changed,
  ) => DropdownButtonFormField<String>(
    initialValue: destination,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Ajouter dans'),
    items: [
      const DropdownMenuItem(
        value: '',
        child: Text('Espace général (hors zones d’aménagement)'),
      ),
      for (final a in rows(p!, 'items').where(isLayoutArea))
        DropdownMenuItem(
          value: a['id'] as String,
          child: Text(a['label'] as String),
        ),
    ],
    onChanged: (value) => changed(value!),
  );

  Future<String?> chooseFurnitureDestination() async {
    var destination = '';
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Où ajouter le mobilier ?'),
          content: SizedBox(
            width: 420,
            child: furnitureDestinationField(
              destination,
              (value) => update(() => destination = value),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, destination),
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> otherFurnitureEditor(Json item) async {
    final values = await form(
      'Autre mobilier',
      {...item},
      {
        'label': 'Nom / numéro',
        'x': 'X (m)',
        'y': 'Y (m)',
        'w': 'Longueur (m)',
        'h': 'Profondeur (m)',
        'angle': 'Angle (degrés)',
        'note': 'Note d’organisation',
      },
      numeric: {'x', 'y', 'w', 'h', 'angle'},
    );
    if (values == null) return;
    if (number(values['w']) <= 0 ||
        number(values['h']) <= 0 ||
        number(values['x']) < 0 ||
        number(values['y']) < 0) {
      toast('Dimensions strictement positives requises.');
      return;
    }
    change(() => item.addAll(values));
  }
}
