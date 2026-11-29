part of 'main.dart';

const _windowChannel = MethodChannel('sallunio/window');

extension _RecoveryAndHelp on _HomeState {
  Future<void> arrangementDetails() async {
    final snapshot = clone(p!);
    final furniture = tables(snapshot);
    final outside = furniture.where((t) => unplacedTable(snapshot, t)).toList();
    await showDialog<void>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('Bilan de la disposition'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plan actuel : ${furniture.length - outside.length} éléments dans la salle, ${outside.length} hors salle.',
                ),
                const Text(
                  'Les meubles fixés et ceux non concernés par la disposition sont conservés.',
                ),
                for (final item in outside)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${item['label']} · ${number(item['w']).toStringAsFixed(2)} × ${number(item['h']).toStringAsFixed(2)} m',
                    ),
                    subtitle: Text(
                      '${item['obliqueUnplacedReason'] ?? 'Aucun emplacement compatible trouvé avec les dimensions, les exclusions et les dégagements choisis. Vérifier le périmètre, les obstacles et Confort.'}',
                    ),
                  ),
                for (final warning in parcoursWarnings(snapshot)) Text(warning),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              comfortEdit(p!);
            },
            child: const Text('Voir Confort'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<List<dynamic>?> readImportContents(
    String path, {
    bool csv = false,
  }) async {
    final job = ImportJob(path, csv: csv);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => PopScope(
        canPop: false,
        child: KeyboardDialog(
          title: const Text('Lecture de l’import'),
          content: const Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              ),
              SizedBox(width: 16),
              Flexible(
                child: Text(
                  'Lecture et vérification du fichier. Les événements restent inchangés.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: job.cancel, child: const Text('Annuler')),
          ],
        ),
      ),
    );
    unawaited(Navigator.of(context).push(route));
    try {
      return await job.result;
    } finally {
      job.cancel();
      if (route.isActive) route.navigator?.removeRoute(route);
    }
  }

  Widget helpButton() => IconButton(
    key: const ValueKey('help-wiki'),
    tooltip: 'Aide — ouvrir le wiki Sallunio',
    icon: const Icon(
      Icons.help_outline,
      semanticLabel: 'Aide — ouvrir le wiki Sallunio',
    ),
    onPressed: () => openExternalLink(
      Uri.parse('https://github.com/LC-Soft-Workshop/Sallunio/wiki'),
    ),
  );

  Future<void> enableCloseGuard() async {
    _windowChannel.setMethodCallHandler((call) async {
      if (call.method != 'requestClose') return null;
      await pending;
      while (pendingWrites > 0) {
        await pending;
      }
      try {
        await widget.store.flush();
      } catch (error) {
        debugPrint('Sallunio fermeture : $error');
      }
      if (!mounted) return false;
      if (unsavedEvents.isEmpty) return true;
      return await showDialog<bool>(
            context: context,
            builder: (c) => KeyboardDialog(
              title: const Text('Modifications non enregistrées'),
              content: const Text(
                'Les dernières modifications n’ont pas pu être enregistrées. Gardez Sallunio ouvert pour réessayer ou sauvegarder une copie.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Fermer sans enregistrer'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Garder ouvert'),
                ),
              ],
            ),
          ) ??
          false;
    });
    try {
      await _windowChannel.invokeMethod<void>('enableCloseGuard');
    } on MissingPluginException {
      /* Widget tests and non-Windows hosts. */
    }
  }

  Future<void> retrySaving() async {
    for (final snapshot in unsavedEvents.values.map(clone).toList()) {
      await saveSnapshot(snapshot);
    }
  }

  Widget saveWarning() => MaterialBanner(
    key: const ValueKey('save-error-banner'),
    leading: const Icon(Icons.error_outline),
    content: const Text(
      'Les dernières modifications ne sont pas enregistrées. Gardez Sallunio ouvert et réessayez, ou sauvegardez une copie.',
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : retrySaving,
        child: const Text('Réessayer'),
      ),
      TextButton(
        onPressed: () => fileAction('Exporter projet'),
        child: const Text('Sauvegarder une copie'),
      ),
    ],
  );

  Future<void> showRecoveryCopies() async {
    await pending;
    List<Json> copies;
    try {
      copies = await widget.store.recoveryIndex();
    } catch (error) {
      if (mounted) {
        toast('Copies de secours inaccessibles : ${operationError(error)}');
      }
      return;
    }
    if (!mounted) return;
    if (copies.isEmpty) {
      toast(
        'Aucune copie de secours disponible pour le moment. Les copies se créent automatiquement lors des modifications.',
      );
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('Récupérer une version précédente'),
        content: SizedBox(
          width: 540,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'La récupération crée un événement séparé et conserve les événements actuels. Jusqu’à 5 copies par événement et 50 au total sont conservées sur ce PC.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [
                    for (final copy in copies)
                      ListTile(
                        title: Text('${copy['name']}'),
                        subtitle: Text(
                          '${copy['date']}'
                              .replaceFirst('T', ' ')
                              .split('.')
                              .first,
                        ),
                        trailing: const Icon(Icons.restore),
                        onTap: () => Navigator.pop(c, copy['id']),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              if (!await confirm(
                'Supprimer les copies de secours ?',
                'Les événements actuels sont conservés. Toutes les copies locales de récupération seront supprimées définitivement.',
              )) {
                return;
              }
              try {
                await widget.store.clearRecoveryCopies();
                if (c.mounted) Navigator.pop(c);
              } catch (error) {
                toast('Suppression impossible : ${operationError(error)}');
              }
            },
            child: const Text('Supprimer les copies de secours'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    try {
      final original = await widget.store.recoveryEvent(selected);
      final recovered = clone(original)
        ..['id'] = uid()
        ..['name'] = '${original['name']} (récupéré)'
        ..['eventLocked'] = false;
      await saveImportedEvents([recovered]);
      if (!mounted) return;
      refreshMixed(() {
        projects.add(recovered);
        p = recovered;
        undo.clear();
        redo.clear();
        selectedTables.clear();
        selectedObjects.clear();
        this.selected = null;
        restorePlanView();
      });
      toast('Copie récupérée dans un nouvel événement.');
    } catch (error) {
      toast('Récupération impossible : ${operationError(error)}');
    }
  }

  String operationError(Object error) {
    if (error is FormatException) return error.message.toString();
    if (error is FileSystemException) {
      return 'Le fichier est inaccessible. Vérifier le dossier, les droits d’accès et l’espace disque.';
    }
    debugPrint('Sallunio: $error');
    return 'L’opération n’a pas abouti. Les données précédentes sont conservées.';
  }
}
