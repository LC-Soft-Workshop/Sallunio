part of 'main.dart';

String lotoChoice(Json p) => lotoDirections.contains(p['lotoDirection'])
    ? p['lotoDirection'] as String
    : lotoDirections.first;

Widget lotoDirectionPicker(Json p, String value, ValueChanged<String> change) {
  final vertical = lotoVertical({...p, 'lotoDirection': lotoDirections.first})!;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Orientation des tables',
        helperMaxLines: 3,
        helperText:
            "${lotoStage(p)!['label']} · perpendiculaires = ${vertical ? 'verticales' : 'horizontales'}\n"
            "Passage de ${stagePassage(lotoStage(p)!).toString().replaceAll('.', ',')} m · Réglable dans les propriétés de la scène",
      ),
      items: [
        for (final option in lotoDirections)
          DropdownMenuItem(value: option, child: Text(option)),
      ],
      onChanged: (v) {
        if (v != null) change(v);
      },
    ),
  );
}

class _PlanGlyph extends StatelessWidget {
  const _PlanGlyph(this.mode);
  final String mode;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 52,
    height: 34,
    child: CustomPaint(
      painter: _LayoutGlyphPainter(mode, Theme.of(context).colorScheme.primary),
    ),
  );
}

class _LayoutGlyphPainter extends CustomPainter {
  _LayoutGlyphPainter(this.mode, this.color);
  final String mode;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color;
    if (mode == 'Parcours') {
      final path = Path()
        ..moveTo(3, 5)
        ..lineTo(41, 5)
        ..quadraticBezierTo(52, 11, 41, 17)
        ..lineTo(10, 17)
        ..quadraticBezierTo(0, 23, 10, 29)
        ..lineTo(49, 29);
      canvas.drawPath(
        path,
        ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      return;
    }
    final seats = mode == 'Scène' || audienceLayouts.contains(mode);
    final cols = seats ? 5 : 3;
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < cols; col++) {
        final dx = col - (cols - 1) / 2;
        final curve = mode == audienceLayouts.last;
        final tilt = curve
            ? -dx * .22
            : mode == obliqueLayouts[2]
            ? 0.6
            : mode == obliqueLayouts[1]
            ? (col == 1 ? 0.0 : -dx * .65)
            : mode == 'Oblique' ||
                  mode == obliqueLayouts[0] ||
                  mode == audienceLayouts[1]
            ? -dx.sign * .55
            : 0.0;
        if (mode == obliqueLayouts[1] && col == 1) continue;
        canvas.save();
        canvas.translate(
          26 + dx * (seats ? 9 : 16),
          7 + row * 10 - (curve ? dx * dx : 0),
        );
        canvas.rotate(tilt);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: seats ? 6 : 11,
              height: 5,
            ),
            const Radius.circular(1),
          ),
          ink,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_LayoutGlyphPainter old) =>
      old.mode != mode || old.color != color;
}

extension _GoalPlanner on _HomeState {
  Future<void> goalPlanner({String? zoneId, bool? maximum}) async {
    if (p == null || planReadOnly || arranging) return;
    final original = clone(p!);
    final scopes = rows(original, 'items').where(isLayoutArea).toList();
    final stages = rows(
      original,
      'items',
    ).where((i) => i['kind'] == 'zone' && !isLayoutArea(i)).toList();
    final models = rows(
      original,
      'types',
    ).where((t) => t['enabled'] == true && goalKind(original, t) >= 0).toList();
    if (models.isEmpty) {
      toast('Déclarez un modèle de mobilier utilisable dans Mobilier.');
      return;
    }
    final kinds = models.map((m) => goalKind(original, m)).toSet();
    final preferredKind = switch (selectedEventType(original)) {
      'Concert / spectacle' => 1,
      'Marché de Noël' || 'Brocante' => 2,
      _ => 0,
    };
    final requests = <Json>[];
    final controls = <TextEditingController>[];
    final goals = original['preparationGoal'] as Map? ?? {};
    final availableModes = [
      'Standard',
      'Oblique',
      if (parcoursAvailable(original)) 'Parcours',
      if (stages.isNotEmpty) 'Scène',
    ];
    List<String> modes(int kind) => availableModes
        .where(
          (m) =>
              m == 'Standard' ||
              m == 'Oblique' && kind != 1 ||
              m == 'Scène' && kind == 1 ||
              m == 'Parcours' && kind == 2,
        )
        .toList();
    List<String> matching(int kind) => models
        .where((m) => goalKind(original, m) == kind)
        .map((m) => m['id'] as String)
        .toList();
    for (final area in [...scopes, original]) {
      final general = area == original;
      final scope = general
          ? (scopes.isEmpty ? '' : layoutOutside)
          : area['id'] as String;
      final saved = area['layoutGoal'] is Json
          ? area['layoutGoal'] as Json
          : <String, dynamic>{};
      final present = tables(original)
          .where((i) => layoutInScope(original, scope, i))
          .map(placedKind)
          .where(kinds.contains);
      final kind = kinds.contains(saved['kind'])
          ? saved['kind'] as int
          : present.firstOrNull ??
                (kinds.contains(preferredKind) ? preferredKind : kinds.first);
      final metres = kind == 2 && original['standUnit'] == standUnits.last;
      final initial = scopes.isEmpty
          ? (kind == 2
                ? goals[metres ? 'metres' : 'stands']
                : kind == 1 && goals.containsKey('audience')
                ? goals['audience']
                : original['attendanceTarget'] ?? goals['people'])
          : null;
      final goal = number(
        scopes.isEmpty && initial != null
            ? null
            : saved['metres'] == metres
            ? saved['goal']
            : null,
        number(initial) * (metres ? 100 : 1),
      ).round();
      final preferences = layoutSavedSettings(original, {'area': scope});
      final preferred = saved['mode'] ?? preferences['mode'];
      final selected = matching(kind)
          .where(
            (id) => saved['models'] is List && saved['models'].contains(id),
          )
          .toList();
      requests.add({
        'scope': scope,
        if (lotoStage(original) != null) 'lotoDirection': lotoChoice(original),
        'label': general
            ? (scopes.isEmpty ? 'Toute la salle' : 'Hors zones')
            : area['label'],
        'enabled': zoneId != null
            ? scope == zoneId
            : scopes.isEmpty || saved.isNotEmpty || present.isNotEmpty,
        'kind': kind,
        'models': selected.isEmpty ? matching(kind) : selected,
        'max': scope == zoneId && maximum != null
            ? maximum
            : goal <= 0 ||
                  (saved['max'] == true &&
                      !(scopes.isEmpty && initial != null)),
        'metres': metres,
        'mode': modes(kind).contains(preferred)
            ? preferred
            : kind == 1 && stages.isNotEmpty
            ? 'Scène'
            : 'Standard',
        'scene': defaultStageId(original, stages, saved['scene']),
        'side': seatingSideNames.contains(saved['side'])
            ? saved['side']
            : 'Bas',
        'aisles': validAudienceAisleCount(saved['aisles'])
            ? saved['aisles'] ?? 0
            : 0,
        'angle': number(saved['angle'], 45).clamp(0, 75).toDouble(),
        'style': saved['style'],
      });
      controls.add(
        TextEditingController(
          text: goal == 0
              ? ''
              : metres
              ? (goal / 100).toString()
              : goal.toString(),
        ),
      );
    }
    var busy = false;
    String? error;
    Widget picker(
      String label,
      String current,
      List<String> options,
      ValueChanged<String> select, {
      bool glyph = false,
    }) => DropdownButtonFormField<String>(
      key: ValueKey('$label-$current'),
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final option in options)
          DropdownMenuItem(
            value: option,
            child: Row(
              children: [
                if (glyph) ...[_PlanGlyph(option), const SizedBox(width: 8)],
                Expanded(child: Text(option, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) select(v);
      },
    );
    final route = DialogRoute<Json>(
      context: context,
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          Widget editor(int index) {
            final r = requests[index], kind = r['kind'] as int;
            final list = r['models'] as List;
            final styles = switch (r['mode']) {
              'Scène' => audienceLayouts,
              'Oblique' => obliqueLayouts,
              'Parcours' => parcoursCirculations,
              _ => <String>[],
            };
            if (styles.isNotEmpty && !styles.contains(r['style'])) {
              r['style'] = styles.first;
            }
            final unit = kind != 2
                ? 'places'
                : r['metres'] == true
                ? 'mètres linéaires'
                : 'stands';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (scopes.isNotEmpty)
                      CheckboxListTile(
                        value: r['enabled'],
                        title: Text(r['label']),
                        onChanged: (v) =>
                            update(() => r['enabled'] = v == true),
                      ),
                    if (r['enabled'] == true) ...[
                      if (kinds.length > 1)
                        picker(
                          'Mobilier',
                          goalKinds[kind],
                          kinds.map((k) => goalKinds[k]).toList(),
                          (v) => update(() {
                            final k = goalKinds.indexOf(v);
                            r['kind'] = k;
                            r['models'] = matching(k);
                            r['mode'] = k == 1 && stages.isNotEmpty
                                ? 'Scène'
                                : 'Standard';
                            r['metres'] =
                                k == 2 &&
                                original['standUnit'] == standUnits.last;
                            r['max'] = false;
                            controls[index].clear();
                          }),
                        )
                      else
                        Text(goalKinds[kind]),
                      SwitchListTile(
                        title: const Text('Chercher la capacité maximale'),
                        value: r['max'],
                        onChanged: (v) => update(() => r['max'] = v),
                      ),
                      if (r['max'] != true)
                        TextField(
                          controller: controls[index],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Objectif en $unit',
                          ),
                        ),
                      if (modes(kind).length > 1)
                        _PlanChoices(
                          {for (final option in modes(kind)) option: option},
                          r['mode'],
                          (v) => update(() => r['mode'] = v),
                        ),
                      if (styles.isNotEmpty)
                        picker(
                          'Forme',
                          r['style'],
                          styles,
                          (v) => update(() => r['style'] = v),
                          glyph: r['mode'] != 'Parcours',
                        ),
                      if (kind == 0 &&
                          r['mode'] == 'Standard' &&
                          lotoStage(original) != null)
                        lotoDirectionPicker(
                          original,
                          lotoChoice(r),
                          (v) => update(() => r['lotoDirection'] = v),
                        ),
                      if (r['mode'] == 'Scène') ...[
                        DropdownButtonFormField<String>(
                          initialValue: r['scene'],
                          decoration: const InputDecoration(labelText: 'Scène'),
                          items: [
                            for (final s in stages)
                              DropdownMenuItem(
                                value: s['id'] as String,
                                child: Text(s['label']),
                              ),
                          ],
                          onChanged: (v) => update(() => r['scene'] = v),
                        ),
                        picker(
                          'Public par rapport à la scène',
                          r['side'],
                          seatingSideNames,
                          (v) => update(() => r['side'] = v),
                        ),
                        picker(
                          'Allées intérieures',
                          '${r['aisles']}',
                          List.generate(11, (i) => '$i'),
                          (v) => update(() => r['aisles'] = int.parse(v)),
                        ),
                      ],
                      if (r['mode'] == 'Oblique')
                        Row(
                          children: [
                            Text("Inclinaison ${number(r['angle']).round()}°"),
                            Expanded(
                              child: Slider(
                                value: r['angle'],
                                max: 75,
                                divisions: 75,
                                onChanged: (v) => update(() => r['angle'] = v),
                              ),
                            ),
                          ],
                        ),
                      if (kind == 1 && stages.isEmpty)
                        const Text(
                          'Ajoutez une zone de scène pour orienter les sièges vers elle.',
                        ),
                      ExpansionTile(
                        title: Text("${list.length} modèle(s) autorisé(s)"),
                        children: [
                          for (final m in models.where(
                            (t) => goalKind(original, t) == kind,
                          ))
                            CheckboxListTile(
                              value: list.contains(m['id']),
                              title: Text(
                                "${m['name']} · limite ${m['limit']}",
                              ),
                              onChanged: (v) => update(() {
                                if (v == true) {
                                  list.add(m['id']);
                                } else {
                                  list.remove(m['id']);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          return PopScope(
            canPop: !busy,
            child: KeyboardDialog(
              title: const Text('Disposer selon un objectif'),
              content: SizedBox(
                width: 570,
                height: wizardPageHeight,
                child: SingleChildScrollView(
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      children: [
                        const Text(
                          'Les objectifs chiffrés passent en premier. Les autres espaces se partagent le stock restant dans l’ordre affiché. Le mobilier libre en trop retourne au stock après validation.',
                        ),
                        for (var i = 0; i < requests.length; i++) editor(i),
                        const Text(
                          'La capacité maximale est une estimation selon les essais de disposition et les réglages de confort.',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: Theme.of(c).colorScheme.error),
                  ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(c),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          update(() {
                            error = null;
                            busy = true;
                          });
                          try {
                            final chosen = <Json>[];
                            for (var i = 0; i < requests.length; i++) {
                              final r = requests[i];
                              if (r['enabled'] != true) continue;
                              final value = double.tryParse(
                                controls[i].text.replaceAll(',', '.'),
                              );
                              final factor = r['metres'] == true ? 100 : 1;
                              if (r['max'] != true &&
                                  (value == null ||
                                      !value.isFinite ||
                                      value <= 0 ||
                                      value > 10000 ||
                                      ((value * factor).round() -
                                                  value * factor)
                                              .abs() >
                                          .00001)) {
                                throw FormatException(
                                  "${r['label']} · Indiquez un objectif entier de 1 à 10 000 ou un métrage de 0,01 à 10 000 m.",
                                );
                              }
                              r['goal'] = r['max'] == true
                                  ? 0
                                  : (value! * factor).round();
                              chosen.add(r);
                            }
                            if (chosen.isEmpty) {
                              throw const FormatException(
                                'Cochez au moins un espace.',
                              );
                            }
                            final output = await _placementDialog(
                              c,
                              'Comparaison des dispositions…',
                              'goals',
                              original,
                              args: {'requests': chosen},
                            );
                            if (!mounted || !c.mounted || output == null) {
                              return;
                            }
                            final result = output['project'] as Json;
                            update(() => busy = false);
                            if (await reviewLayout(
                                  result,
                                  reports: rows(output, 'reports'),
                                ) &&
                                c.mounted) {
                              Navigator.pop(c, result);
                            }
                          } catch (e) {
                            if (c.mounted) {
                              update(() => error = operationError(e));
                            }
                          } finally {
                            if (c.mounted) update(() => busy = false);
                          }
                        },
                  child: const Text('Voir le résultat'),
                ),
              ],
            ),
          );
        },
      ),
    );
    try {
      final result = await Navigator.of(context).push(route);
      if (!mounted || result == null || planReadOnly) return;
      if (jsonEncode(p!) != jsonEncode(original)) {
        toast('Le plan a changé. Relancez le calcul.');
        return;
      }
      change(() {
        p!.clear();
        p!.addAll(result);
        selected = null;
        selectedTables.clear();
        selectedObjects.clear();
      }, reason: 'Avant disposition automatique');
    } finally {
      await route.completed;
      for (final input in controls) {
        input.dispose();
      }
    }
  }
}

class _TableTrial extends StatefulWidget {
  const _TableTrial(this.project, this.model, this.available, this.seats);
  final Json model;
  final int available, seats;
  final Json project;
  @override
  State<_TableTrial> createState() => _TableTrialState();
}

class _TableTrialState extends State<_TableTrial> {
  late final inputs = [
    max(number(widget.model['w']), number(widget.model['h'])).toString(),
    min(number(widget.model['w']), number(widget.model['h'])).toString(),
    widget.seats.toString(),
    '',
  ].map((v) => TextEditingController(text: v)).toList();
  late bool maximum = inputs.last.text.isEmpty;
  bool busy = false;
  Json? result;
  String? error;
  @override
  void dispose() {
    for (final c in inputs) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run() async {
    setState(() {
      busy = true;
      result = null;
      error = null;
    });
    try {
      double metres(int i) =>
          double.tryParse(inputs[i].text.replaceAll(',', '.')) ?? 0;
      final data = await _placementDialog(
        context,
        'Simulation en cours…',
        'trial',
        widget.project,
        args: {
          'length': metres(0),
          'width': metres(1),
          'seats': int.tryParse(inputs[2].text) ?? 0,
          'goal': maximum ? null : int.tryParse(inputs.last.text) ?? 0,
          'stock': widget.available,
        },
      );
      if (mounted) {
        setState(() => result = data);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Calcul impossible. Vérifiez les dimensions de la salle.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = result;
    final n = data == null ? 0 : rows(data, 'tables').length;
    final seats = data?['places'] as int? ?? 0;
    final goal = maximum ? 0 : int.tryParse(inputs.last.text) ?? 0;
    return AlertDialog(
      title: const Text('Simuler des tables avec assises'),
      content: SizedBox(
        width: 660,
        height: wizardPageHeight,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "${widget.model['name']} · ${widget.available} table(s) disponibles. Cet essai garde le mobilier en place et compte les places supplémentaires.",
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < (maximum ? 3 : 4); i++)
                    SizedBox(
                      width: 145,
                      child: TextField(
                        controller: inputs[i],
                        readOnly: i < 3,
                        enabled: !busy,
                        onChanged: (_) => setState(() {
                          result = null;
                          error = null;
                        }),
                        decoration: InputDecoration(
                          labelText: [
                            'Longueur (m)',
                            'Largeur (m)',
                            'Places par table',
                            'Places à ajouter',
                          ][i],
                        ),
                      ),
                    ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: maximum,
                title: const Text('Chercher la capacité maximale'),
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        maximum = v!;
                        result = null;
                        error = null;
                      }),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (data != null) ...[
                if (data['pendingMobility'] > 0)
                  Text(
                    "${data['pendingMobility']} personne(s) à mobilité réduite restent à placer.",
                  ),
                Text(
                  '$n table(s) · $seats places${goal > seats
                      ? " · Il manque ${goal - seats} places"
                      : goal > 0
                      ? " · Objectif atteint"
                      : ""}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 240,
                  width: double.infinity,
                  child: CustomPaint(painter: _TrialPlan(data)),
                ),
                const Text(
                  'En vert, tables simulées. En gris, éléments conservés. Seules les places simulées sont comptées.',
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'Estimation en rangées avec assises sur les longs côtés. Les besoins de mobilité des réservations sont pris en compte.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
        FilledButton(
          onPressed: busy ? null : run,
          child: const Text('Calculer'),
        ),
      ],
    );
  }
}

class _TrialPlan extends CustomPainter {
  _TrialPlan(this.data);
  final Json data;
  @override
  void paint(Canvas canvas, Size size) {
    final room = data['room'] as Json;
    final w = number(room['width']), h = number(room['height']);
    final scale = min(size.width / w, size.height / h);
    canvas.save();
    canvas.translate(
      (size.width - w * scale) / 2,
      (size.height - h * scale) / 2,
    );
    canvas.scale(scale);
    final polygon = roomPolygon(room);
    final path = Path();
    if (polygon.isEmpty) {
      path.addRect(Rect.fromLTWH(0, 0, w, h));
    } else {
      path.addPolygon([for (final pt in polygon) Offset(pt.x, pt.y)], true);
    }
    canvas.drawPath(path, Paint()..color = const Color(0xffe6f0ee));
    canvas.clipPath(path);
    for (final key in ['base', 'tables']) {
      for (final t in rows(data, key)) {
        final a = number(t['w']), b = number(t['h']);
        canvas.save();
        canvas.translate(number(t['x']) + a / 2, number(t['y']) + b / 2);
        canvas.rotate(number(t['angle']) * pi / 180);
        final rect = Rect.fromLTWH(-a / 2, -b / 2, a, b);
        final paint = Paint()
          ..color = key == 'tables' ? Colors.teal : Colors.blueGrey.shade300;
        if (t['shape'] == 'cercle') {
          canvas.drawOval(rect, paint);
        } else {
          canvas.drawRect(rect, paint);
          canvas.drawRect(
            rect,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1 / scale,
          );
        }
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrialPlan old) => old.data != data;
}
