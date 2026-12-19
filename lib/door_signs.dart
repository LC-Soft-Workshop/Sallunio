import 'package:flutter/material.dart';

import 'domain.dart';

typedef DoorSign = ({String name, IconData icon});

const doorSigns = <String, Map<String, DoorSign>>{
  'Entrées et sorties': {
    'entrance': (name: 'Entrée principale', icon: Icons.login),
    'exit': (name: 'Sortie', icon: Icons.logout),
    'emergency': (name: 'Sortie de secours', icon: Icons.directions_run),
    'accessible': (name: 'Entrée PMR', icon: Icons.accessible),
    'staff': (name: 'Entrée du personnel', icon: Icons.badge_outlined),
    'delivery': (name: 'Livraisons', icon: Icons.local_shipping_outlined),
  },
  'Sanitaires': {
    'wc': (name: 'Toilettes', icon: Icons.wc),
    'men': (name: 'Toilettes hommes', icon: Icons.man),
    'women': (name: 'Toilettes femmes', icon: Icons.woman),
    'wc_pmr': (name: 'Toilettes PMR', icon: Icons.accessible),
    'baby': (name: 'Espace bébé', icon: Icons.baby_changing_station),
    'shower': (name: 'Douches', icon: Icons.shower_outlined),
  },
  'Accueil et public': {
    'reception': (name: 'Accueil', icon: Icons.info_outline),
    'tickets': (name: 'Billetterie', icon: Icons.confirmation_number_outlined),
    'cloakroom': (name: 'Vestiaire', icon: Icons.checkroom),
    'aid': (name: 'Premiers secours', icon: Icons.medical_services_outlined),
    'dining': (name: 'Salle de repas', icon: Icons.restaurant),
    'bar': (name: 'Bar', icon: Icons.local_bar_outlined),
    'terrace': (name: 'Terrasse', icon: Icons.deck_outlined),
  },
  'Service et spectacle': {
    'kitchen': (name: 'Cuisine', icon: Icons.soup_kitchen_outlined),
    'dishes': (name: 'Plonge', icon: Icons.countertops_outlined),
    'stock': (name: 'Réserve', icon: Icons.inventory_2_outlined),
    'technical': (name: 'Local technique', icon: Icons.build_outlined),
    'private': (name: 'Privé', icon: Icons.lock_outline),
    'restricted': (name: 'Accès interdit', icon: Icons.block),
    'stage': (name: 'Accès scène', icon: Icons.theater_comedy_outlined),
    'backstage': (name: 'Backstage', icon: Icons.curtains_outlined),
    'artists': (name: 'Loges', icon: Icons.star_outline),
    'sound': (name: 'Régie', icon: Icons.tune),
  },
  'Circulation': {
    'stairs': (name: 'Escaliers', icon: Icons.stairs_outlined),
    'lift': (name: 'Ascenseur', icon: Icons.elevator_outlined),
    'parking': (name: 'Parking', icon: Icons.local_parking),
    'outside': (name: 'Cour extérieure', icon: Icons.park_outlined),
  },
};

final _signs = <String, DoorSign>{
  for (final section in doorSigns.values) ...section,
};

String doorSignId(Json door) {
  if (door['doorSign'] != null) {
    return _signs.containsKey(door['doorSign']) ? door['doorSign'] : 'custom';
  }
  // Recognise existing common labels without rewriting saved plans.
  final name = '${door['label']}'.trim().toLowerCase();
  return switch (name) {
    'wc' => 'wc',
    'wc homme' || 'wc hommes' => 'men',
    'wc femme' || 'wc femmes' => 'women',
    'wc pmr' => 'wc_pmr',
    'sortie secours' => 'emergency',
    'coulisses' => 'backstage',
    _ =>
      _signs.entries
              .where((e) => e.value.name.toLowerCase() == name)
              .firstOrNull
              ?.key ??
          'custom',
  };
}

IconData? doorIcon(Json item) =>
    item['kind'] == 'door' ? _signs[doorSignId(item)]?.icon : null;

class DoorSignPicker extends StatelessWidget {
  const DoorSignPicker({
    super.key,
    required this.item,
    required this.onChanged,
  });
  final Json item;
  final void Function(String id, String? label) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = doorSignId(item);
    Widget line(IconData icon, String name) => Row(
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 21),
        const SizedBox(width: 12),
        Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DropdownButtonFormField<String>(
        key: ValueKey('door-sign-$selected'),
        initialValue: selected,
        isExpanded: true,
        menuMaxHeight: 420,
        decoration: const InputDecoration(
          labelText: 'Écriteau de la porte',
          helperText: 'Le texte reste modifiable. Réglez séparément l’accès PMR et l’ouverture.',
          helperMaxLines: 2,
        ),
        items: [
          DropdownMenuItem(
            value: 'custom',
            child: line(Icons.edit_outlined, 'Texte libre sans pictogramme'),
          ),
          for (final group in doorSigns.entries) ...[
            DropdownMenuItem(
              enabled: false,
              child: Text(
                group.key,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final entry in group.value.entries)
              DropdownMenuItem(
                value: entry.key,
                child: line(entry.value.icon, entry.value.name),
              ),
          ],
        ],
        onChanged: (id) {
          if (id != null) onChanged(id, _signs[id]?.name);
        },
      ),
    );
  }
}
