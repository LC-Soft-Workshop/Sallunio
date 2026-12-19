part of 'main.dart';

List<PreparationFinding> newCriticalFindings(Json before, Json after) {
  final candidates = preparationFindings(after)
      .where((f) => f.repair != null || f.important)
      .toList();
  if (candidates.isEmpty) return [];
  final old = preparationFindings(before);
  return candidates
      .where(
        (f) => !old.any(
          (a) =>
              a.title == f.title && a.itemIds.join('|') == f.itemIds.join('|'),
        ),
      )
      .toList();
}

class _ReviewChecks extends StatelessWidget {
  const _ReviewChecks(this.findings);
  final List<PreparationFinding> findings;
  @override
  Widget build(BuildContext context) {
    final visible = findings.where((f) => !f.ignored).toList();
    if (visible.isEmpty) {
      return const ListTile(
        dense: true,
        leading: Icon(Icons.check_circle_outline),
        title: Text('Aucun conflit détecté par les contrôles du plan.'),
      );
    }
    final critical = visible
        .where((f) => f.repair != null || f.important)
        .toList();
    Widget detail(PreparationFinding f) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text([f.title, ?passageDetail(f)].join('\n')),
    );
    final rest = [
      ...critical.skip(2),
      ...visible.where((f) => f.repair == null && !f.important),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${visible.length} point(s) à vérifier dans Contrôles.',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (critical.isNotEmpty) ...[
          Text(
            '${critical.length} conflit(s) de placement ou d’attribution',
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.bold,
            ),
          ),
          for (final f in critical.take(2)) detail(f),
        ],
        if (rest.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Voir les autres contrôles (${rest.length})'),
            children: [
              SizedBox(
                height: min(210.0, rest.length * 76.0),
                child: ListView.builder(
                  primary: false,
                  itemCount: rest.length,
                  itemBuilder: (_, i) => detail(rest[i]),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

extension _ReviewActions on _HomeState {
  Future<void> offerRepair(PreparationFinding finding) async {
    if (planReadOnly || finding.repair == null || p == null) return;
    final before = jsonEncode(p!);
    try {
      final output = await _placementDialog(
        context,
        'Recherche d’une correction…',
        'repair',
        p!,
        args: {'ids': finding.itemIds, 'repair': finding.repair},
      );
      if (!mounted || output == null) return;
      if (output.isEmpty) {
        toast(
          'Aucune correction automatique sans autre conflit. Le plan est conservé.',
        );
        return;
      }
      final draft = output['project'] as Json;
      if (jsonEncode(p!) != before || planReadOnly) return;
      if (!await reviewLayout(draft, correction: output['description'])) return;
      if (!mounted || jsonEncode(p!) != before || planReadOnly) return;
      change(() {
        p!
          ..clear()
          ..addAll(draft);
      });
      toast(
        'Correction appliquée. La flèche Annuler permet de revenir en arrière.',
      );
    } catch (e) {
      if (mounted) toast('Correction impossible. Le plan est conservé.');
    }
  }
}
