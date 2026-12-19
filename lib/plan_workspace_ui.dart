part of 'main.dart';

extension _PlanWorkspace on _HomeState {
  bool isNavigationKey(LogicalKeyboardKey key) =>
      switch (widget.store.panShortcut) {
        'Ctrl' => [
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.controlRight,
        ].contains(key),
        'Alt' => [
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.altRight,
        ].contains(key),
        'Maj' => [
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.shiftRight,
        ].contains(key),
        _ => key == LogicalKeyboardKey.space,
      };

  void toggleNavigationMode() => refreshMixed(() {
    panMode = !panMode;
    spacePan.value = panMode;
  });

  Future<void> navigationSettings() async {
    final values = await form(
      'Navigation du plan',
      {'shortcut': widget.store.panShortcut},
      {'shortcut': 'Touche + glisser du clic gauche'},
      choices: {
        'shortcut': ['Espace', 'Ctrl', 'Alt', 'Maj'],
      },
      extraContent: const Text(
        'Le bouton central reste disponible. Le bouton main active aussi le déplacement de la vue. '
        'Ctrl sert normalement à compléter la sélection, Alt au déplacement libre et Maj aux proportions et au crantage. '
        'Si vous choisissez une de ces touches pour la navigation, elle sera réservée au déplacement de la vue sur le plan.',
      ),
    );
    if (values == null || !mounted) return;
    await widget.store.savePanShortcut(values['shortcut'] as String);
    if (mounted) refreshMixed(() => spacePan.value = panMode);
  }

  void reorderPlanSelection(String action) {
    if (planReadOnly) return;
    final ids = selectedPlanIds();
    if (rows(
      p!,
      'items',
    ).any((i) => ids.contains(i['id']) && i['fixed'] == true)) {
      return;
    }
    change(() => changePlanLayer(p!, ids, action));
  }

  List<Widget> orderedPlanWidgets(List<Widget> children) {
    final ranks = {
      for (final (n, item) in planPaintOrder(p!).indexed) item['id']: n,
    };
    String? layerId(Widget w) {
      final key = w.key;
      final value = key is ValueKey ? key.value : null;
      return value is (String, String, String) && value.$1 == 'plan-layer'
          ? value.$2
          : null;
    }

    final layered =
        children.indexed.where((e) => layerId(e.$2) != null).toList()
          ..sort((a, b) {
            final rank = (ranks[layerId(a.$2)] ?? 0).compareTo(
              ranks[layerId(b.$2)] ?? 0,
            );
            return rank != 0 ? rank : a.$1.compareTo(b.$1);
          });
    var n = 0;
    return [
      for (final child in children)
        layerId(child) == null ? child : withPlanDragPreview(layered[n++].$2),
    ];
  }

  void startPlanResize(Json item, Offset pointer, double scale) {
    checkpoint();
    resizeOrigin = clone(item);
    resizePointerOrigin = planPointer(pointer, scale);
  }

  void finishPlanResize() {
    if (resizeOrigin == null) return;
    resizeOrigin = null;
    dragSnap.value = const MagneticSnap();
    persist();
  }

  Widget geometryPreviewLayer(
    Widget layer,
    Set<Object?> changedIds,
    Map<String, Map<Key?, Widget>> changedAnnotations,
    double scale,
    Widget Function(Json) furnitureLayer,
  ) {
    final key = layer.key;
    final tag = key is ValueKey ? key.value : null;
    if (tag is! (String, String, String) ||
        tag.$1 != 'plan-layer' ||
        !changedIds.contains(tag.$2)) {
      return layer;
    }
    final item = layoutItem(p!, tag.$2);
    if (item == null) return layer;
    if (!isPlanAnnotation(item)) {
      return withPlanDragPreview(furnitureLayer(item));
    }
    final rebuilt = changedAnnotations.putIfAbsent(
      tag.$2,
      () => {
        for (final widget in annotationPlanWidgets(
          scale,
          foreground: ['text', 'arrow'].contains(item['kind']),
          only: item,
        ))
          widget.key: withPlanDragPreview(widget),
      },
    );
    return rebuilt[key] ?? layer;
  }

  Offset planDragDelta(Offset pointer) {
    final canvas =
        planCanvasSurfaceKey.currentContext!.findRenderObject() as RenderBox;
    return (canvas.globalToLocal(pointer) -
            canvas.globalToLocal(dragPointerOrigin)) /
        planScale;
  }

  void startSelectionDrag(Json item, Offset pointer, {bool labelOnly = false}) {
    dragBlocked = planReadOnly || item['fixed'] == true;
    if (dragBlocked) return;
    if (!selectedPlanIds().contains(item['id'])) selectPlanItem(item);
    final ids = selectedPlanIds();
    final moving = rows(
      p!,
      'items',
    ).where((i) => ids.contains(i['id'])).toList();
    if (moving.any((i) => i['fixed'] == true)) {
      dragBlocked = true;
      toast('Déverrouiller les objets de la sélection pour la déplacer.');
      return;
    }
    checkpoint();
    selected = item['id'];
    dragOrigins
      ..clear()
      ..addEntries(moving.map((i) => MapEntry(i['id'] as String, clone(i))));
    dragPointerOrigin = pointer;
    dragAnnotationLabel = labelOnly;
    dragUsesLiveGeometry = !labelOnly;
    dragPreview.value = Offset.zero;
    dragSnap.value = const MagneticSnap();
  }

  void finishSelectionDrag() {
    if (dragBlocked || dragOrigins.isEmpty) return;
    refreshMixed(() {
      for (final item in rows(p!, 'items')) {
        if (dragOrigins.containsKey(item['id'])) {
          if (dragAnnotationLabel) {
            item['labelDx'] = number(item['labelDx']) + dragPreview.value.dx;
            item['labelDy'] = number(item['labelDy']) + dragPreview.value.dy;
          }
          item.remove('unplacedByArrangement');
        }
      }
      clearDragPreview();
    });
    persist();
  }

  void clearDragPreview() {
    dragOrigins.clear();
    dragPreview.value = Offset.zero;
    dragSnap.value = const MagneticSnap();
  }

  void cancelPlanDrag() {
    if (dragOrigins.isEmpty) return;
    refreshMixed(() {
      for (final item in rows(p!, 'items')) {
        final origin = dragOrigins[item['id']];
        if (origin == null) continue;
        item['x'] = origin['x'];
        item['y'] = origin['y'];
      }
      clearDragPreview();
    });
  }

  Widget withPlanDragPreview(Widget widget) {
    if (widget is! Positioned) return widget;
    final key = (widget.key as ValueKey).value as (String, String, String);
    final item = layoutItem(p!, key.$2);
    final base =
        item != null && dragUsesLiveGeometry && dragOrigins.containsKey(key.$2)
        ? dragPreview.value
        : Offset.zero;
    return Positioned(
      key: widget.key,
      left: widget.left,
      top: widget.top,
      right: widget.right,
      bottom: widget.bottom,
      width: widget.width,
      height: widget.height,
      child: ValueListenableBuilder<Offset>(
        valueListenable: dragPreview,
        child: RepaintBoundary(child: widget.child),
        builder: (_, offset, child) {
          final moves =
              dragOrigins.containsKey(key.$2) &&
              (!dragAnnotationLabel || key.$3 == 'label');
          return Transform.translate(
            offset: moves ? (offset - base) * planScale : Offset.zero,
            child: child,
          );
        },
      ),
    );
  }

  Json? informativeLabelAt(Offset point, {Json? only}) {
    for (final item
        in (only == null ? planPaintOrder(p!).reversed : [only]).where(
          (i) => i['kind'] == 'info',
        )) {
      final text = TextPainter(
        text: TextSpan(
          text: item['label'],
          style: annotationTextStyle(item, planScale),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final center = Offset(
        number(item['x']) + number(item['w']) / 2 + number(item['labelDx']),
        number(item['y']) +
            number(item['h']) -
            .06 +
            number(item['labelDy']) -
            text.height / planScale / 2,
      );
      final delta = point - center;
      final angle = -number(item['angle']) * pi / 180;
      final local = Offset(
        delta.dx * cos(angle) - delta.dy * sin(angle),
        delta.dx * sin(angle) + delta.dy * cos(angle),
      );
      if (local.dx.abs() <= text.width / planScale / 2 &&
          local.dy.abs() <= text.height / planScale / 2) {
        return item;
      }
    }
    return null;
  }

  Json? planItemAt(Offset point) => planPaintOrder(p!).reversed.where((item) {
    if (informativeLabelAt(point, only: item) != null) return true;
    final angle = -number(item['angle']) * pi / 180;
    final dx = point.dx - number(item['x']) - number(item['w']) / 2,
        dy = point.dy - number(item['y']) - number(item['h']) / 2;
    final x = dx * cos(angle) - dy * sin(angle),
        y = dx * sin(angle) + dy * cos(angle);
    return x.abs() <= number(item['w']) / 2 && y.abs() <= number(item['h']) / 2;
  }).firstOrNull;
  void endRectanglePointer() {
    if (selectionStart != null &&
        selectionEnd != null &&
        (selectionEnd! - selectionStart!).distance * planScale >= 4) {
      finishRectangleSelection();
    }
  }

  void rectangleDoubleClick() {
    final point = selectionEnd ?? selectionStart;
    selectionStart = selectionEnd = null;
    selectionRectangle.value = null;
    final item = point == null ? null : planItemAt(point);
    if (item == null) {
      clearPlanSelection();
      return;
    }
    selectPlanItem(item);
    if (!planReadOnly) itemEdit(item);
  }

  void clearPlanSelection() => refreshMixed(() {
    rotationMode = false;
    rotationDrag = null;
    selected = null;
    selectedTables.clear();
    selectedObjects.clear();
  });
  void savePlanView() {
    if (p == null || eventReadOnly) return;
    p!['planView'] = {
      'matrix': transform.value.storage.toList(),
      'legend': showLegend,
      'names': showPlaceLabels,
      'seatSpace': showSeatSpace,
      'doorSwings': showDoorSwings,
      'doorClearance': showDoorClearance,
    };
  }

  void restorePlanView() {
    rotationMode = false;
    rotationDrag = null;
    final view = p?['planView'] as Map?;
    final values = view?['matrix'] as List?;
    transform.value = values != null && values.length == 16
        ? Matrix4.fromList(values.map((v) => number(v)).toList())
        : Matrix4.identity();
    showLegend = true;
    showPlaceLabels = view?['names'] == true;
    showSeatSpace = view?['seatSpace'] == true;
    showDoorSwings = view?['doorSwings'] != false;
    showDoorClearance = view?['doorClearance'] == true;
  }

  void resetPlanView() {
    refreshMixed(() => transform.value = Matrix4.identity());
    savePlanView();
    persist();
  }

  void zoomPlan(double factor) {
    final current = transform.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(.4, 5.0);
    final matrix = transform.value.clone()
      ..scaleByDouble(next / current, next / current, 1, 1);
    refreshMixed(() => transform.value = matrix);
    savePlanView();
    persist();
  }

  void focusPlanItem(Json item) {
    selectPlanItem(item, additive: false);
    final center =
        planOrigin +
        Offset(
          (number(item['x']) + number(item['w']) / 2) * planScale,
          (number(item['y']) + number(item['h']) / 2) * planScale,
        );
    final matrix = Matrix4.identity()
      ..translateByDouble(
        planOrigin.dx +
            number(p!['room']['width']) * planScale / 2 -
            center.dx * 1.5,
        planOrigin.dy +
            number(p!['room']['height']) * planScale / 2 -
            center.dy * 1.5,
        0,
        1,
      )
      ..scaleByDouble(1.5, 1.5, 1, 1);
    refreshMixed(() => transform.value = matrix);
    savePlanView();
    persist();
  }

  Widget selectionSummary() {
    final compact =
        MediaQuery.sizeOf(context).width < 1150 ||
        MediaQuery.textScalerOf(context).scale(12) > 15;
    final ids = {...selectedObjects, ...selectedTables};
    final selectedItems = rows(
      p!,
      'items',
    ).where((i) => ids.contains(i['id'])).toList();
    final kinds = <String, int>{};
    for (final i in selectedItems) {
      final name = switch (i['kind']) {
        'chair' => 'chaise(s)',
        'bench' => 'banc(s)',
        'table' => 'table(s)',
        'pmr' => 'emplacement(s) PMR',
        _ => 'objet(s)',
      };
      kinds.update(name, (v) => v + 1, ifAbsent: () => 1);
    }
    var groups = 0;
    if (moveAssembly && selectedItems.any((i) => i['kind'] == 'table')) {
      final geometry = planReview().geometry;
      groups = selectedItems
          .where((i) => i['kind'] == 'table')
          .map((i) => geometry.root(i['id'] as String))
          .toSet()
          .length;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Tooltip(
                message: 'Outil actif sur le plan',
                child: SizedBox(
                  width: compact ? 144 : null,
                  child: Text(
                    panMode
                        ? 'Déplacement vue'
                        : selectRectangle
                        ? 'Sélection rectangle'
                        : moveAssembly
                        ? 'Sélection groupée'
                        : 'Sélection multiple',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  selectedItems.isEmpty
                      ? 'Aucune sélection'
                      : '${moveAssembly ? '$groups groupe(s) • ' : ''}${kinds.entries.map((e) => '${e.value} ${e.key}').join(', ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                key: const ValueKey('plan-focus'),
                tooltip: 'Plein écran du plan — F11',
                onPressed: togglePlanFocus,
                icon: const Icon(Icons.fullscreen),
              ),
              if (selectedItems.isNotEmpty)
                IconButton(
                  tooltip: 'Désélectionner — Échap',
                  onPressed: clearPlanSelection,
                  icon: const Icon(Icons.close, size: 18),
                ),
              IconButton(
                key: const ValueKey('plan-zoom-out'),
                tooltip: 'Dézoomer',
                onPressed: () => zoomPlan(1 / 1.25),
                icon: const Icon(Icons.remove, size: 18),
              ),
              ValueListenableBuilder<Matrix4>(
                valueListenable: transform,
                builder: (_, v, child) =>
                    Text('${(v.getMaxScaleOnAxis() * 100).round()} %'),
              ),
              IconButton(
                key: const ValueKey('plan-zoom-in'),
                tooltip: 'Zoomer',
                onPressed: () => zoomPlan(1.25),
                icon: const Icon(Icons.add, size: 18),
              ),
              IconButton(
                tooltip: 'Ajuster à la salle',
                onPressed: resetPlanView,
                icon: const Icon(Icons.fit_screen, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int availableFurniture(Json model) => max(
    0,
    min(model['limit'] as int, model['quantity'] as int) -
        rows(p!, 'items').where((i) => i['type'] == model['id']).length,
  );
  Future<void> addFurnitureQuantity(
    Json model, {
    Point<double>? preferredCenter,
  }) async {
    if (planReadOnly) return;
    final available = availableFurniture(model);
    if (available == 0 || model['enabled'] != true) return;
    if (available == 1) {
      await addTables([model], preferredCenter: preferredCenter);
      return;
    }
    var input = '1';
    var destination = '';
    final amount = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final count = int.tryParse(input);
          final valid = count != null && count > 0 && count <= available;
          return KeyboardDialog(
            title: Text('Ajouter ${model['name']}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (rows(p!, 'items').any(isLayoutArea))
                  furnitureDestinationField(
                    destination,
                    (value) => update(() => destination = value),
                  ),
                Text('Encore disponibles sur le plan : $available'),
                TextFormField(
                  key: const ValueKey('add-furniture-quantity'),
                  initialValue: input,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Quantité à ajouter',
                    errorText: valid ? null : 'Choisir de 1 à $available',
                  ),
                  onChanged: (value) => update(() => input = value),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(c, count) : null,
                child: const Text('Ajouter'),
              ),
            ],
          );
        },
      ),
    );
    if (amount != null && mounted) {
      await addTables(
        [model],
        requestedCount: amount,
        destination: destination,
        preferredCenter: preferredCenter,
      );
    }
  }

  Future<void> addPmrPlace() async {
    if (planReadOnly) return;
    final item = <String, dynamic>{
      'id': uid(),
      'kind': 'pmr',
      'shape': 'emplacement PMR',
      'label': 'PMR ${tables(p!).where((i) => i['kind'] == 'pmr').length + 1}',
      'x': 1.0,
      'y': 1.0,
      'w': number(eventComfort(p!)['pmrSeatWidth']),
      'h': number(eventComfort(p!)['pmrDepth']),
      'capacity': 1,
      'fixed': false,
      'usage': furnitureUses.first,
    };
    String destination = '';
    if (rows(p!, 'items').any(isLayoutArea)) {
      final choice = await chooseFurnitureDestination();
      if (choice == null || !mounted || planReadOnly) return;
      destination = choice;
    }
    final positioned = findPositionForLayout(
      p!,
      item,
      rows(p!, 'items'),
      destination,
    );
    if (positioned == null) {
      toast('Aucun emplacement disponible pour cet emplacement PMR.');
      return;
    }
    change(() => rows(p!, 'items').add(positioned));
  }

  Widget addPlanMenu() => KeyedSubtree(
    key: const ValueKey('plan-control-add'),
    child: MenuAnchor(
      builder: (c, controller, child) => _ToolControl(
        label: toolNamesVisible ? 'Ajouter' : null,
        enabled: !planReadOnly,
        active: controller.isOpen,
        icon: Icons.add_box_outlined,
        builder: (face, _) => IconButton(
          key: const ValueKey('plan-tool-add'),
          tooltip: 'Ajouter',
          padding: EdgeInsets.zero,
          icon: face,
          onPressed: planReadOnly
              ? null
              : () =>
                    controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
      menuChildren: [
        SubmenuButton(
          menuChildren: [
            for (final model in rows(p!, 'types'))
              MenuItemButton(
                key: ValueKey('add-table-type-${model['id']}'),
                onPressed:
                    availableFurniture(model) > 0 && model['enabled'] == true
                    ? () => addFurnitureQuantity(model)
                    : null,
                child: Tooltip(
                  message: availableFurniture(model) == 0
                      ? 'Maximum autorisé atteint : ${min(model['quantity'] as int, model['limit'] as int)} élément(s) de mobilier.'
                      : model['enabled'] != true
                      ? 'Mobilier exclu de cet événement'
                      : '${availableFurniture(model)} encore disponibles',
                  child: Text(
                    '${model['name']} — ${availableFurniture(model)} disponibles',
                  ),
                ),
              ),
          ],
          child: const Text('Mobilier'),
        ),
        MenuItemButton(
          onPressed: addPmrPlace,
          child: const Text('Emplacement PMR'),
        ),
        for (final kind in [
          'zone',
          'obstacle',
          'entry',
          'exit',
          'door',
          'info',
          'text',
          'image',
          'arrow',
        ])
          MenuItemButton(
            onPressed: () => addObject(kind),
            child: Text(objectLabels[kind] ?? kind),
          ),
      ],
    ),
  );
  // Only pan when the first new item would be outside the visible viewport.
  void revealFurniture(Json item) {
    final canvas =
        planCanvasSurfaceKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvas == null || !canvas.hasSize) return;
    final viewport = Size(
      canvas.size.width + 2 * planOrigin.dx,
      canvas.size.height + 2 * planOrigin.dy,
    );
    final center =
        planOrigin +
        Offset(
              number(item['x']) + number(item['w']) / 2,
              number(item['y']) + number(item['h']) / 2,
            ) *
            planScale;
    final matrix = transform.value;
    final visible = MatrixUtils.transformPoint(matrix, center);
    if ((Offset.zero & viewport).deflate(20).contains(visible)) return;
    final shift = viewport.center(Offset.zero) - visible;
    transform.value = Matrix4.translationValues(shift.dx, shift.dy, 0)
      ..multiply(matrix);
    savePlanView();
    persist();
  }

  Future<void> planContextMenu(Offset position, [Json? item]) async {
    if (item != null && !selectedObjects.contains(item['id'])) {
      selectPlanItem(item, additive: false);
    }
    final project = p;
    final canvas =
        planCanvasSurfaceKey.currentContext?.findRenderObject() as RenderBox?;
    final local = canvas == null
        ? null
        : canvas.globalToLocal(position) / planScale;
    final anchor = local == null ? null : Point<double>(local.dx, local.dy);
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(position.dx, position.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: item == null
          ? [
              PopupMenuItem(
                enabled: !planReadOnly,
                value: 'add',
                child: Text('Ajouter du mobilier…'),
              ),
              PopupMenuItem(
                enabled: !planReadOnly,
                value: 'zone',
                child: Text('Ajouter une zone…'),
              ),
              PopupMenuItem(
                enabled: !planReadOnly,
                value: 'clear',
                child: Text('Vider la salle…'),
              ),
            ]
          : [
              if (isLayoutArea(item))
                PopupMenuItem(
                  value: 'arrange-zone',
                  enabled: !planReadOnly,
                  child: const Text('Aménager cette zone…'),
                ),
              PopupMenuItem(
                value: 'edit',
                enabled: !planReadOnly,
                child: const Text('Modifier'),
              ),
              PopupMenuItem(
                value: 'rotate',
                enabled: !planReadOnly && item['fixed'] != true,
                child: const Text('Pivoter 90°'),
              ),
              for (final entry in planLayerActions.entries)
                PopupMenuItem(
                  value: entry.key,
                  enabled: !planReadOnly && item['fixed'] != true,
                  child: Text(entry.value),
                ),
              PopupMenuItem(
                value: 'lock',
                enabled: !planReadOnly,
                child: Text(
                  item['fixed'] == true ? 'Déverrouiller' : 'Verrouiller',
                ),
              ),
              PopupMenuItem(
                value: 'remove',
                enabled: !planReadOnly && item['fixed'] != true,
                child: const Text('Retirer'),
              ),
            ],
    );
    if (!mounted || choice == null || p != project) return;
    switch (choice) {
      case 'arrange-zone':
        await arrangeWithOptions(zoneId: item!['id'] as String);
      case 'edit':
        if (selectedTables.length > 1) {
          bulkPropertiesEditor();
        } else {
          itemEdit(item!);
        }
      case 'rotate':
        rotatePlanSelection(item);
      case 'front':
      case 'back':
      case 'forward':
      case 'backward':
        reorderPlanSelection(choice);
      case 'lock':
        change(() => item!['fixed'] = item['fixed'] != true);
      case 'remove':
        removePlanSelection();
      case 'zone':
        addObject('zone');
      case 'clear':
        roomClear();
      case 'add':
        final models = rows(p!, 'types');
        if (models.isEmpty) {
          toast('Créez un modèle dans Mobilier avant de l’ajouter au plan.');
          return;
        }
        final chosen = await showMenu<String>(
          context: context,
          position: RelativeRect.fromRect(
            Rect.fromLTWH(position.dx, position.dy, 1, 1),
            Offset.zero & overlay.size,
          ),
          items: [
            for (final m in models)
              PopupMenuItem(
                value: m['id'],
                enabled: availableFurniture(m) > 0 && m['enabled'] == true,
                child: Text(
                  '${m['name']} — ${availableFurniture(m)} disponibles',
                ),
              ),
          ],
        );
        if (chosen != null && mounted && p == project) {
          await addFurnitureQuantity(
            models.firstWhere((m) => m['id'] == chosen),
            preferredCenter: anchor,
          );
        }
    }
  }
}
