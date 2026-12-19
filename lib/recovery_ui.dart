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
    List<Json>? library,
  }) async {
    final job = ImportJob(path, csv: csv, library: library);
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

  Widget guideButton() => IconButton(
    key: const ValueKey('beginner-guide'),
    tooltip: 'Me guider — préparer mon événement',
    onPressed: beginnerGuide,
    icon: const Icon(Icons.explore_outlined, semanticLabel: 'Me guider'),
  );

  Future<void> beginnerGuide() async {
    var savingGuidance = false;
    final event = p;
    final progress = event == null ? <bool>[] : preparationProgress;
    final suggested = event == null
        ? 'Créer un événement'
        : nextPreparationStep;
    void navigate(BuildContext c, int destination) {
      Navigator.pop(c);
      refreshMixed(() => page = destination);
    }

    await showDialog<void>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('Me guider'),
        content: SizedBox(
          width: 580,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prochaine étape conseillée : $suggested',
                  style: Theme.of(c).textTheme.titleMedium,
                ),
                if (event != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          activityIcon(selectedEventType(event)),
                          color: Theme.of(c).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(furnitureGuide(selectedEventType(event))),
                        ),
                      ],
                    ),
                  )
                else
                  const Text(
                    'Ce guide reste accessible avec la boussole, même sans connexion.',
                  ),
                if (event == null)
                  ListTile(
                    title: const Text('Créer un événement'),
                    subtitle: const Text(
                      'Choisir un type d’événement, puis définir la salle.',
                    ),
                    onTap: () {
                      Navigator.pop(c);
                      createEvent();
                    },
                  ),
                if (event != null) ...[
                  Text(
                    'Préparation · ${progress.where((v) => v).length} sur ${progress.length}',
                  ),
                  LinearProgressIndicator(
                    value: progress.where((v) => v).length / progress.length,
                  ),
                  const ListTile(
                    leading: Icon(Icons.check_circle_outline),
                    title: Text('Événement créé'),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.meeting_room_outlined),
                    onPressed: () => navigate(c, 6),
                    label: const Text('Ouvrir Mes salles'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: const Text('Définir la salle'),
                    subtitle: const Text(
                      'Réglez les dimensions. Sur le plan, utilisez + pour ajouter les portes, les zones et les obstacles.',
                    ),
                    onTap: () {
                      navigate(c, 0);
                      if (!planReadOnly) roomEdit();
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      rows(event, 'types').isNotEmpty
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Déclarer le mobilier'),
                    subtitle: const Text(
                      'Ouvrez Mobilier pour vérifier le stock total, la quantité autorisée et ce qui reste à placer.',
                    ),
                    onTap: () => navigate(c, 1),
                  ),
                  if (!planReadOnly)
                    ListTile(
                      leading: const Icon(Icons.tune),
                      title: const Text('Régler le confort'),
                      subtitle: const Text(
                        'Choisissez un profil, puis ajustez les distances. Vous pourrez essayer une disposition avant de l’appliquer.',
                      ),
                      onTap: () {
                        Navigator.pop(c);
                        comfortEdit(event);
                      },
                    ),

                  ListTile(
                    leading: Icon(
                      tables(event).isNotEmpty
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Ajouter le mobilier au plan'),
                    subtitle: const Text(
                      'Cliquez sur + pour un ajout manuel. La double flèche affiche les noms des outils. Dans Affichage, activez Espace des assises pour voir les places des tables.',
                    ),
                    onTap: () => navigate(c, 0),
                  ),
                  if (wantsZones)
                    ListTile(
                      leading: Icon(
                        (rows(event, 'items').any(isLayoutArea) ||
                                event['skipZoneGuide'] == true)
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked,
                      ),
                      title: const Text('Organiser les usages par zone'),
                      subtitle: const Text(
                        'Ajoutez une zone aménageable et placez les meubles dedans. Un clic droit sur la zone permet de les disposer. Les autres meubles restent en place.',
                      ),
                      onTap: () => navigate(c, 0),
                    ),
                  ListTile(
                    leading: Icon(
                      tables(event).isNotEmpty &&
                              !tables(event)
                                  .any((t) => tableOutsideRoom(event, t))
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Aménager la salle'),
                    subtitle: const Text(
                      'Choisissez un objectif, recherchez la capacité maximale ou réorganisez le mobilier existant.',
                    ),
                    onTap: () {
                      Navigator.pop(c);
                      planningHub();
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      rows(event, 'groups').isNotEmpty
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Ajouter les réservations'),
                    subtitle: const Text(
                      'Une réservation décrit un groupe et ses besoins.',
                    ),
                    onTap: () => navigate(c, 2),
                  ),
                  if (wantsAssignment)
                    ListTile(
                      leading: Icon(
                        rows(event, 'groups').isNotEmpty && !needsAllocation
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text('Attribuer $bookingLabel'),
                      subtitle: const Text(
                        'Vérifier ensuite les groupes et besoins particuliers.',
                      ),
                      onTap: () => navigate(c, 2),
                    ),
                  ListTile(
                    leading: Icon(
                      tables(event).isNotEmpty && planReview().alerts.isEmpty
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Vérifier les contrôles'),
                    subtitle: const Text(
                      'Choisissez « Voir sur le plan » pour localiser un problème. Vérifiez aussi les accès et les dégagements des portes dans Affichage.',
                    ),
                    onTap: () => navigate(c, 3),
                  ),
                  ListTile(
                    leading: Icon(
                      documentsReady
                          ? Icons.check_circle_outline
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Préparer les documents PDF'),
                    subtitle: Text(
                      documentsReady
                          ? 'PDF exporté pour ce plan pendant cette session.'
                          : 'Exporter le plan ou les listes à imprimer.',
                    ),
                    onTap: () {
                      Navigator.pop(c);
                      fileAction('Export PDF');
                    },
                  ),
                ],
                const ExpansionTile(
                  title: Text('Disposer ou attribuer ?'),
                  children: [
                    ListTile(
                      title: Text('Disposer'),
                      subtitle: Text(
                        'Placer le mobilier dans la salle ou dans une zone.',
                      ),
                    ),
                    ListTile(
                      title: Text('Attribuer'),
                      subtitle: Text(
                        'Associer les réservations aux places ou aux stands.',
                      ),
                    ),
                    ListTile(
                      title: Text('Simuler puis appliquer'),
                      subtitle: Text(
                        'La simulation présente un essai. Appliquer reporte le résultat sur votre plan.',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => openExternalLink(
              Uri.parse('https://github.com/LC-Soft-Workshop/Sallunio/wiki'),
            ),
            child: const Text('Approfondir dans le wiki'),
          ),
          StatefulBuilder(
            builder: (buttonContext, update) => TextButton(
              onPressed: savingGuidance
                  ? null
                  : () async {
                      update(() => savingGuidance = true);
                      try {
                        await widget.store.saveGuidance(
                          !widget.store.guidanceEnabled,
                        );
                        if (mounted) refreshMixed(() {});
                      } finally {
                        if (buttonContext.mounted) {
                          update(() => savingGuidance = false);
                        }
                      }
                    },
              child: Text(
                widget.store.guidanceEnabled
                    ? 'Masquer les suggestions'
                    : 'Afficher les suggestions',
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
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
                'La récupération crée un événement séparé. Les copies automatiques sont espacées de 15 minutes lors des modifications. Les opérations importantes créent aussi une copie. Limite de 5 par événement et 50 au total sur ce PC.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [
                    for (final copy in copies)
                      ListTile(
                        title: Text('${copy['name']}'),
                        subtitle: Text(
                          "${copy['reason']} · ${copy['date'].toString().replaceFirst('T', ' ').split('.').first}",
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
