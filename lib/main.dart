import 'package:flutter/foundation.dart' show listEquals;

import 'keyboard_dialog.dart';
import 'comfort_profiles.dart';
import 'door_plan_painter.dart';
import 'door_signs.dart';
import 'event_setup.dart';
import 'event_intent.dart';
import 'furniture_preparation.dart';

import 'dart:async';
import 'dart:convert';

import 'app_version.dart';
import 'event_icons.dart';
import 'github_updates.dart';
import 'external_links.dart';
import 'event_backup.dart';
import 'backup_merge.dart';
import 'import_jobs.dart';
import 'native_storage_checks.dart';
import 'atomic_file.dart';

import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart'
    show DragStartBehavior, kPrimaryMouseButton, kMiddleMouseButton;

import 'domain.dart';
import 'plan_tools.dart';
import 'magnetism.dart';
import 'plan_marker.dart';
import 'parcours.dart';
import 'parcours_painter.dart';
import 'parcours_snapshot.dart';

import 'package:flutter/services.dart';

import 'storage.dart';
import 'room_library.dart';
import 'room_preview.dart';
import 'room_3d.dart';
import 'goal_layout.dart';
import 'import_safety.dart' show readImportFile;
import 'exports.dart';
import 'csv_example.dart';
import 'csv_delta.dart';
import 'file_dialogs.dart';

part 'mixed_furniture_ui.dart';
part 'plan_workspace_ui.dart';
part 'organizer_features_ui.dart';
part 'plan_annotations_ui.dart';
part 'plan_rotation_ui.dart';
part 'layout_areas_ui.dart';
part 'recovery_ui.dart';
part 'beginner_ui.dart';
part 'planning_hub.dart';
part 'rooms_ui.dart';
part 'goal_ui.dart';
part 'placement_job.dart';
part 'placement_review_ui.dart';
part 'room_inventory_ui.dart';
part 'plan_variants.dart';
part 'tool_control.dart';
part 'layout_help_ui.dart';
part 'organizer_cards.dart';

Json arrangeProject(Json project) {
  arrangeSelection(project);
  return project;
}

Future<Json> arrangeInBackground(Json project) =>
    Isolate.run(() => arrangeProject(project));

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  if (args.length == 2 && args.first == '--smoke-test') {
    try {
      if (args[1].replaceAll('\\', '/').split('/').last ==
          'transaction-worker') {
        await interruptedStorageWorker(args[1]);
        return;
      }
      await store.open(path: args[1]);
      final sample = demoProject();
      sample['attendanceTarget'] = 25;
      sample['joining'] = 'Petits côtés';
      arrange(sample);
      final added = addFurniture(sample, [
        rows(sample, 'types').first,
      ], all: true);
      allocate(sample);
      final summary = allocationSummary(sample);
      if (added.remaining != 0 || summary['remaining'] != 0) {
        throw StateError(
          'Mobilier ou groupes non placés dans la démonstration native',
        );
      }
      await store.save(sample);
      final restored = await store.load();
      validateProject(restored.first);
      final restoredTables = tableAssignments(restored.first);
      final restoredTotal = restoredTables.fold<int>(
        0,
        (s, t) => s + (t['occupied'] as int),
      );
      if (restoredTotal != summary['assigned']) {
        throw StateError(
          'Désaccord entre compteurs tables et bilan enregistré',
        );
      }
      await exportPdf(restored.first, '${args[1]}/runtime-plan.pdf');
      final market = newProject('Marché fictif — test natif');
      market['room'].addAll({'width': 18.0, 'height': 12.0});
      market['activity'] = 'Marché de Noël';
      market['mealService'] = 'Non';
      market['arrangementMode'] = 'Parcours';
      market['parcoursSettings'] = {
        'orientation': 'Automatique',
        'closure': 'À l’extérieur',
        'exhibitorGap': 1.2,
      };
      final template = tables(demoProject()).first;
      market['items'] = <Json>[
        for (var i = 0; i < 20; i++)
          {
            ...clone(template),
            'id': 'native-parcours-$i',
            'label': 'T${i + 1}',
            'fixed': false,
          },
        {
          'id': 'native-entry',
          'label': 'Entrée',
          'kind': 'entry',
          'shape': 'rectangle',
          'fixed': false,
          'x': 0.0,
          'y': 0.0,
          'w': .6,
          'h': .6,
        },
        {
          'id': 'native-exit',
          'label': 'Sortie',
          'kind': 'exit',
          'shape': 'rectangle',
          'fixed': false,
          'x': 17.4,
          'y': 11.4,
          'w': .6,
          'h': .6,
        },
        {
          'id': 'native-bar',
          'kind': 'zone',
          'shape': 'rectangle',
          'fixed': false,
          'label': 'Bar fictif',
          'x': 8.0,
          'y': 4.0,
          'w': 2.0,
          'h': 2.0,
          'zoneFill': 'Hachures',
          'zoneColor': 'Bleu',
          'parcoursAccess': 'À desservir',
        },
      ];
      if (arrange(market) != 0 || parcoursWarnings(market).isNotEmpty) {
        throw StateError('Parcours natif incomplet');
      }
      await store.save(market);
      final restoredMarket = (await store.load()).firstWhere(
        (event) => event['id'] == market['id'],
      );
      validateProject(restoredMarket);
      if (!parcoursCurrent(restoredMarket)) {
        throw StateError('Parcours non conservé en base');
      }
      if ((restoredMarket['parcoursPlan']['services'] as List).isEmpty) {
        throw StateError('Bar non desservi dans le test natif');
      }
      await exportPdf(restoredMarket, '${args[1]}/runtime-parcours.pdf');
      final imposed = clone(market);
      imposed['id'] = 'native-imposed';
      imposed['label'] = 'Parcours imposé fictif';
      imposed['wallSupport'] = 'Tous les murs';
      imposed['parcoursSettings'] = {
        'orientation': 'Horizontale',
        'closure': 'À l’extérieur',
        'exhibitorGap': 1.2,
        'imposedLoop': true,
      };
      imposed['items'] = <Json>[
        for (var i = 0; i < 42; i++)
          {
            ...clone(template),
            'id': 'imposed-$i',
            'label': 'T${i + 1}',
            'fixed': false,
          },
        clone(rows(market, 'items').firstWhere((i) => i['kind'] == 'entry')),
      ];
      final computed = await arrangeInBackground(imposed);
      if (parcoursWarnings(computed).isNotEmpty ||
          !tables(computed).any((t) => t['parcoursRole'] == 'spine')) {
        throw StateError('Boucle imposée native invalide');
      }
      await store.save(computed);
      final restoredImposed = (await store.load()).firstWhere(
        (e) => e['id'] == 'native-imposed',
      );
      validateProject(restoredImposed);
      if (!parcoursCurrent(restoredImposed)) {
        throw StateError('Boucle imposée non conservée en base');
      }
      await exportPdf(restoredImposed, '${args[1]}/runtime-imposed.pdf');
      final mixed = newProject('Mobilier mixte fictif — test natif');
      mixed['room'].addAll({'width': 16.0, 'height': 14.0});
      mixed['mealService'] = 'Non';
      mixed['comfort'] = {...comfortableDefaults(mixed), 'wallGap': .45};
      mixed['items'] = <Json>[
        {
          'id': 'scene',
          'kind': 'zone',
          'shape': 'rectangle',
          'label': 'Scène fictive',
          'x': 5.0,
          'y': 0.0,
          'w': 6.0,
          'h': 1.0,
          'fixed': true,
        },
        for (var i = 0; i < 12; i++)
          {
            ...clone(template),
            'id': 'seat-$i',
            'kind': 'chair',
            'shape': 'chaise',
            'label': 'Chaise ${i + 1}',
            'w': .5,
            'h': .5,
            'capacity': 1,
            'fixed': false,
          },
        for (var i = 0; i < 2; i++)
          {
            ...clone(template),
            'id': 'stand-$i',
            'label': 'Stand ${i + 1}',
            'usage': furnitureUses[1],
            'x': 2.0 + i * 1.8,
            'y': 11.0,
          },
      ];
      final stand = {
        ...clone(rows(demoProject(), 'groups').first),
        'id': 'native-stand',
        'name': 'Exposant fictif',
        'count': 1,
        'alloc': <Json>[],
        'bookingKind': assignmentModes[1],
        'standUnit': standUnits[1],
        'requestedTables': 1,
        'requestedMetres': 3.0,
        'shareTable': 'Oui',
        'standAlloc': <Json>[],
      };
      mixed['groups'] = <Json>[stand];
      if (arrangeAudience(mixed, {
            'scene': 'scene',
            'side': 'Bas',
            'layout': audienceLayouts[2],
            'opening': 90.0,
            'leftAngle': 45.0,
            'rightAngle': 45.0,
          }) !=
          0) {
        throw StateError('Sièges non disposés');
      }
      allocate(mixed);
      validateProject(mixed);
      await store.save(mixed);
      final restoredMixed = (await store.load()).firstWhere(
        (e) => e['id'] == mixed['id'],
      );
      validateProject(restoredMixed);
      if (number(standSummary(restoredMixed)['assignedMetres']) != 3 ||
          (rows(restoredMixed, 'groups').single['standAlloc'] as List).length !=
              2) {
        throw StateError('Métrage non conservé en base');
      }
      await exportPdf(restoredMixed, '${args[1]}/runtime-mixed.pdf');
      await verifyInterruptedStorage(args[1]);
      await File('${args[1]}/runtime-report.json').writeAsString(
        jsonEncode({
          'sqlite': restored.length == 1,
          'interruptedTransactionRecovery': true,
          'tables': tables(sample).length,
          'groups': rows(sample, 'groups').length,
          'pdf': true,
          'joining': sample['joining'],
          'batchAdded': added.placed,
          'batchRemaining': added.remaining,
          'participantsAssigned': summary['assigned'],
          'perTable': {
            for (final t in restoredTables) t['label']: t['occupied'],
          },
          'countersMatchSummary': true,
          'workspaceCounters': workspaceStats(restored.first),
          'mixedFurnitureNative': true,
          'parcoursNative': true,
          'imposedLoopNative': true,
          'parcoursTables': tables(restoredMarket).length,
        }),
      );
      await store.close();
      exit(0);
    } catch (e) {
      await File('${args[1]}/runtime-error.txt').writeAsString('$e');
      exit(1);
    }
  }
  try {
    await store.open(
      path: args.length == 2 && args.first == '--ui-test' ? args[1] : null,
    );
    runApp(
      Tableo(
        store: store,
        updateService: args.contains('--ui-test')
            ? null
            : GithubUpdateService(
                repository: githubRepository,
                installedVersion: appVersion,
              ),
      ),
    );
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelectableText('Ouverture du stockage impossible : $e'),
          ),
        ),
      ),
    );
  }
}

class Tableo extends StatefulWidget {
  final Future<Json> Function(Json)? arrangementRunner;
  final Store store;
  final FileDialogs? fileDialogs;
  final UpdateService? updateService;
  final LinkOpener? linkOpener;
  const Tableo({
    super.key,
    required this.store,
    this.arrangementRunner,
    this.fileDialogs,
    this.updateService,
    this.linkOpener,
  });
  @override
  State<Tableo> createState() => _TableoState();
}

class _TableoState extends State<Tableo> {
  late bool darkMode;
  bool savingTheme = false;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  @override
  void initState() {
    super.initState();
    darkMode = widget.store.darkMode;
  }

  Future<void> toggleTheme() async {
    if (savingTheme) return;
    final previous = darkMode;
    setState(() {
      darkMode = !darkMode;
      savingTheme = true;
    });
    try {
      await widget.store.saveDarkMode(darkMode);
    } catch (_) {
      if (!mounted) return;
      setState(() => darkMode = previous);
      messenger.currentState?.showSnackBar(
        const SnackBar(
          content: Text('Le choix du thème n’a pas pu être enregistré.'),
        ),
      );
    } finally {
      if (mounted) setState(() => savingTheme = false);
    }
  }

  Future<void> changePalette(bool value) async {
    try {
      await widget.store.savePalette(value);
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('Impossible de mémoriser le thème.')),
      );
    }
  }

  ColorScheme logoScheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: dark ? const Color(0xff7183a0) : const Color(0xff214bff),
      brightness: brightness,
    );
    if (dark) {
      return scheme.copyWith(
        surface: const Color(0xff171c26),
        surfaceContainerLowest: const Color(0xff121620),
        surfaceContainerLow: const Color(0xff1e2531),
        surfaceContainer: const Color(0xff242c39),
        surfaceContainerHigh: const Color(0xff2b3443),
        surfaceContainerHighest: const Color(0xff323c4c),
        onSurface: const Color(0xffe2e6ef),
        onSurfaceVariant: const Color(0xffbbc4d2),
        outlineVariant: const Color(0xff424d60),
        primary: const Color(0xffa0bddb),
        onPrimary: const Color(0xff142638),
        primaryContainer: const Color(0xff30445c),
        onPrimaryContainer: const Color(0xffe0ebf9),
        secondaryContainer: const Color(0xff44425e),
        onSecondaryContainer: const Color(0xffefecfa),
        secondary: const Color(0xffbdb8d5),
      );
    }
    return scheme.copyWith(
      primary: const Color(0xff163fc5),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xffd5efff),
      onPrimaryContainer: const Color(0xff082877),
      secondaryContainer: const Color(0xffe6dfff),
      onSecondaryContainer: const Color(0xff341085),
      secondary: const Color(0xff5925bb),
      surface: const Color(0xfff8faff),
    );
  }

  ThemeData appTheme(Brightness brightness) => ThemeData(
    colorScheme: widget.store.logoPalette
        ? logoScheme(brightness)
        : ColorScheme.fromSeed(
            seedColor: const Color(0xff176b64),
            brightness: brightness,
          ),
    useMaterial3: true,
    scaffoldBackgroundColor: widget.store.logoPalette
        ? logoScheme(brightness).surface
        : brightness == Brightness.dark
        ? const Color(0xff141c19)
        : const Color(0xfff3f5f4),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Sallunio',
    scaffoldMessengerKey: messenger,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
    home: Home(
      arrangementRunner: widget.arrangementRunner,
      store: widget.store,
      fileDialogs: widget.fileDialogs,
      updateService: widget.updateService,
      linkOpener: widget.linkOpener,
      darkMode: darkMode,
      onPalette: changePalette,
      onToggleTheme: savingTheme ? null : toggleTheme,
    ),
  );
}

class Home extends StatefulWidget {
  final Future<Json> Function(Json)? arrangementRunner;
  final Store store;
  final FileDialogs? fileDialogs;
  final UpdateService? updateService;
  final LinkOpener? linkOpener;
  final bool darkMode;
  final ValueChanged<bool>? onPalette;
  final VoidCallback? onToggleTheme;
  const Home({
    super.key,
    required this.store,
    this.arrangementRunner,
    this.fileDialogs,
    this.updateService,
    this.linkOpener,
    this.darkMode = false,
    this.onPalette,
    this.onToggleTheme,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  void refreshMixed(VoidCallback action) => setState(action);
  Widget themeButton() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PopupMenuButton<bool>(
        tooltip: 'Choisir les couleurs',
        icon: const Icon(Icons.palette_outlined),
        onSelected: widget.onPalette,
        itemBuilder: (_) => [
          for (final logo in [false, true])
            CheckedPopupMenuItem<bool>(
              value: logo,
              checked: logo == widget.store.logoPalette,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    color: logo ? const Color(0xff345cff) : Colors.teal,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(logo ? 'Sallunio' : 'Classique')),
                ],
              ),
            ),
        ],
      ),
      IconButton(
        tooltip: widget.darkMode
            ? 'Passer au mode clair'
            : 'Passer au mode sombre',
        onPressed: widget.onToggleTheme,
        icon: Icon(
          widget.darkMode
              ? Icons.dark_mode_outlined
              : Icons.light_mode_outlined,
        ),
      ),
    ],
  );

  Color surfaceFor(Color light, {bool elevated = false}) => widget.darkMode
      ? elevated
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Theme.of(context).colorScheme.surfaceContainerLow
      : light;
  List<Json> projects = [];
  Json? p;
  String? selected;
  final dragOrigins = <String, Json>{};
  final dragPreview = ValueNotifier(Offset.zero);
  Offset dragPointerOrigin = Offset.zero;
  bool dragAnnotationLabel = false;
  bool dragUsesLiveGeometry = true;
  Json? rectangleDragItem;
  bool rectangleLabelDrag = false;
  Offset rectanglePointerOrigin = Offset.zero;
  bool magnetismEnabled = true;
  bool get snapActive =>
      magnetismEnabled && !HardwareKeyboard.instance.isAltPressed;
  double get snapThreshold =>
      min(.14, 8 / (planScale * transform.value.getMaxScaleOnAxis()));
  bool toolNamesVisible = false;
  bool advancedMenuOpen = false;
  bool preparingFurniture = false;
  void closeAdvancedTools() {
    if (advancedMenuOpen) {
      advancedMenuOpen = false;
      Navigator.pop(context);
    }
  }

  final dragSnap = ValueNotifier(const MagneticSnap());
  final toolbarScroll = ScrollController();
  Json? resizeOrigin;
  Offset resizePointerOrigin = Offset.zero;
  final geometryPreview = ValueNotifier(0);
  int page = 0;
  bool saving = false;
  bool arranging = false, arrangementDialogOpen = false;
  bool loaded = false;
  int pendingWrites = 0;
  String status = 'Chargement…';
  String? loadError;
  final unsavedEvents = <String, Json>{};
  final undo = <Json>[], redo = <Json>[];
  final transform = TransformationController();
  final cursorPosition = ValueNotifier<Offset?>(null);
  bool showPlaceLabels = false, showLegend = true;
  String? hiddenConflictId;
  bool showSeatSpace = false;
  bool showDoorSwings = true, showDoorClearance = false;
  bool focusPlan = false, focusTools = false, focusBarBottom = false;
  final variantLabels = <(String, String), (String, String)>{};
  String? variantStamp;
  String? activePlanLabel;
  bool? countersExpanded;
  double planScale = 1;
  Offset planOrigin = Offset.zero;
  final selectedTables = <String>{};
  final selectedObjects = <String>{};
  bool removingSelection = false;
  bool reorderingEvents = false;
  bool multiSelect = false, moveAssembly = false, measuring = false;
  String planFilter = 'Toutes les tables';
  String reservationFilter = 'Toutes';
  bool selectRectangle = true;
  int? viewPanPointer;
  int? exteriorSelectionPointer;
  final spacePan = ValueNotifier(false);
  bool panMode = false;
  final rectangleTooltip = ValueNotifier('');
  Offset? selectionStart, selectionEnd;
  final selectionRectangle = ValueNotifier<Rect?>(null);
  String? reviewStamp;
  final exportedPlans = <String, int>{};
  _PlanReview? cachedReview;
  _PlanReview planReview() {
    final stamp = jsonEncode(p);
    if (reviewStamp != stamp || cachedReview == null) {
      cachedReview = _PlanReview(p!);
      reviewStamp = stamp;
    }
    return cachedReview!;
  }

  Set<String> selectionBase = {};
  Offset? measureStart, measureEnd;
  Set<String> draggingTables = {};
  bool dragBlocked = false;

  final planCanvasSurfaceKey = GlobalKey();
  _PlanRotationDrag? rotationDrag;
  bool rotationMode = false;
  String? rotationSelectionKey;
  bool get rotationModeActive =>
      rotationMode &&
      rotationSelectionKey == (selectedPlanIds().toList()..sort()).join('|');
  bool additiveClick = false;
  void selectOnlyPlanItem(Json item) {
    rotationMode = false;
    rotationSelectionKey = null;
    selected = item['id'];
    selectedObjects
      ..clear()
      ..add(item['id'] as String);
    selectedTables.clear();
    if (isSeatingFurniture(item)) selectedTables.add(item['id'] as String);
  }

  void selectPlanItem(Json item, {bool? additive, bool toggleHandles = false}) {
    final multiple = additive ?? HardwareKeyboard.instance.isControlPressed;
    var group = {item['id'] as String};
    if (moveAssembly && item['kind'] == 'table') {
      final geometry = planReview().geometry;
      group = tables(p!)
          .where((t) => geometry.sameAssembly(item, t))
          .map((t) => t['id'] as String)
          .toSet();
    }
    if (toggleHandles &&
        !multiple &&
        selectedPlanIds().contains(item['id']) &&
        selectedPlanIds().length > 1) {
      group = selectedPlanIds();
    }
    final same =
        selectedPlanIds().length == group.length &&
        group.every(selectedPlanIds().contains);
    final nextRotation =
        toggleHandles &&
            same &&
            !multiple &&
            !planReadOnly &&
            item['fixed'] != true
        ? !rotationModeActive
        : rotationModeActive && same && !multiple;
    setState(() {
      if (selected != item['id']) hiddenConflictId = null;
      rotationMode = nextRotation;
      rotationSelectionKey = (group.toList()..sort()).join('|');
      final remove = multiple && group.every(selectedObjects.contains);
      if (!multiple) {
        selectedObjects.clear();
        selectedTables.clear();
      }
      if (remove) {
        selectedObjects.removeAll(group);
        selectedTables.removeAll(group);
      } else {
        selectedObjects.addAll(group);
        selectedTables.addAll(
          group.where((id) => tables(p!).any((t) => t['id'] == id)),
        );
      }
      selected = remove
          ? (selectedObjects.isEmpty ? null : selectedObjects.last)
          : item['id'];
    });
  }

  List<Widget> objectResizeHandles(Json item, double scale) {
    return ['top-left', 'top-right', 'bottom-left', 'bottom-right'].map((
      corner,
    ) {
      final left = corner.contains('left'), top = corner.contains('top');
      final anchor = rotatedLocalPoint(
        item,
        Point(left ? 0.0 : number(item['w']), top ? 0.0 : number(item['h'])),
      );
      return Positioned(
        left: (number(item['x']) + anchor.x) * scale - 12,
        top: (number(item['y']) + anchor.y) * scale - 12,
        child: MouseRegion(
          cursor: left == top
              ? SystemMouseCursors.resizeUpLeftDownRight
              : SystemMouseCursors.resizeUpRightDownLeft,
          child: Tooltip(
            message: 'Redimensionner — Maj : conserver les proportions',
            child: GestureDetector(
              key: ValueKey('resize-${item['id']}-$corner'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (d) => startPlanResize(item, d.globalPosition, scale),
              onPanUpdate: (d) {
                final origin = resizeOrigin;
                if (origin == null || planReadOnly) return;
                final delta =
                    planPointer(d.globalPosition, scale) - resizePointerOrigin;
                dragSnap.value = resizePlanObject(
                  p!,
                  item,
                  origin,
                  delta.dx,
                  delta.dy,
                  !left,
                  !top,
                  magnetic: snapActive,
                  threshold: snapThreshold,
                  preserveAspect: HardwareKeyboard.instance.isShiftPressed,
                );
                geometryPreview.value++;
              },
              onPanEnd: (_) => finishPlanResize(),
              onPanCancel: finishPlanResize,
              child: SizedBox(
                width: 24,
                height: 24,
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: const Color(0xff1565c0),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  bool checkingUpdates = false;
  UpdateInfo? availableUpdate;
  Future<void> pending = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(releaseNavigationKey);
    enableCloseGuard();
    load();
    if (widget.updateService != null) checkForUpdates(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(releaseNavigationKey);
    _windowChannel.setMethodCallHandler(null);
    toolbarScroll.dispose();
    transform.dispose();
    cursorPosition.dispose();
    selectionRectangle.dispose();
    rectangleTooltip.dispose();
    spacePan.dispose();
    dragPreview.dispose();
    geometryPreview.dispose();
    dragSnap.dispose();
    super.dispose();
  }

  bool releaseNavigationKey(KeyEvent event) {
    if (event is KeyUpEvent && isNavigationKey(event.logicalKey)) {
      spacePan.value = panMode;
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) spacePan.value = panMode;
  }

  Future<void> load() async {
    if (unsavedEvents.isNotEmpty) {
      toast(
        'Enregistrer les modifications ou sauvegarder une copie avant de recharger les événements.',
      );
      return;
    }
    List<Json> list;
    try {
      list = await widget.store.load();
    } catch (error) {
      if (mounted) {
        setState(() {
          loadError = 'Les événements n’ont pas pu être ouverts. Les données existantes sont conservées.';
          loaded = true;
        });
      }
      return;
    }
    list.setAll(0, widget.store.orderedEvents(list));
    for (final event in list) {
      migrateEventSettings(event);
      if (widget.store.variantProjects.contains(event['id'])) {
        await resolveVariant(event);
      }
    }
    if (list.isEmpty &&
        widget.store.demoOnEmpty &&
        widget.store.loadIssues.isEmpty) {
      final d = demoProject();
      await saveSnapshot(clone(d));
      list.add(d);
    }
    if (mounted) {
      setState(() {
        projects = list;
        final previous = p?['id'];
        p = list.isEmpty
            ? null
            : list.firstWhere(
                (event) => event['id'] == previous,
                orElse: () => list.first,
              );
        if (previous != p?['id']) {
          selected = null;
          selectedObjects.clear();
          selectedTables.clear();
          undo.clear();
          redo.clear();
          transform.value = Matrix4.identity();
        }
        restorePlanView();
        loaded = true;
        loadError = widget.store.loadIssues.isEmpty
            ? null
            : '${widget.store.loadIssues.length} événement(s) illisible(s) conservé(s) dans les données. Vous pouvez récupérer une copie de secours ou importer une sauvegarde.';
        status = unsavedEvents.isEmpty
            ? 'Enregistré localement'
            : 'Modifications non enregistrées';
      });
    }
  }

  void checkpoint() {
    if (p == null) return;
    undo.add(clone(p!));
    if (undo.length > 40) undo.removeAt(0);
    redo.clear();
  }

  Future<void> persist() async {
    if (eventReadOnly) return;
    await saveSnapshot(clone(p!));
  }

  Future<void> saveSnapshot(
    Json snapshot, {
    Json? prior,
    String? reason,
  }) async {
    pendingWrites++;
    setState(() {
      saving = true;
      status = 'Enregistrement…';
    });
    pending = pending
        .then(
          (_) => prior != null && reason != null
              ? widget.store.saveWithHistory(snapshot, prior, reason)
              : widget.store.save(snapshot),
        )
        .then((_) {
          unsavedEvents.remove(snapshot['id']);
          if (mounted) {
            setState(() {
              pendingWrites--;
              saving = pendingWrites > 0;
              status = unsavedEvents.isNotEmpty
                  ? 'Modifications non enregistrées'
                  : saving
                  ? 'Enregistrement…'
                  : 'Enregistré localement';
            });
          }
        })
        .catchError((Object e) {
          unsavedEvents[snapshot['id'] as String] = snapshot;
          if (mounted) {
            setState(() {
              pendingWrites--;
              saving = pendingWrites > 0;
              status = 'Modifications non enregistrées';
            });
          }
        });
    await pending;
  }

  bool get eventReadOnly => p?['eventLocked'] == true;
  bool get planReadOnly => eventReadOnly || p?['planLocked'] == true;
  bool? routeVisibilityOverride;
  bool get routeVisible =>
      routeVisibilityOverride ?? (p?['showParcours'] != false);
  String protectedPlan(Json project) => jsonEncode({
    for (final key in [
      'room',
      'items',
      'joining',
      'wallSupport',
      'comfort',
      'aisle',
      'seatingSides',
      'parcoursSettings',
      'audienceSettings',
      'obliqueSettings',
      'layoutSelection',
      'layoutRoutes',
      'layoutGeneralSettings',
      'arrangementMode',
      'arrangementCorner',
      'lotoDirection',
      'arrangementAisle',
    ])
      key: project[key],
  });
  Future<void> toggleEventLock(Json event) async {
    await pending;
    if (!mounted) return;
    setState(() {
      event['eventLocked'] = event['eventLocked'] != true;
      if (event['id'] == p?['id']) {
        undo.clear();
        redo.clear();
      }
    });
    await saveSnapshot(clone(event));
  }

  void togglePlanLock() {
    if (eventReadOnly) return;
    setState(() {
      p!['planLocked'] = p!['planLocked'] != true;
      undo.clear();
      redo.clear();
    });
    persist();
  }

  void change(void Function() action, {String? reason}) {
    if (eventReadOnly) {
      toast('Événement verrouillé : lecture seule.');
      return;
    }
    final before = planReadOnly ? clone(p!) : null;
    checkpoint();
    final prior = undo.last;
    setState(() {
      action();
      if (before != null && protectedPlan(before) != protectedPlan(p!)) {
        p!.clear();
        p!.addAll(before);
        undo.removeLast();
        toast(
          'Plan verrouillé : déverrouiller le plan pour modifier le mobilier ou la disposition.',
        );
      }
      prunePlacePreferences(p!);
    });
    if (reason == null &&
        [
          'items',
          'groups',
          'types',
        ].any((k) => rows(prior, k).length > rows(p!, k).length)) {
      reason = 'Avant suppression';
    }
    saveSnapshot(
      clone(p!),
      prior: reason == null ? null : prior,
      reason: reason,
    );
  }

  Future<void> openExternalLink(Uri uri) async {
    try {
      await (widget.linkOpener ?? WindowsLinkOpener()).open(uri);
    } catch (error) {
      if (mounted) toast('Ouverture impossible : $error');
    }
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (checkingUpdates) return;
    setState(() => checkingUpdates = true);
    try {
      final service =
          widget.updateService ??
          GithubUpdateService(
            repository: githubRepository,
            installedVersion: appVersion,
          );
      final update = await service.check();
      if (!mounted) return;
      setState(() => availableUpdate = update);
      if (!silent) {
        if (update == null) {
          toast('Votre version est à jour.');
        } else {
          await updateDetails(update);
        }
      }
    } catch (error) {
      if (mounted && !silent) {
        toast('Vérification des mises à jour impossible : $error');
      }
    } finally {
      if (mounted) setState(() => checkingUpdates = false);
    }
  }

  Future<void> updateDetails(UpdateInfo update) => showDialog<void>(
    context: context,
    builder: (c) => KeyboardDialog(
      title: Text('Sallunio ${update.version} est disponible'),
      content: const SizedBox(
        width: 500,
        child: Text(
          'Les changements sont présentés en français sur GitHub. La nouvelle version s’utilise dans son propre dossier ; vos événements restent dans votre dossier personnel Windows. La vérification ne transmet aucune donnée des événements.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Fermer'),
        ),
        TextButton(
          onPressed: () => openExternalLink(update.changelogUrl),
          child: const Text('Voir les changements'),
        ),
        FilledButton(
          onPressed: () => openExternalLink(update.releaseUrl),
          child: const Text('Télécharger sur GitHub'),
        ),
      ],
    ),
  );

  Widget versionMenu() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Version $appVersionLabel', style: TextStyle(fontSize: 12)),
      const SizedBox(width: 8),
      if (availableUpdate != null)
        TextButton(
          onPressed: () => updateDetails(availableUpdate!),
          child: Text('Mise à jour ${availableUpdate!.version}'),
        ),
      PopupMenuButton<String>(
        tooltip: 'Version et mises à jour',
        onSelected: (value) {
          if (value == 'check') checkForUpdates();
          if (value == 'history') {
            final url =
                (widget.updateService ??
                        GithubUpdateService(
                          repository: githubRepository,
                          installedVersion: appVersion,
                        ))
                    .changelogUrl;
            if (url != null) openExternalLink(url);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'check',
            enabled: !checkingUpdates,
            child: Text(
              checkingUpdates ? 'Vérification…' : 'Vérifier les mises à jour',
            ),
          ),
          PopupMenuItem(
            value: 'history',
            enabled:
                (widget.updateService ??
                        GithubUpdateService(
                          repository: githubRepository,
                          installedVersion: appVersion,
                        ))
                    .changelogUrl !=
                null,
            child: const Text('Journal des changements (GitHub)'),
          ),
        ],
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text('Mises à jour', style: TextStyle(fontSize: 12)),
        ),
      ),
    ],
  );

  void toast(String text, {VoidCallback? details}) {
    final messenger = ScaffoldMessenger.of(context);
    final aboveTools = focusPlan && focusBarBottom && page == 0;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: aboveTools ? SnackBarBehavior.floating : null,
        margin: aboveTools ? const EdgeInsets.fromLTRB(12, 4, 12, 72) : null,
        content: Text(text),
        persist: false,
        duration: const Duration(seconds: 6),
        showCloseIcon: true,
        action: details == null
            ? null
            : SnackBarAction(label: 'Détails', onPressed: details),
      ),
    );
  }

  Future<bool> confirm(String title, String detail, {Widget? preview}) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => KeyboardDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: preview == null
                ? Text(detail)
                : SizedBox(
                    width: 480,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [preview, Text(detail)],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> ask(
    String title,
    String initial, {
    String label = 'Valeur',
    FileRequest? browse,
  }) async {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text(title),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(labelText: label),
                ),
                if (browse != null)
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final path =
                            await (widget.fileDialogs ?? WindowsFileDialogs())
                                .choose(
                                  FileRequest(
                                    title: browse.title,
                                    initialPath: controller.text,
                                    extension: browse.extension,
                                    description: browse.description,
                                    save: browse.save,
                                  ),
                                );
                        if (!c.mounted) return;
                        if (path != null) {
                          Navigator.pop(
                            c,
                            browse.save
                                ? withExtension(path, browse.extension)
                                : path,
                          );
                        }
                      } catch (e) {
                        if (c.mounted) {
                          await showDialog<void>(
                            context: c,
                            builder: (errorContext) => KeyboardDialog(
                              title: const Text('Fichier inaccessible'),
                              content: Text('$e'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(errorContext),
                                  child: const Text('Fermer'),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.folder_open),
                    label: Text(
                      browse.save
                          ? 'Parcourir • Enregistrer sous'
                          : 'Parcourir • Ouvrir',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isNotEmpty) {
                  Navigator.pop(
                    c,
                    browse?.save == true
                        ? withExtension(
                            controller.text.trim(),
                            browse!.extension,
                          )
                        : controller.text.trim(),
                  );
                }
              },
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
  }

  Widget stageGapSuggestions(
    TextEditingController controller,
    ValueChanged<String> onPick,
  ) {
    const presets = {
      'Sans passage': 0.0,
      'Étroit': 0.9,
      'Confortable': 1.2,
      'Élargi': 1.4,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final option in presets.entries)
                  ChoiceChip(
                    key: ValueKey('stage-gap-${option.value}'),
                    showCheckmark: false,
                    label: Text(
                      '${option.key} · ${option.value == 0 ? "0" : option.value.toStringAsFixed(2).replaceAll(".", ",")} m',
                    ),
                    selected: number(value.text, -1) == option.value,
                    onSelected: (_) {
                      final text = option.value == 0
                          ? '0'
                          : option.value
                                .toStringAsFixed(2)
                                .replaceAll('.', ',');
                      controller.text = text;
                      onPick(text);
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Repères pour des bouts de table sans chaise. Pour un accès PMR, vérifiez la largeur libre et les manœuvres sur place. 90 cm ne garantissent pas un accès adapté.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<Json?> form(
    String title,
    Json initial,
    Map<String, String> labels, {
    Map<String, List<String>> choices = const {},
    Set<String> numeric = const {},
    Set<String> integer = const {},
    void Function(Json, String)? onChoiceChanged,
    bool autoObjectLabel = false,
    Set<String> multiline = const {},
    bool Function(Json, String)? fieldVisible,
    Map<String, String> choiceLabels = const {},
    Widget? extraContent,
    Widget? Function(Json)? contextualContent,
    Set<String> radioChoices = const {},
    Set<String> advancedFields = const {},
    bool bookingForm = false,
    Widget Function(Json)? preferenceSection,
    Widget? individualSection,
    String Function(Json, String, String)? fieldLabel,
    String? Function(Json)? validate,
    String cancelLabel = 'Annuler',
    bool eventWizard = false,
  }) async {
    final controls = {
      for (final k in labels.keys)
        k: TextEditingController(text: '${initial[k] ?? ''}'),
    };
    final values = {...initial};
    final fieldFocus = {for (final k in labels.keys) k: FocusNode()};
    final validationMessage = GlobalKey();
    var labelModified = false;
    var stageChanged = false;
    String? error;
    String? errorField;
    void rejectField(String key, String message, StateSetter update) {
      update(() {
        error = message;
        errorField = key;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        fieldFocus[key]?.requestFocus();
        final fieldContext = fieldFocus[key]?.context;
        if (fieldContext != null) {
          Scrollable.ensureVisible(
            fieldContext,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
    }

    final route = DialogRoute<Json>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          Widget renderField(MapEntry<String, String> e) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: e.key == 'doorPmr'
                ? CheckboxListTile(
                    key: const ValueKey('door-pmr'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(e.value),
                    subtitle: const Text(
                      'Réserver la largeur d’allée PMR devant cette porte, même sans réservation.',
                    ),
                    value: values[e.key] == 'Oui',
                    onChanged: (v) =>
                        update(() => values[e.key] = v == true ? 'Oui' : 'Non'),
                  )
                : e.key == 'stage'
                ? CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(e.value),
                    subtitle: const Text(
                      'Les tables du loto et les sièges du spectacle seront orientés par rapport à cette zone. Elle remplacera la scène précédente.',
                    ),
                    value: values['stage'] == 'Oui',
                    onChanged: (v) => update(() {
                      stageChanged = true;
                      values['stage'] = v == true ? 'Oui' : 'Non';
                      if (autoObjectLabel && v == true) {
                        values.remove('parcoursPassage');
                      }
                    }),
                  )
                : radioChoices.contains(e.key)
                ? RadioGroup<String>(
                    groupValue: values[e.key] as String?,
                    onChanged: (value) => update(() {
                      final before = {...values};
                      values[e.key] = value;
                      onChoiceChanged?.call(values, e.key);
                      for (final key in controls.keys) {
                        if (before[key] != values[key]) {
                          controls[key]!.text = '${values[key] ?? ''}';
                        }
                      }
                    }),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.value),
                        if (e.key == '_furnitureKind')
                          Text(switch (values[e.key]) {
                            'Chaise' => 'Pour un spectacle ou une conférence, ajoutez une chaise par spectateur. Pour un loto ou un repas, les places sont déjà comprises dans la table.',
                            'Banc' => 'Pour un concert ou un spectacle, indiquez combien de spectateurs peuvent s’asseoir sur chaque banc. Pour un repas sur des bancs, choisissez Table puis Assises dans les réglages avancés.',
                            'Chaise enfant' => 'Pour un repas en famille, indiquez le nombre de chaises enfant disponibles. Précisez ensuite le besoin dans chaque réservation.',
                            'Emplacement PMR' => 'Pour un loto, un repas ou un spectacle, placez sur le plan l’espace réservé à une personne en fauteuil roulant.',
                            'Autre mobilier' => 'Pour un marché de Noël ou une exposition, ajoutez par exemple une grille ou un présentoir. Ce mobilier ne crée aucune place assise.',
                            _ when values['usage'] == furnitureUses.first => 'Les places sont incluses dans chaque table de loto ou de repas. Indiquez le nombre de places par table, sans ajouter de chaises ni de bancs.',
                            _ when values['usage'] == furnitureUses[1] => 'Pour une brocante ou un marché de Noël, choisissez Table pour les stands des exposants. Les réservations peuvent se faire par table ou au mètre linéaire.',
                            _ => 'Pour un buffet ou un accueil, utilisez une table de service sans places assises.',
                          }, style: Theme.of(c).textTheme.bodySmall),
                        Wrap(
                          children: [
                            for (final value in choices[e.key]!)
                              SizedBox(
                                width: e.key == '_furnitureKind' ? 236 : 150,
                                child: RadioListTile<String>(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  value: value,
                                  title: Text(value),
                                  subtitle: e.key != '_furnitureKind'
                                      ? null
                                      : Text(switch (value) {
                                          'Table' => 'Repas, loto, brocante ou marché de Noël',
                                          'Chaise' => 'Spectacle ou conférence · une personne',
                                          'Banc' => 'Concert ou spectacle · plusieurs personnes',
                                          'Chaise enfant' =>
                                            'Repas · sur réservation',
                                          'Emplacement PMR' =>
                                            'Tout événement · fauteuil roulant',
                                          _ => 'Marché ou exposition · grille, présentoir…',
                                        }),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  )
                : choices.containsKey(e.key)
                ? DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: choices[e.key]!.contains('${values[e.key]}')
                        ? '${values[e.key]}'
                        : choices[e.key]!.first,
                    items: choices[e.key]!
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(
                              autoObjectLabel && e.key == 'kind'
                                  ? objectLabels[v] ?? v
                                  : choiceLabels[v] ?? v,
                            ),
                          ),
                        )
                        .toList(),
                    key: ValueKey('${e.key}-${values[e.key]}'),
                    onChanged:
                        e.key == '_joinGapSides' &&
                            values['_joinGapMode'] == 'Hériter'
                        ? null
                        : (v) => update(() {
                            values[e.key] = v;
                            if (autoObjectLabel && e.key == 'kind') {
                              values.remove('doorSign');
                              values.remove('parcoursPassage');
                              values['stage'] = 'Non';
                              values['_zoneAmendable'] = 'Non';
                              values['zoneColor'] = v == 'obstacle'
                                  ? 'Gris'
                                  : 'Bleu';
                              values['zoneFill'] = 'Plein';
                              stageChanged = false;
                            }
                            if (autoObjectLabel &&
                                e.key == '_zoneAmendable' &&
                                v == 'Oui') {
                              values.remove('parcoursPassage');
                            }
                            if (autoObjectLabel &&
                                e.key == 'kind' &&
                                !labelModified) {
                              controls['label']!.text = objectLabels[v] ?? v!;
                              values['label'] = controls['label']!.text;
                            }
                            onChoiceChanged?.call(values, e.key);
                          }),
                    decoration: InputDecoration(
                      labelText:
                          fieldLabel?.call(values, e.key, e.value) ?? e.value,
                    ),
                  )
                : TextField(
                    controller: controls[e.key],
                    focusNode: fieldFocus[e.key],
                    enabled:
                        e.key != '_joinGapM' ||
                        values['_joinGapMode'] != 'Hériter',
                    maxLines: e.key == 'note' || multiline.contains(e.key)
                        ? 3
                        : 1,
                    maxLength: e.key == 'note' ? 1000 : null,
                    onChanged: (text) {
                      if (e.key == 'quantity' &&
                          controls.containsKey('limit') &&
                          controls['limit']!.text == '${values['quantity']}') {
                        controls['limit']!.text = text;
                        values['limit'] = text;
                      }
                      values[e.key] = text;
                      if (e.key.startsWith('_mobility')) update(() {});
                      if (autoObjectLabel && e.key == 'label') {
                        labelModified = true;
                        if (labels.containsKey('stage') &&
                            !stageChanged &&
                            preferredStage(p!) == null) {
                          final next = stageName(text) ? 'Oui' : 'Non';
                          if (values['stage'] != next) {
                            update(() => values['stage'] = next);
                          }
                        }
                      }
                    },
                    decoration: InputDecoration(
                      errorText: errorField == e.key ? error : null,
                      labelText: e.key == 'label' && values['kind'] == 'door'
                          ? 'Texte de l’écriteau'
                          : fieldLabel?.call(values, e.key, e.value) ?? e.value,
                      helperText: e.key == '_mobilityCompanions'
                          ? 'Accompagnants compris dans le nombre de personnes.'
                          : e.key == '_joinGapM'
                          ? '0,60 m = 60 cm'
                          : null,
                    ),
                  ),
          );
          return KeyboardDialog(
            title: eventWizard ? eventWizardTitle(title) : Text(title),
            content: SizedBox(
              width: eventWizard ? eventWizardWidth : 500,
              height: eventWizard ? wizardPageHeight : null,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (autoObjectLabel && values['kind'] == 'zone') ...[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'À quoi servira cette zone ?',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PlanChoices(
                        {for (final key in _zoneTemplates.keys) key: key},
                        values['stage'] == 'Oui'
                            ? 'Scène'
                            : values['_zoneAmendable'] == 'Oui'
                            ? 'Zone aménageable'
                            : values['parcoursPassage'] == 'Oui'
                            ? 'Allée'
                            : 'Zone réservée',
                        (name) => update(() {
                          stageChanged = true;
                          values['stage'] = name == 'Scène' ? 'Oui' : 'Non';
                          values['_zoneAmendable'] = name == 'Zone aménageable'
                              ? 'Oui'
                              : 'Non';
                          values['zoneColor'] = _zoneTemplates[name]!.$1;
                          values['zoneFill'] = name == 'Allée'
                              ? 'Hachures'
                              : 'Plein';
                          values['parcoursPassage'] = name == 'Allée'
                              ? 'Oui'
                              : 'Non';
                          if (!labelModified) {
                            controls['label']!.text = values['label'] = name;
                          }
                        }),
                        zone: true,
                      ),
                      const SizedBox(height: 18),
                    ],
                    for (final e in labels.entries)
                      if (!advancedFields.contains(e.key) &&
                          (fieldVisible?.call(values, e.key) ?? true)) ...[
                        if (bookingForm &&
                            (e.key == 'name' || e.key == 'childChairs'))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Row(
                              children: [
                                Icon(
                                  e.key == 'name'
                                      ? Icons.groups_outlined
                                      : Icons.accessible,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    e.key == 'name'
                                        ? 'Informations principales'
                                        : 'Besoins particuliers',
                                    style: Theme.of(c).textTheme.titleMedium,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (e.key == 'label' && values['kind'] == 'door')
                          DoorSignPicker(
                            item: values,
                            onChanged: (id, label) => update(() {
                              values['doorSign'] = id;
                              if (label != null) {
                                controls['label']!.text = label;
                                values['label'] = label;
                                labelModified = true;
                              }
                            }),
                          ),
                        renderField(e),
                        if (e.key == 'stageGap')
                          stageGapSuggestions(
                            controls[e.key]!,
                            (text) => update(() {
                              values[e.key] = text;
                              if (errorField == e.key) {
                                errorField = null;
                                error = null;
                              }
                            }),
                          ),
                      ],
                    ?preferenceSection?.call(values),
                    if (labels.keys.any(
                      (key) =>
                          advancedFields.contains(key) &&
                          (fieldVisible?.call(values, key) ?? true),
                    ))
                      ExpansionTile(
                        key: ValueKey(
                          'form-advanced-${errorField != null && advancedFields.contains(errorField)}',
                        ),
                        initiallyExpanded:
                            errorField != null &&
                            advancedFields.contains(errorField),
                        title: Text(
                          bookingForm
                              ? 'Détails facultatifs'
                              : 'Réglages avancés',
                        ),
                        subtitle: values['_furnitureKind'] == 'Table'
                            ? Text(
                                values['usage'] == furnitureUses.first
                                    ? "${values['seating']} · ${values['sides']} · Forme, usage et provenance"
                                    : "${values['usage']} · Forme, usage et provenance",
                              )
                            : bookingForm
                            ? Text(
                                labels.containsKey('meal') &&
                                        values['bookingKind'] !=
                                            assignmentModes[1]
                                    ? 'Repas, allergies, notes et participants'
                                    : 'Notes et participants',
                              )
                            : null,
                        children: [
                          ...labels.entries
                              .where(
                                (e) =>
                                    advancedFields.contains(e.key) &&
                                    (fieldVisible?.call(values, e.key) ?? true),
                              )
                              .map(renderField),
                          ?individualSection,
                        ],
                      ),
                    ?extraContent,
                    ?contextualContent?.call(values),
                    if (error != null && errorField == null)
                      Text(
                        error!,
                        key: validationMessage,
                        style: const TextStyle(color: Colors.red),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(cancelLabel),
              ),
              FilledButton(
                style: eventWizard ? wizardNextStyle(c) : null,
                onPressed: () {
                  error = null;
                  errorField = null;
                  for (final k in labels.keys) {
                    if (!choices.containsKey(k)) {
                      values[k] = controls[k]!.text.trim();
                    }
                  }
                  for (final k in choices.keys) {
                    values[k] ??= choices[k]!.first;
                  }
                  if (values['_furnitureKind'] == 'Table' &&
                      ['cercle', 'carré'].contains(values['shape'])) {
                    values['h'] = values['w'];
                  }
                  for (final k in numeric) {
                    if (k == 'obstacleHeight' && values['kind'] != 'obstacle') {
                      continue;
                    }
                    if (k == 'stageGap' &&
                        (values['kind'] != 'zone' ||
                            values['stage'] != 'Oui')) {
                      values.remove(k);
                      continue;
                    }
                    if (k == 'baseZ' && !hasPlanStyle(values)) continue;
                    if (k == 'zoneHeight' && values['kind'] != 'zone') continue;
                    final v = double.tryParse(
                      '${values[k]}'.replaceAll(',', '.'),
                    );
                    if (k == '_joinGapM' &&
                        values['_joinGapMode'] == 'Hériter') {
                      continue;
                    }
                    if (v == null ||
                        !v.isFinite ||
                        (k == 'angle'
                            ? v < -360
                            : [
                                '_joinGapM',
                                'stageGap',
                                'baseZ',
                                'zoneHeight',
                                'x',
                                'y',
                                'offset',
                                'leftAngle',
                                'rightAngle',
                                'fanClearanceAngle',
                                '_preparationMetres',
                              ].contains(k)
                            ? v < 0
                            : v <= 0) ||
                        v >
                            (k == '_joinGapM'
                                ? 2
                                : k == '_preparationMetres'
                                ? 10000
                                : k == 'angle'
                                ? 360
                                : 200)) {
                      rejectField(
                        k,
                        k == '_joinGapM'
                            ? 'Espacement de jonction : nombre de 0 à 2 m.'
                            : k == 'obstacleHeight'
                            ? 'Saisissez une hauteur supérieure à 0 et jusqu’à 200 m.'
                            : k == 'stageGap'
                            ? 'Saisissez un passage de 0 à 200 m.'
                            : k == 'zoneHeight' || k == 'baseZ'
                            ? 'Saisissez une hauteur de 0 à 200 m.'
                            : k == 'angle'
                            ? 'Angle : nombre de −360 à 360 degrés.'
                            : k == '_preparationMetres'
                            ? 'Métrage : nombre de 0 à 10000 m.'
                            : '${labels[k]} : nombre valide dans les limites indiquées (200 maximum).',
                        update,
                      );
                      return;
                    }
                    values[k] = v;
                  }
                  for (final k in integer) {
                    final mobility = k.startsWith('_mobility');
                    final v = mobility && values[k] == ''
                        ? 0
                        : int.tryParse('${values[k]}');
                    if (v == null ||
                        v <
                            (mobility ||
                                    [
                                      'capacity',
                                      'childChairs',
                                      '_preparationPeople',
                                      '_preparationStands',
                                    ].contains(k)
                                ? 0
                                : 1) ||
                        v > (k == 'capacity' ? 100 : 10000)) {
                      rejectField(
                        k,
                        k == 'capacity'
                            ? 'Capacité : entier de 0 à 100 (0 = table de service).'
                            : mobility || k.startsWith('_preparation')
                            ? '${labels[k]} : entier de 0 à 10000.'
                            : '${labels[k]} : entier de 1 à 10000.',
                        update,
                      );
                      return;
                    }
                    values[k] = v;
                  }
                  if (labels.containsKey('name') &&
                      '${values['name']}'.isEmpty) {
                    rejectField('name', 'Un nom est nécessaire.', update);
                    return;
                  }
                  final validationError = validate?.call(values);
                  if (validationError != null) {
                    update(() => error = validationError);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final target = validationMessage.currentContext;
                      if (target != null) Scrollable.ensureVisible(target);
                    });
                    return;
                  }
                  Navigator.pop(c, values);
                },
                child: const Text('Enregistrer'),
              ),
            ],
          );
        },
      ),
    );
    try {
      return await Navigator.of(context).push(route);
    } finally {
      await route.completed;
      for (final controller in controls.values) {
        controller.dispose();
      }
      for (final node in fieldFocus.values) {
        node.dispose();
      }
    }
  }

  Future<Json?> roomForm(Json initial, String title, {bool creating = false}) =>
      form(
        title,
        {
          for (final entry in initial.entries)
            if (![
              'activity',
              'mealService',
              'defaultSides',
            ].contains(entry.key))
              entry.key: entry.value,
        },
        {
          'name': 'Nom de la salle',
          'alias': 'Alias',
          'address': 'Adresse',
          'width': 'Largeur (m)',
          'height': 'Profondeur (m)',
          'polygon': 'Contour optionnel : 0,0;12,0;12,6;8,6;8,9;0,9',
        },
        eventWizard: creating,
        cancelLabel: creating ? 'Précédent' : 'Annuler',
        validate: (room) {
          try {
            roomPolygon(room);
            return null;
          } catch (e) {
            return operationError(e);
          }
        },
        advancedFields: {'alias', 'address', 'polygon'},
        numeric: {'width', 'height'},
      );

  Future<void> comfortEdit(Json event) async {
    if (event['eventLocked'] == true || event['planLocked'] == true) {
      toast('Événement ou plan verrouillé.');
      return;
    }
    final initial = event['comfort'] == null && rows(event, 'items').isEmpty
        ? comfortableDefaults(event)
        : eventComfort(event);
    final controls = {
      for (final key in comfortFieldLabels.keys)
        key: TextEditingController(text: '${initial[key]}'),
    };
    var prefer = initial['preferMainAisles'] == 'Oui';
    var shared = initial['sharedClearance'] == true;
    var compactWall = initial['compactChairWall'] == true;
    String exampleGap(int wheelchairs) {
      double value(String key) => number(controls[key]!.text);
      final total =
          wheelchairs * value('pmrDepth') +
          (2 - wheelchairs) * value('seatDepth') +
          (wheelchairs == 0
              ? value('sharedGap')
              : max(value('sharedGap'), value('sharedPmrGap')));
      return '${total.toStringAsFixed(2).replaceAll('.', ',')} m';
    }

    final seatedTables = usesSeatedTables(event);
    final stage = preferredStage(event);
    final passage = TextEditingController(
      text: '${stage == null ? 0 : stagePassage(stage)}',
    );
    double? savedPassage;
    final relevant = {
      for (final key in [...comfortFieldLabels.keys, 'stageGap'])
        if (relevantComfortField(event, key)) key,
    };
    var showAll = false;
    String? error;
    Json? accepted;
    bool visible(String key) {
      if (stage == null &&
          const {'stageGap', 'sceneGap', 'fanSideGap'}.contains(key)) {
        return false;
      }
      return showAll || relevant.contains(key);
    }

    final profiles = <String, Json>{
      for (final name in comfortProfileNames) name: comfortPreset(event, name),
    };
    bool matches(Json preset) =>
        (!seatedTables ||
            shared == preset['sharedClearance'] && !compactWall) &&
        controls.keys
            .where(visible)
            .every(
              (key) => number(controls[key]!.text, -1) == number(preset[key]),
            );
    var profile =
        profiles.keys.where((name) => matches(profiles[name]!)).firstOrNull ??
        'Personnalisé';
    void manual() {
      profile = 'Personnalisé';
      error = null;
    }

    void applyProfile(String name) {
      final preset = profiles[name]!;
      for (final key in controls.keys.where(visible)) {
        controls[key]!.text = '${preset[key]}';
      }
      if (showAll || seatedTables) {
        shared = preset['sharedClearance'] == true;
        compactWall = false;
      }
      profile = name;
      error = null;
    }

    String metres(String key) {
      final text = key == 'stageGap' ? passage.text : controls[key]!.text;
      final n = number(text, -1);
      return n.isFinite && n >= 0
          ? '${n.toStringAsFixed(2).replaceAll(".", ",")} m'
          : 'à vérifier';
    }

    final doors = rows(
      event,
      'items',
    ).where((i) => i['kind'] == 'door').toList();
    String summary(IconData icon) => switch (icon) {
      Icons.theater_comedy_outlined => [
        if (visible('stageGap')) 'Tables · ${metres("stageGap")}',
        if (visible('sceneGap')) 'Sièges · ${metres("sceneGap")}',
      ].join('   '),
      Icons.table_restaurant_outlined =>
        'Par personne · ${metres("seatWidth")}   ${shared ? "Dégagement partagé" : "Avec allée"}',
      Icons.chair_alt_outlined => 'Entre les rangées · ${metres("rowGap")}',
      Icons.storefront_outlined => 'Dos à dos · ${metres("exhibitorGap")}',
      Icons.accessible_outlined =>
        'Allée · ${metres("aisleWidth")}   PMR · ${metres("pmrAisleWidth")}',
      Icons.door_front_door_outlined =>
        '${doors.length} porte(s) · ${doors.where((d) => d["doorPmr"] == "Oui").length} accès PMR',
      _ => '${metres("childChairWidth")} × ${metres("childChairDepth")}',
    };

    Widget section(
      String name,
      IconData icon,
      List<Widget> children, {
      bool open = false,
    }) => ExpansionTile(
      key: ValueKey('comfort-section-$name'),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(name, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(
        summary(icon),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      tilePadding: const EdgeInsets.symmetric(horizontal: 6),
      childrenPadding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
      initiallyExpanded: open,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    Widget distance(String key, StateSetter update) {
      final label = switch (key) {
        'stageGap' => 'Passage devant la scène (m, 0 = contact possible)',
        'sceneGap' =>
          'Distance entre la scène et la première rangée de sièges (m)',
        'fanSideGap' => 'Recul supplémentaire en éventail (m)',
        'tableGap' when shared => 'Écart hors dégagement partagé (m)',
        _ => comfortFieldLabels[key]!,
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          key: ValueKey('comfort-$key'),
          controller: key == 'stageGap' ? passage : controls[key],
          onChanged: (_) => update(manual),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: label,
            helperMaxLines: 3,
            helperText: switch (key) {
              'aisleWidth' => 'Ce passage reste libre autour des zones comme le bar et les sanitaires, après les assises.',
              'stageGap' => 'Pour les tables. Le contact reste soumis aux règles de confort.',
              'fanSideGap' => 'Uniquement pour les blocs de sièges inclinés.',
              'exhibitorGap' =>
                'Espace des exposants, en plus de l’allée visiteurs.',
              'childChairWidth' =>
                'Pour les nouveaux modèles de chaises enfant.',
              _ => null,
            },
          ),
        ),
      );
    }

    final route = DialogRoute<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text('Confort de ${event['name']}'),
          content: SizedBox(
            width: 600,
            height: wizardPageHeight,
            child: WizardScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${activityLabel(selectedEventType(event))} · Distances en mètres',
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final name in comfortProfileNames)
                        ChoiceChip(
                          key: ValueKey(
                            name == 'Standard'
                                ? 'comfort-recommended'
                                : 'comfort-$name',
                          ),
                          label: Text(name),
                          selected: profile == name,
                          onSelected: (_) => update(() => applyProfile(name)),
                        ),
                      if (profile == 'Personnalisé')
                        const Chip(label: Text('Personnalisé')),
                    ],
                  ),
                  Text(switch (profile) {
                    'Compact' =>
                      seatedTables || showAll
                          ? 'Dégagement partagé entre tables, uniquement si personne ne circule entre les rangées.'
                          : 'Espacements réduits entre les rangées ou les stands.',
                    'Spacieux' =>
                      'Plus de place entre les rangées et dans les allées.',
                    'Standard' => 'Distances proposées pour cet événement.',
                    _ =>
                      'Ajustez les valeurs ci-dessous ou choisissez un profil.',
                  }, style: Theme.of(c).textTheme.bodySmall),
                  if (stage != null)
                    section(
                      stage['label'] == 'Scène'
                          ? 'Scène'
                          : 'Scène · ${stage['label']}',
                      Icons.theater_comedy_outlined,
                      [
                        for (final key in [
                          'stageGap',
                          'sceneGap',
                          'fanSideGap',
                        ])
                          if (visible(key)) ...[
                            distance(key, update),
                            if (key == 'stageGap')
                              stageGapSuggestions(
                                passage,
                                (_) => update(manual),
                              ),
                          ],
                      ],
                      open: true,
                    ),
                  if (showAll || seatedTables)
                    section(
                      'Tables et assises',
                      Icons.table_restaurant_outlined,
                      [
                        SwitchListTile(
                          key: const ValueKey('comfort-shared-clearance'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Dégagement partagé entre tables'),
                          subtitle: Text(
                            shared
                                ? 'Les personnes se lèvent ou manœuvrent à tour de rôle. Réservez les allées de circulation séparément sur le plan.'
                                : 'Un passage libre est prévu derrière les assises. Activez cette option uniquement entre rangées sans circulation.',
                          ),
                          value: shared,
                          onChanged: (v) => update(() {
                            shared = v;
                            manual();
                          }),
                        ),
                        if (shared && (showAll || seatedTables)) ...[
                          const Text(
                            'Indiquez le dégagement total nécessaire à la personne qui a besoin du plus de place. Il est compté une seule fois. Vérifiez la manœuvre sur place.',
                          ),
                          const SizedBox(height: 12),
                          for (final key in ['sharedGap', 'sharedPmrGap'])
                            distance(key, update),
                          Text(
                            'Écart entre bords de tables\nDeux chaises · ${exampleGap(0)}\nFauteuil et chaise · ${exampleGap(1)}\nDeux fauteuils · ${exampleGap(2)}',
                            style: Theme.of(c).textTheme.titleSmall,
                          ),
                        ],
                        ComfortSketch(
                          seat: number(controls['seatDepth']!.text),
                          gap: shared
                              ? number(controls['sharedGap']!.text)
                              : number(controls['aisleWidth']!.text),
                          shared: shared,
                        ),

                        const SizedBox(height: 12),
                        for (final key in [
                          'seatWidth',
                          'seatDepth',
                          'tableGap',
                        ])
                          distance(key, update),
                        const Divider(),
                        Text(
                          'Murs et limites',
                          style: Theme.of(c).textTheme.titleSmall,
                        ),
                        distance('wallGap', update),
                        SwitchListTile(
                          key: const ValueKey('comfort-compact-wall'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Sans allée derrière les chaises côté mur',
                          ),
                          subtitle: const Text(
                            'En disposition standard, le recul de la table correspond à la profondeur de la chaise plus son dégagement. Les places PMR gardent leur passage.',
                          ),
                          value: compactWall,
                          onChanged: (v) => update(() {
                            compactWall = v;
                            manual();
                          }),
                        ),
                        if (compactWall) distance('wallChairClearance', update),
                      ],
                      open: stage == null,
                    ),
                  if (visible('chairGap') || visible('benchSeatWidth'))
                    section(
                      'Rangées de chaises et bancs',
                      Icons.chair_alt_outlined,
                      [
                        for (final key in [
                          'chairGap',
                          'rowGap',
                          'benchSeatWidth',
                        ])
                          if (visible(key)) distance(key, update),
                      ],
                      open: !seatedTables && stage == null,
                    ),
                  if (visible('exhibitorGap'))
                    section('Stands et exposants', Icons.storefront_outlined, [
                      for (final key in ['exhibitorGap', 'parcoursWallGap'])
                        distance(key, update),
                    ], open: !seatedTables && stage == null),
                  section(
                    'Allées et accessibilité',
                    Icons.accessible_outlined,
                    [
                      for (final key in [
                        'aisleWidth',
                        'pmrAisleWidth',
                        'pmrSeatWidth',
                        'pmrDepth',
                      ])
                        distance(key, update),
                      CheckboxListTile(
                        key: const ValueKey('comfort-main-aisles'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Privilégier les places PMR près des allées principales',
                        ),
                        value: prefer,
                        onChanged: (v) => update(() {
                          prefer = v!;
                          manual();
                        }),
                      ),
                      const Text(
                        'Les places adaptées restent prioritaires. Vérifiez les accès et les espaces de manœuvre sur place.',
                      ),
                      TextButton(
                        onPressed: () => openExternalLink(
                          Uri.parse(
                            'https://www.legifrance.gouv.fr/loda/article_lc/LEGIARTI000034485952',
                          ),
                        ),
                        child: const Text('Repères officiels d’accessibilité'),
                      ),
                    ],
                  ),
                  if (doors.isNotEmpty)
                    section('Portes et accès', Icons.door_front_door_outlined, [
                      for (final door in doors)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            door['doorPmr'] == 'Oui'
                                ? Icons.accessible
                                : Icons.door_front_door_outlined,
                          ),
                          title: Text('${door["label"]}'),
                          subtitle: Text(
                            door['doorPmr'] != 'Oui' &&
                                    !doorOpenings
                                        .skip(1)
                                        .contains(door['opening'])
                                ? 'Sens d’ouverture à préciser sur le plan'
                                : '${door["opening"] ?? "Non précisé"} · ${door["doorPmr"] == "Oui" ? "PMR" : "Passage"} ${metres(door["doorPmr"] == "Oui" ? "pmrAisleWidth" : "aisleWidth")}',
                          ),
                        ),
                      const Text(
                        'Double-cliquez sur une porte du plan pour modifier son ouverture ou son accès PMR. Le battant intérieur s’ajoute au passage.',
                      ),
                    ]),
                  if (visible('childChairWidth'))
                    section('Chaises enfant', Icons.child_care_outlined, [
                      for (final key in ['childChairWidth', 'childChairDepth'])
                        distance(key, update),
                    ]),
                  SwitchListTile(
                    title: const Text('Afficher tous les réglages'),
                    subtitle: const Text(
                      'Les réglages masqués sont conservés.',
                    ),
                    value: showAll,
                    onChanged: (value) => update(() => showAll = value),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final settings = <String, dynamic>{
                  for (final entry in controls.entries)
                    entry.key: number(entry.value.text, -1),
                  'preferMainAisles': prefer ? 'Oui' : 'Non',
                  'sharedClearance': shared,
                  'compactChairWall': compactWall,
                };
                final candidate = clone(event)..['comfort'] = settings;
                candidate['aisle'] = settings['tableGap'];
                final newGap = stage != null ? number(passage.text, -1) : null;
                if (newGap != null &&
                    (!newGap.isFinite || newGap < 0 || newGap > 200)) {
                  update(
                    () => error =
                        'Saisissez un passage devant la scène de 0 à 200 m.',
                  );
                  return;
                }
                if (stage != null &&
                    newGap != null &&
                    newGap != stagePassage(stage)) {
                  final copy = rows(
                    candidate,
                    'items',
                  ).firstWhere((z) => z['id'] == stage['id']);
                  copy['stage'] = 'Oui';
                  copy['stageGap'] = newGap;
                }
                try {
                  validateProject(candidate);
                } catch (e) {
                  final message = e is FormatException
                      ? e.message
                      : e.toString();
                  update(
                    () => error = message.contains('Valeur de confort invalide')
                        ? 'Vérifiez le champ « ${comfortFieldLabels[message.split(': ').last] ?? message} ».'
                        : message,
                  );
                  return;
                }
                savedPassage = newGap;
                accepted = settings;
                Navigator.pop(c);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    passage.dispose();
    for (final control in controls.values) {
      control.dispose();
    }
    if (accepted == null) return;
    void apply() {
      if (stage != null &&
          savedPassage != null &&
          savedPassage != stagePassage(stage)) {
        stage['stage'] = 'Oui';
        stage['stageGap'] = savedPassage;
      }
      event['comfort'] = accepted;
      event['aisle'] = accepted!['tableGap'];
      if (event['parcoursSettings'] is Map) {
        event['parcoursSettings']['exhibitorGap'] = accepted!['exhibitorGap'];
      }
    }

    if (event['id'] == p?['id']) {
      change(apply);
    } else {
      setState(apply);
      await saveSnapshot(clone(event));
    }
    toast(
      'Confort enregistré. Positions et attributions conservées ; relancer la disposition ou l’attribution pour appliquer les nouveaux repères.',
    );
  }

  Future<void> eventProperties(Json event) async {
    if (event['eventLocked'] == true) {
      toast('Événement verrouillé : lecture seule.');
      return;
    }
    var activity = selectedEventType(event);
    final activities = <String>{activity};
    var iconChoice = eventIconNames.contains(event['icon'])
        ? event['icon'] as String
        : 'Automatique';
    var mealService = mealsEnabled(event) ? 'Oui' : 'Non';
    var defaultSides = eventSeatingSides(event);
    final style = event['tableCards'] as Map? ?? {};
    final name = TextEditingController(text: event['name']);
    var automaticName = name.text.trim().isEmpty;
    String suggestedName() => activity;
    String resolvedName() =>
        name.text.trim().isEmpty ? suggestedName() : name.text.trim();
    final phrase = TextEditingController(text: style['message'] ?? '');
    var logo = style['logo'] is String ? base64Decode(style['logo']) : null;
    var loading = false;
    String? error;
    final route = DialogRoute<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Propriétés de l’événement'),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    onChanged: (_) => automaticName = name.text.trim().isEmpty,
                    decoration: const InputDecoration(
                      labelText: 'Nom de l’événement (facultatif)',
                      helperText: 'Si laissé vide, le nom reprend les activités choisies.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('event-icon-choice'),
                    initialValue: iconChoice,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Icône de l’événement',
                    ),
                    items: [
                      for (final choice in ['Automatique', ...eventIconNames])
                        DropdownMenuItem(
                          value: choice,
                          child: Row(
                            children: [
                              Icon(
                                eventIconData[choice == 'Automatique'
                                    ? defaultEventIcon(activity)
                                    : choice],
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                choice == 'Automatique'
                                    ? 'Automatique (${defaultEventIcon(activity)})'
                                    : choice,
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (value) => update(() => iconChoice = value!),
                  ),
                  const SizedBox(height: 16),
                  EventTypeSelector(
                    value: activity,
                    onChanged: (value) => update(() {
                      activity = value;
                      activities
                        ..clear()
                        ..add(value);
                      if (automaticName || name.text.trim().isEmpty) {
                        automaticName = true;
                        name.text = suggestedName();
                      }
                    }),
                  ),
                  const Text(
                    'Un seul type d’événement. Personnalisé conserve tous les usages. Changer ce choix ne déplace ni le mobilier ni les réservations existantes.',
                  ),
                  const SizedBox(height: 12),
                  if (activities.contains('Repas'))
                    const ListTile(
                      leading: Icon(Icons.restaurant),
                      title: Text('Repas inclus dans les activités choisies.'),
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: ValueKey(mealService),
                      initialValue: mealService,
                      decoration: const InputDecoration(
                        labelText: 'Prévoir des repas',
                      ),
                      items: ['Oui', 'Non']
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => update(() => mealService = value!),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('seating-$defaultSides'),
                    initialValue: defaultSides,
                    decoration: const InputDecoration(
                      labelText: 'Côtés assis par défaut',
                    ),
                    items: seatingModes
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => update(() => defaultSides = value!),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Réglage pour les nouveaux modèles de tables de cet événement. Les tables existantes gardent leurs côtés assis.',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => assignmentSettings(event),
                    icon: const Icon(Icons.event_seat),
                    label: const Text('Réglages des réservations'),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: phrase,
                    maxLength: 400,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Phrase sur les fiches de table (facultative)',
                    ),
                    onChanged: (_) => update(() {}),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.image_outlined),
                        label: Text(
                          logo == null
                              ? 'Choisir un logo'
                              : 'Remplacer le logo',
                        ),
                        onPressed: loading
                            ? null
                            : () async {
                                update(() {
                                  loading = true;
                                  error = null;
                                });
                                try {
                                  final path =
                                      await (widget.fileDialogs ??
                                              WindowsFileDialogs())
                                          .choose(
                                            FileRequest(
                                              title: 'Logo des fiches de table',
                                              initialPath:
                                                  '${widget.store.directory}${Platform.pathSeparator}logo.png',
                                              extension: 'image',
                                              description: 'Images PNG ou JPEG',
                                              save: false,
                                            ),
                                          );
                                  if (path != null) {
                                    final bytes = await File(path)
                                        .readAsBytes();
                                    if (bytes.length > 5 * 1024 * 1024) {
                                      throw const FormatException(
                                        'Choisir une image de moins de 5 Mo.',
                                      );
                                    }
                                    final codec = await ui
                                        .instantiateImageCodec(
                                          bytes,
                                          targetWidth: 600,
                                          allowUpscaling: false,
                                        );
                                    try {
                                      final frame = await codec.getNextFrame();
                                      try {
                                        final png = await frame.image
                                            .toByteData(
                                              format: ui.ImageByteFormat.png,
                                            );
                                        if (png == null) {
                                          throw const FormatException(
                                            'Image non lisible.',
                                          );
                                        }
                                        if (c.mounted) {
                                          update(
                                            () =>
                                                logo = png.buffer.asUint8List(),
                                          );
                                        }
                                      } finally {
                                        frame.image.dispose();
                                      }
                                    } finally {
                                      codec.dispose();
                                    }
                                  }
                                } catch (e) {
                                  if (c.mounted) {
                                    update(
                                      () => error = 'Logo non chargé : $e',
                                    );
                                  }
                                } finally {
                                  if (c.mounted) update(() => loading = false);
                                }
                              },
                      ),
                      if (logo != null)
                        TextButton(
                          onPressed: loading
                              ? null
                              : () => update(() => logo = null),
                          child: const Text('Retirer le logo'),
                        ),
                    ],
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 14),
                  const Text('Aperçu indicatif d’une fiche A6'),
                  SizedBox(
                    width: 260,
                    child: AspectRatio(
                      aspectRatio: 105 / 148,
                      child: Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey),
                        ),
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(color: Color(0xff123c38)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Table 1',
                                style: TextStyle(fontSize: 26),
                              ),
                              const Text('6 places utilisables'),
                              const SizedBox(height: 16),
                              const Text('Référent exemple : 6 places'),
                              const SizedBox(height: 14),
                              if (logo != null)
                                Center(
                                  child: Image.memory(
                                    logo!,
                                    height: 60,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              if (logo != null && phrase.text.trim().isNotEmpty)
                                const SizedBox(height: 8),
                              if (phrase.text.trim().isNotEmpty)
                                Text(
                                  phrase.text.trim(),
                                  textAlign: TextAlign.center,
                                  maxLines: 5,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Ces choix sont enregistrés pour cet événement et repris à chaque export, sans nouvelle demande.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: loading ? null : () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: loading
                  ? null
                  : () {
                      Navigator.pop(c, true);
                    },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    final ok = await Navigator.of(context).push(route);
    if (ok == true) {
      void apply() {
        event['name'] = resolvedName();
        event['activity'] = activity;
        event['activities'] = activities.toList();
        if (iconChoice == 'Automatique') {
          event.remove('icon');
        } else {
          event['icon'] = iconChoice;
        }
        event['mealService'] = activities.contains('Repas')
            ? 'Oui'
            : mealService;
        event['defaultSides'] = defaultSides;
        event['room'].remove('activity');
        event['room'].remove('mealService');
        event['room'].remove('defaultSides');
        event['tableCards'] = {
          'message': phrase.text.trim(),
          if (logo != null) 'logo': base64Encode(logo!),
        };
      }

      if (event['id'] == p?['id']) {
        change(apply);
      } else {
        setState(apply);
        await saveSnapshot(clone(event));
      }
    }
    await route.completed;
    name.dispose();
    phrase.dispose();
  }

  Future<void> selectEvent(Json event) async {
    await pending;
    if (!mounted) return;
    setState(() {
      savePlanView();
      persist();
      p = event;
      routeVisibilityOverride = null;
      selected = null;
      selectedObjects.clear();
      selectedTables.clear();
      undo.clear();
      redo.clear();
      restorePlanView();
    });
  }

  Future<void> createEvent({Json? template}) async {
    final roomOptions = <Json>[
      for (final r in widget.store.roomLibrary) roomOption(r, 'Mes salles'),
      for (final project in projects) ...[
        eventRoomOption(project),
        for (final r in rows(project, 'rooms'))
          {...r, '_from': '${project['name']} · salle mémorisée (contour et dimensions uniquement)'},
      ],
    ];
    final settings = await showDialog<Json>(
      context: context,
      builder: (_) => EventSetupDialog(
        rooms: roomOptions,
        initialRoom: template == null
            ? null
            : roomOptions[widget.store.roomLibrary.indexOf(template)],
        defineRoom: (room) => roomForm(
          clone(
            room == null
                ? newProject('')['room']
                : ({...room}
                    ..remove('_from')
                    ..remove('_libraryId')
                    ..remove('_features')
                    ..remove('_models')),
          ),
          'Créer la salle',
          creating: true,
        ),
      ),
    );
    if (settings == null) return;
    final name = (settings['name'] as String).trim();
    if (name.isEmpty) {
      toast('Un nom d’événement est nécessaire.');
      return;
    }
    final event = newProject(name)..addAll(settings);
    try {
      validateProject(event);
      await saveSnapshot(clone(event));
    } catch (e) {
      if (mounted) toast(operationError(e));
      return;
    }
    if (!mounted) return;
    setState(() {
      projects.add(event);
    });
    await selectEvent(event);
    if (mounted) setState(() => page = 0);
  }

  Future<void> newRoom() async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    final initial = newProject('Salle')['room'] as Json;
    final room = await roomForm(initial, 'Créer la salle');
    if (room == null) return;
    try {
      roomPolygon(room);
    } catch (e) {
      toast('$e');
      return;
    }
    if (rows(p!, 'items').isNotEmpty &&
        !await confirm(
          'Changer de salle ?',
          'Le mobilier placé conserve ses positions, côtés assis et attributions. Vérifier les dimensions dans Contrôles. Les nouveaux modèles suivront les réglages de la nouvelle salle.',
        )) {
      return;
    }
    change(() {
      p!['activity'] = eventActivity(p!);
      p!['mealService'] = mealsEnabled(p!) ? 'Oui' : 'Non';
      p!['defaultSides'] = eventSeatingSides(p!);
      rows(p!, 'rooms').add(clone(p!['room']));
      p!['room'] = room;
      p!.remove('roomLibraryId');
    });
  }

  Future<void> roomEdit() async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    final r = await roomForm(p!['room'], 'Salle • mesures');
    if (r != null) {
      try {
        roomPolygon(r);
      } catch (e) {
        toast('$e');
        return;
      }
      change(() {
        p!['activity'] = eventActivity(p!);
        p!['mealService'] = mealsEnabled(p!) ? 'Oui' : 'Non';
        p!['defaultSides'] = eventSeatingSides(p!);
        (p!['history'] as List).add({
          'date': DateTime.now().toIso8601String(),
          'room': clone(p!['room']),
          'items': rows(p!, 'items').map(clone).toList(),
          'types': rows(p!, 'types').map(clone).toList(),
          'joining': p!['joining'] ?? 'Aucun',
        });
        p!['room'] = r;
      });
    }
  }

  Future<Json?> furnitureModelForm(
    Json scope,
    Json? type, {
    bool library = false,
  }) async {
    final old = type;
    String category(dynamic shape) => switch (shape) {
      'banc' => 'Banc',
      'chaise' => 'Chaise',
      'chaise enfant' => 'Chaise enfant',
      'emplacement PMR' => 'Emplacement PMR',
      'autre' => 'Autre mobilier',
      _ => 'Table',
    };
    final defaults = <String, Json>{
      'Autre mobilier': {
        'name': 'Nouveau mobilier',
        'w': 1.0,
        'h': .4,
        'shape': 'autre',
      },
      'Table': {
        'name': 'Nouvelle table',
        'w': 1.8,
        'h': .8,
        'shape': 'rectangle',
      },
      'Banc': {'name': 'Nouveau banc', 'w': 2.0, 'h': .4, 'shape': 'banc'},
      'Chaise': {
        'name': 'Nouvelle chaise',
        'w': .5,
        'h': .5,
        'shape': 'chaise',
      },
      'Chaise enfant': {
        'name': 'Nouvelle chaise enfant',
        'w': number(eventComfort(scope)['childChairWidth']),
        'h': number(eventComfort(scope)['childChairDepth']),
        'shape': 'chaise enfant',
      },
      'Emplacement PMR': {
        'name': 'Nouvel emplacement PMR',
        'w': number(eventComfort(scope)['pmrSeatWidth']),
        'h': number(eventComfort(scope)['pmrDepth']),
        'shape': 'emplacement PMR',
      },
    };
    final audience =
        selectedEventType(scope) == 'Concert / spectacle' ||
        ((scope['planningNeeds'] as List? ?? []).length == 1 &&
            (scope['planningNeeds'] as List).first == 'audience');
    final categoryDefault = audience ? 'Chaise' : 'Table';
    final t = await form(
      'Type de mobilier',
      joinGapFormValues(
        type != null
            ? {...type, '_furnitureKind': category(type['shape'])}
            : {
                '_furnitureKind': categoryDefault,
                'id': uid(),
                'capacity': eventSeatingSides(scope) == 'Un côté' ? 3 : 6,
                'sides': eventSeatingSides(scope),
                'seatSide': 'Bas',
                'quantity': 10,
                'limit': 10,
                'source': library ? 'Salle' : 'Propre',
                'enabled': true,
                'seating': 'Chaises',
                ...defaults[categoryDefault]!,
                'usage':
                    !audience &&
                        eventAssignmentMode(scope) == assignmentModes[1]
                    ? furnitureUses[1]
                    : furnitureUses.first,
              },
      ),
      {
        '_furnitureKind': 'Quel mobilier voulez-vous ajouter ?',
        'name': 'Nom du type',
        '_joinGapMode':
            'Jonctions : hériter du réglage général ou personnaliser',
        '_joinGapM': 'Espacement de jonction (m, 0 = contact)',
        '_joinGapSides': 'Bords concernés (suivent la rotation)',
        'shape': 'Forme de la table',
        'usage': 'Usage des nouvelles pièces',
        'w': 'Longueur (m)',
        'h': 'Largeur (m)',
        'capacity': 'Nombre de places assises',
        'sides': 'Côtés assis',
        'seatSide': 'Côté assis si un seul côté',
        'quantity': 'Quantité disponible',
        if (!library) 'limit': 'Quantité autorisée',
        if (!library) 'source': 'Provenance',
        'seating': 'Assises',
      },
      radioChoices: {'_furnitureKind'},
      fieldLabel: (values, key, label) => values['_furnitureKind'] == 'Table'
          ? key == 'w' && values['shape'] == 'cercle'
                ? 'Diamètre (m)'
                : label
          : key == 'w'
          ? (values['_furnitureKind'] == 'Banc'
                ? 'Longueur du banc (m)'
                : 'Largeur (m)')
          : key == 'h'
          ? 'Profondeur (m)'
          : label,
      onChoiceChanged: (values, key) {
        if (key != '_furnitureKind') return;
        final d = defaults[values[key]]!;
        if (defaults.values.any((v) => v['name'] == values['name'])) {
          values['name'] = d['name'];
        }
        values['shape'] = d['shape'];
        values['w'] = d['w'];
        values['h'] = d['h'];
        if (values[key] == 'Table') {
          values['usage'] =
              old?['usage'] ??
              (eventAssignmentMode(scope) == assignmentModes[1]
                  ? furnitureUses[1]
                  : furnitureUses.first);
        }
      },
      fieldVisible: (values, key) => values['_furnitureKind'] == 'Table'
          ? (key != 'h' || values['shape'] == 'rectangle') &&
                (key != 'seatSide' || values['sides'] == 'Un côté') &&
                (!['capacity', 'sides', 'seatSide', 'seating'].contains(key) ||
                    values['usage'] == furnitureUses.first)
          : ![
              'shape',
              'usage',
              'capacity',
              'sides',
              'seatSide',
              'seating',
              '_joinGapMode',
              '_joinGapM',
              '_joinGapSides',
            ].contains(key),
      choices: {
        '_joinGapMode': ['Hériter', 'Personnaliser'],
        '_joinGapSides': joinGapSideNames,
        '_furnitureKind': [
          'Table',
          'Chaise',
          'Banc',
          'Chaise enfant',
          'Emplacement PMR',
          'Autre mobilier',
        ],
        'shape': ['rectangle', 'carré', 'cercle'],
        'usage': furnitureUses,
        'source': ['Propre', 'Salle', 'Emprunté', 'Loué'],
        'seating': ['Chaises', 'Bancs', 'Mixte'],
        'sides': seatingModes,
        'seatSide': seatingSideNames,
      },
      advancedFields: {
        'shape',
        'seatSide',
        'sides',
        'seating',
        if (selectedEventType(scope) != 'Personnalisé') 'usage',
        'source',
        '_joinGapMode',
        '_joinGapM',
        '_joinGapSides',
      },
      validate: (v) => !library && v['limit'] > v['quantity']
          ? 'La quantité autorisée dépasse le stock. Corrigez la quantité ou la limite.'
          : null,
      numeric: {'w', 'h', '_joinGapM'},
      integer: {'capacity', 'quantity', if (!library) 'limit'},
    );
    if (t == null) return null;
    if (library) {
      t['source'] = 'Salle';
      t['limit'] = t['quantity'];
      t['enabled'] = true;
    }
    t.remove('_furnitureKind');
    if (t['shape'] == 'autre') {
      t['capacity'] = 0;
      t['usage'] = 'Service';
    }
    if ([
      'chaise',
      'chaise enfant',
      'emplacement PMR',
      'banc',
    ].contains(t['shape'])) {
      t['usage'] = furnitureUses.first;
      if (['chaise', 'chaise enfant'].contains(t['shape'])) {
        t['capacity'] = 1;
        if (old == null && number(t['w']) == 1.8 && number(t['h']) == .8) {
          t['w'] = .5;
          t['h'] = .5;
        }
      }
      if (t['shape'] == 'emplacement PMR') {
        t['capacity'] = 1;
        t['w'] = number(eventComfort(scope)['pmrSeatWidth']);
        t['h'] = number(eventComfort(scope)['pmrDepth']);
      }
    }
    saveJoinGapForm(t);
    if (t['limit'] > t['quantity']) {
      toast('La limite ne peut pas dépasser le stock.');
      return null;
    }
    if (['cercle', 'carré'].contains(t['shape'])) t['h'] = t['w'];
    return t;
  }

  Future<void> typeEdit([Json? type]) async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    final old = type;
    final t = await furnitureModelForm(p!, type);
    if (t == null || !mounted || planReadOnly) return;
    final used = rows(p!, 'items').where((i) => i['type'] == t['id']).length;
    if (used > t['limit']) {
      toast(
        '$used instances utilisées : retirer du plan avant de réduire la limite.',
      );
      return;
    }
    change(() {
      if (old == null) {
        rows(p!, 'types').add(t);
      } else {
        rows(p!, 'types')[rows(p!, 'types').indexOf(old)] = t;
      }
    });
    if (old != null &&
        await confirm(
          'Propager aux instances ?',
          'Mettre à jour l’usage, les assises et les capacités, ainsi que les dimensions si elles ont changé ? Positions et orientations conservées. Les attributions incompatibles avec le nouvel usage seront retirées.',
        )) {
      var resized = false;
      change(() => resized = propagateFurniture(p!, old, t));
      if (resized &&
          await confirm(
            'Revoir la disposition ?',
            'Les dimensions des pièces ont changé. Proposer une nouvelle disposition automatique ? Les positions fixées sont conservées.',
          )) {
        if (!mounted || planReadOnly) return;
        final draft = clone(p!)..remove('layoutSelection');
        final result = await _placementDialog(
          context,
          'Disposition en cours…',
          'arrange',
          draft,
          runner: widget.arrangementRunner,
        );
        if (!mounted || result == null || planReadOnly) return;
        change(() {
          if (p!['layoutSelection'] != null) {
            result['layoutSelection'] = p!['layoutSelection'];
          }
          p!
            ..clear()
            ..addAll(result);
          final failed = tables(result)
              .where((t) => unplacedTable(result, t))
              .length;
          toast(
            failed == 0
                ? 'Nouvelle disposition proposée. Vérifier les contrôles.'
                : '$failed pièces sans emplacement : positions conservées.',
          );
        });
      }
    }
  }

  void addTable(Json t) => addTables([t]);
  Future<void> addTables(
    List<Json> types, {
    bool all = false,
    int? requestedCount,
    String? destination,
    Point<double>? preferredCenter,
  }) async {
    if (planReadOnly) return;
    if (destination == null && rows(p!, 'items').any(isLayoutArea)) {
      destination = await chooseFurnitureDestination();
      if (destination == null || !mounted || planReadOnly) return;
    }
    final start = rows(p!, 'items').length;
    late AddResult result;
    Json? batch;
    if ((all &&
            types.fold<int>(
                  0,
                  (n, t) => n + min(t['limit'] as int, t['quantity'] as int),
                ) >=
                8) ||
        (requestedCount ?? 1) >= 8 ||
        tables(p!).length >= 30) {
      final before = jsonEncode(p!);
      try {
        batch = await _placementDialog(
          context,
          'Ajout du mobilier…',
          'add',
          p!,
          args: {
            'types': types,
            'initial': rows(p!, 'items').length,
            'all': all,
            'count': requestedCount,
            'destination': destination ?? '',
            'preferredCenter': preferredCenter,
          },
        );
      } catch (e) {
        if (mounted) toast('Ajout impossible. Le plan est conservé.');
        return;
      }
      if (!mounted ||
          batch == null ||
          planReadOnly ||
          jsonEncode(p!) != before) {
        return;
      }
    }
    change(() {
      if (batch != null) {
        rows(p!, 'items').addAll(rows(batch, 'items'));
        result = AddResult(batch['placed'], batch['remaining']);
      } else {
        result = addFurniture(
          p!,
          types,
          all: all,
          requestedCount: requestedCount,
          layoutDestination: destination ?? '',
          preferredCenter: preferredCenter,
        );
      }
      p!['lastFurnitureAdd'] = {
        'placed': result.placed,
        'remaining': result.remaining,
      };
      if (result.placed > 0) {
        selectOnlyPlanItem(
          preferredCenter == null
              ? rows(p!, 'items').last
              : rows(p!, 'items')[start],
        );
        if (!all) page = 0;
      }
    });
    if (preferredCenter != null) {
      if (result.placed == 0) {
        toast(
          result.remaining == 0
              ? 'Ce modèle est désactivé ou son stock autorisé est épuisé.'
              : 'Aucune place libre compatible avec les dimensions et les dégagements. Le mobilier reste en stock.',
        );
        return;
      }
      final first = rows(p!, 'items')[start];
      final moved =
          Point<double>(
            number(first['x']) + number(first['w']) / 2,
            number(first['y']) + number(first['h']) / 2,
          ).distanceTo(preferredCenter) >
          .001;
      final project = p;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && page == 0 && p == project && selected == first['id']) {
          revealFurniture(first);
        }
      });
      final placed = result.placed == 1
          ? "${first['label']} ajouté sur le plan."
          : "${result.placed} éléments ajoutés sur le plan.";
      toast(
        "$placed${moved ? ' Emplacement demandé indisponible, autre position libre sélectionnée.' : ''}${result.remaining > 0 ? ' Reste en stock : ${result.remaining}.' : ''}",
      );
      return;
    }
    toast(
      '${result.placed} objet(s) ajouté(s) en position libre. ${result.remaining} non placé(s), conservés dans le stock. ${result.placed == 0 && result.remaining == 0 ? 'Types exclus ou stock autorisé épuisé.' : ''}',
    );
  }

  Future<void> assignGroups() async {
    if (eventReadOnly) return;
    final original = jsonEncode(p!);
    final draft = clone(p!);
    final bookings = rows(
      p!,
      'groups',
    ).where((g) => g['waiting'] != true).toList();
    if (bookings.isNotEmpty &&
        bookings.every(isStandBooking) &&
        !tables(p!).any((t) => furnitureUse(t) == furnitureUses[1])) {
      final available = tables(p!)
          .where(
            (t) =>
                t['kind'] == 'table' &&
                furnitureUse(t) == furnitureUses.first &&
                occupancy(p!, t['id']) == 0 &&
                !tableOutsideRoom(p!, t),
          )
          .toList();
      if (available.isNotEmpty) {
        if (!await confirm(
          'Utiliser ces tables pour les stands ?',
          'Les réservations demandent des stands, mais les tables du plan sont encore en places assises. Passer ${available.length} table(s) libres en Stand / exposition : ${available.map((t) => t['label']).join(', ')} ? Les positions et rotations seront conservées.',
        )) {
          return;
        }
        if (!mounted) return;
        if (planReadOnly) return;
        changeFurnitureUsage(
          draft,
          available.map((t) => t['id'] as String).toSet(),
          furnitureUses[1],
        );
      }
    }
    if (!mounted) return;
    final Json? proposed;
    if (bookings.length > 30 || tables(draft).length > 50) {
      try {
        proposed = await _placementDialog(
          context,
          'Attribution des groupes…',
          'allocate',
          draft,
        );
      } catch (e) {
        if (mounted) {
          toast(
            'Calcul impossible. Les attributions précédentes sont conservées.',
          );
        }
        return;
      }
    } else {
      allocate(draft);
      proposed = draft;
    }
    if (!mounted ||
        proposed == null ||
        eventReadOnly ||
        jsonEncode(p!) != original) {
      return;
    }
    final added = newCriticalFindings(p!, proposed);
    if (added.isNotEmpty &&
        !await confirm(
          'Vérifier les attributions',
          added.map((f) => f.title).join('\n'),
        )) {
      return;
    }
    if (!mounted || eventReadOnly || jsonEncode(p!) != original) return;
    change(() {
      p!
        ..clear()
        ..addAll(proposed!);
    }, reason: 'Avant attribution générale');
    final summary = allocationSummary(p!);
    showDialog<void>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('Attribution des groupes'),
        content: Text(
          '${rows(p!, 'groups').any(isStandBooking) ? '${standSummaryLabel(p!)}\n${standAllocationWarnings(p!).join('\n')}\n' : ''}${freeSeating(p!) ? 'Placement libre : aucune attribution automatique des places assises.\n' : ''}${rows(p!, 'groups').any((g) => !isStandBooking(g)) ? '${summary['assigned']} / ${summary['requested']} personnes attribuées.\n${summary['remaining']} encore sans attribution.\n' : ''}${(summary['excluded'] as List).isEmpty ? 'Toutes les tables passent les contrôles géométriques disponibles.' : 'Tables écartées pour conflits ou passage insuffisant : ${(summary['excluded'] as List).join(', ')}. Corriger le plan ou utiliser Aménager la salle puis relancer.'}\nLes attributions verrouillées sont conservées. Vérifier les besoins dans Contrôles.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              setState(() => page = 5);
            },
            child: const Text('Voir les attributions'),
          ),
        ],
      ),
    );
  }

  Future<void> attendanceTargetEdit() async {
    final input = TextEditingController(
      text: p!['attendanceTarget']?.toString() ?? '',
    );
    String? error;
    final result = await showDialog<Json>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Objectif de personnes de l’événement'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Maximum attendu saisi par vous. Repère de préparation indépendant de la capacité réglementaire de la salle. Facultatif ; zéro est une valeur distincte de non renseigné.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: input,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Objectif maximum attendu (facultatif)',
                  ),
                ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, {'target': null}),
              child: const Text('Non renseigné'),
            ),
            FilledButton(
              onPressed: () {
                final text = input.text.trim();
                final value = text.isEmpty ? null : int.tryParse(text);
                if (text.isNotEmpty && (value == null || value < 0)) {
                  update(
                    () => error =
                        'Entier positif ou zéro attendu, ou laisser vide.',
                  );
                  return;
                }
                Navigator.pop(c, {'target': value});
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      change(() {
        p!.remove('layoutGoal');
        p!['attendanceTarget'] = result['target'];
        if (p!['preparationGoal'] is Map && !splitGoals) {
          final goal = p!['preparationGoal'] as Map;
          if (result['target'] == null) {
            goal.remove('people');
          } else {
            goal['people'] = result['target'];
          }
        }
      });
    }
  }

  Widget workspaceCounters(Json stats) {
    final expanded = countersExpanded ?? widget.store.showCounters;
    final colors = Theme.of(context).colorScheme;
    final entries = [
      (
        'Objectif maximum attendu',
        'Objectif',
        stats['target']?.toString() ?? 'Non renseigné',
      ),
      ('Réservations (groupes)', 'Groupes', '${stats['reservations']}'),
      ('Personnes réservées', 'Inscrits', '${stats['reserved']}'),
      ('Capacité utilisable totale', 'Capacité', '${stats['capacity']}'),
      ('Personnes attribuées', 'Placés', '${stats['assigned']}'),
      ('Places encore libres', 'Places libres', '${stats['free']}'),
    ];
    final alerts = stats['alerts'] as List;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, expanded ? 6 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('toggle-counters'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: colors.onSurface,
              ),
              onPressed: () async {
                setState(() => countersExpanded = !expanded);
                try {
                  await widget.store.saveCounters(!expanded);
                } catch (_) {
                  if (mounted) {
                    toast('Affichage modifié pour cette session seulement.');
                  }
                }
              },
              icon: Tooltip(
                message: expanded
                    ? 'Réduire les compteurs'
                    : 'Développer les compteurs',
                child: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 19,
                ),
              ),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Compteurs de l’événement',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  if (!expanded && alerts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(
                        Icons.warning_amber,
                        size: 16,
                        color: colors.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            LayoutBuilder(
              builder: (c, space) {
                final cols = space.maxWidth >= 740
                    ? 6
                    : space.maxWidth >= 360
                    ? 3
                    : 2;
                const gap = 6.0;
                final width = (space.maxWidth - (cols - 1) * gap) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final e in entries)
                      Container(
                        key: ValueKey('workspace-${e.$1}'),
                        width: width,
                        decoration: BoxDecoration(
                          color: e == entries.first
                              ? colors.primaryContainer.withValues(alpha: .5)
                              : surfaceFor(Colors.white, elevated: true),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: .55),
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 6, 6, 5),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: e == entries.first ? 26 : 0,
                                    ),
                                    child: Tooltip(
                                      message: e.$1,
                                      child: Text(
                                        e.$2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 30,
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              e.$3,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize:
                                                    e.$3 == 'Non renseigné'
                                                    ? 13
                                                    : 20,
                                                color: e == entries.last
                                                    ? colors.primary
                                                    : colors.onSurface,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (e == entries.first)
                              Positioned(
                                top: 2,
                                right: 3,
                                width: 26,
                                height: 26,
                                child: IconButton.filledTonal(
                                  tooltip: 'Modifier l’objectif',
                                  style: IconButton.styleFrom(
                                    backgroundColor: colors.primary,
                                    foregroundColor: colors.onPrimary,
                                    minimumSize: const Size.square(26),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: eventReadOnly
                                      ? null
                                      : splitGoals ||
                                            !eventBookingModes(p!)
                                                .contains(assignmentModes.first)
                                      ? editPreparationGoal
                                      : attendanceTargetEdit,
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            for (final text in alerts)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  text,
                  style: TextStyle(fontSize: 12, color: colors.error),
                ),
              ),
            if (rows(p!, 'groups').any(isStandBooking))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(standSummaryLabel(p!)),
              ),
          ],
        ],
      ),
    );
  }

  Json joinGapFormValues(Json owner) {
    final resolved = owner['joinGap'] != null
        ? owner
        : tableJoinSettings(p!, owner);
    return {
      ...owner,
      '_joinGapMode': owner['joinGap'] == null ? 'Hériter' : 'Personnaliser',
      '_joinGapM': number(resolved['joinGap']),
      '_joinGapSides': resolved['joinGapSides'] ?? joinGapSideNames.first,
    };
  }

  void saveJoinGapForm(Json owner) {
    if (owner.remove('_joinGapMode') == 'Personnaliser') {
      owner['joinGap'] = number(owner['_joinGapM']);
      owner['joinGapSides'] = owner['_joinGapSides'];
    } else {
      owner.remove('joinGap');
      owner.remove('joinGapSides');
    }
    owner.remove('_joinGapM');
    owner.remove('_joinGapSides');
  }

  Future<void> joinGapDefaultsEdit() async {
    final value = await form(
      'Jonctions — réglage général du mobilier',
      {...joinGapFormValues(p!), '_joinGapMode': 'Personnaliser'},
      {
        '_joinGapM': 'Espacement entre tables jointes (m, 0 = contact)',
        '_joinGapSides': 'Bords concernés',
      },
      numeric: {'_joinGapM'},
      choices: {'_joinGapSides': joinGapSideNames},
    );
    if (value == null) return;
    saveJoinGapForm(value);
    change(() {
      p!['joinGap'] = value['joinGap'];
      p!['joinGapSides'] = value['joinGapSides'];
    });
    toast(
      'Réglage enregistré. Les positions restent conservées ; relancer la disposition pour appliquer les nouveaux écarts.',
    );
  }

  Widget joiningSettings() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 235,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey('${p!['id']}-${p!['joining']}'),
                initialValue: '${p!['joining'] ?? 'Aucun'}',
                decoration: const InputDecoration(
                  labelText: 'Accolement autorisé dans ce plan',
                ),
                items: joiningModes
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (m) => change(() => p!['joining'] = m),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('join-gap-defaults'),
              onPressed: joinGapDefaultsEdit,
              icon: const Icon(Icons.settings_ethernet),
              label: Text(
                'Écart : ${(number(p!['joinGap']) * 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} cm',
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Text(
                'Centres alignés. Écart : table → type → réglage général. Le plus grand écart est retenu une seule fois. Rondes séparées.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> addObject([String kind = 'obstacle']) async {
    if (kind == 'image') {
      await imageEditor();
      return;
    }
    if (['info', 'text', 'arrow'].contains(kind)) {
      await annotationEditor(kind);
      return;
    }
    if (planReadOnly) return;
    final v = await form(
      'Ajouter au plan',
      {
        'id': uid(),
        'kind': kind,
        'label': objectLabels[kind] ?? 'Obstacle',
        '_zoneAmendable': 'Non',
        'zoneColor': kind == 'obstacle' ? 'Gris' : 'Bleu',
        'obstacleHeight': defaultObstacleHeight,
        'stageGap': 0.0,
        'baseZ': 0.0,
        'zoneHeight': 0.0,
        'shape': 'rectangle',
        'x': 1.0,
        'y': 1.0,
        'w': 1.0,
        'h': 1.0,
        'fixed': false,
      },
      {
        'label': 'Libellé (zone personnalisable)',
        'kind': 'Fonction',
        'shape': 'Forme',
        'w': 'Longueur / diamètre (m)',
        'h': 'Largeur (m)',
        'baseZ': 'Hauteur de départ Z (m, 0 = sol)',
        'zoneHeight': 'Épaisseur 3D (m, 0 = surface plane)',
        'obstacleHeight': 'Hauteur de l’obstacle (m)',
        'zoneColor': 'Couleur',
        'zoneFill': 'Remplissage',
        '_zoneAmendable': 'Zone aménageable',
        'stage': 'Utiliser cette zone comme scène',
        'opening': 'Sens d’ouverture de la porte',
        'doorPmr': 'Accès PMR',
        'stageGap': 'Passage devant la scène (m, 0 = contact possible)',
      },
      choices: {
        'kind': ['obstacle', 'zone', 'entry', 'exit', 'door'],
        'zoneColor': zoneColors.keys.toList(),
        'zoneFill': zoneFills,
        '_zoneAmendable': ['Non', 'Oui'],
        'stage': ['Non', 'Oui'],
        'opening': doorOpenings,
        'doorPmr': ['Non', 'Oui'],
        'shape': ['rectangle', 'carré', 'cercle', 'triangle'],
      },
      numeric: {'w', 'h', 'baseZ', 'zoneHeight', 'obstacleHeight', 'stageGap'},
      autoObjectLabel: true,
      fieldLabel: (values, key, label) =>
          key == 'baseZ' && values['kind'] == 'obstacle'
          ? 'Départ Z hors zone aménageable (m)'
          : label,
      fieldVisible: (values, key) => switch (key) {
        'obstacleHeight' => values['kind'] == 'obstacle',
        'opening' || 'doorPmr' => values['kind'] == 'door',
        'stageGap' => values['kind'] == 'zone' && values['stage'] == 'Oui',
        '_zoneAmendable' =>
          values['kind'] == 'zone' && values['stage'] == 'Oui',
        'stage' => false,
        'zoneHeight' => values['kind'] == 'zone',
        'baseZ' || 'zoneColor' || 'zoneFill' => hasPlanStyle(values),
        _ => true,
      },
    );
    if (v != null) {
      if (!hasPlanStyle(v)) {
        v.remove('baseZ');
        v.remove('zoneColor');
        v.remove('zoneFill');
      }
      if (v['kind'] != 'door') {
        v.remove('doorSign');
        v.remove('opening');
        v.remove('doorPmr');
      }
      if (v['kind'] != 'obstacle') v.remove('obstacleHeight');
      if (v['kind'] != 'zone') v.remove('zoneHeight');
      final amendable = v.remove('_zoneAmendable') == 'Oui';
      if (v['kind'] == 'zone') v['zoneExclusion'] = amendable ? 'Non' : 'Oui';
      if (['cercle', 'carré'].contains(v['shape'])) v['h'] = v['w'];
      change(() {
        saveStageChoice(p!, v);
        rows(p!, 'items').add(v);
        selectOnlyPlanItem(v);
      });
    }
  }

  Future<void> itemEdit(Json t) async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    if (t['kind'] == 'image') {
      await imageEditor(t);
      return;
    }
    if (isPlanAnnotation(t)) {
      await annotationEditor(t['kind'], t);
      return;
    }
    if (t['kind'] == 'other') {
      await otherFurnitureEditor(t);
      return;
    }
    if (isSeatingFurniture(t) && t['kind'] != 'table') {
      await seatFurnitureEdit(t);
      return;
    }
    final v = await form(
      'Modifier ${t['label']}',
      {
        ...t,
        if (hasPlanStyle(t)) ...{
          'zoneColor': planColorName(t),
          'zoneFill': planFill(t),
        },
        if (t['kind'] == 'table') 'usage': furnitureUse(t),
        if (t['kind'] == 'table')
          'numberLocked': t['numberLocked'] == true ? 'Oui' : 'Non',
        if (isPlanAccess(t))
          'accessAudience': t['accessAudience'] ?? accessAudiences.first,
        if (canIncludeInProximity(t))
          'proximityEnabled': t['proximityEnabled'] ?? 'Non',
        if (t['kind'] == 'table') ...joinGapFormValues(t),
        if (t['kind'] == 'table') '_applyJoinGapNow': 'Oui',
        if (t['kind'] == 'zone')
          '_zoneAmendable': isLayoutArea(t) ? 'Oui' : 'Non',
        if (t['kind'] == 'obstacle')
          'obstacleHeight': t['obstacleHeight'] ?? defaultObstacleHeight,
        if (t['kind'] == 'zone') 'stageGap': t['stageGap'] ?? 0.0,
        if (hasPlanStyle(t)) 'baseZ': t['baseZ'] ?? 0.0,
        if (t['kind'] == 'zone') 'zoneHeight': t['zoneHeight'] ?? 0.0,
        if (t['kind'] == 'zone') 'mainAisle': t['mainAisle'] ?? 'Non',
        if (t['kind'] == 'zone')
          'stage': preferredStage(p!)?['id'] == t['id'] ? 'Oui' : 'Non',
        if (t['kind'] == 'zone')
          'parcoursAccess': t['parcoursAccess'] ?? 'À exclure',
        if (t['kind'] == 'zone')
          'parcoursPassage': t['parcoursPassage'] ?? 'Non',
      },
      {
        'label': 'Libellé',
        if (isPlanAccess(t))
          'accessAudience':
              rows(p!, 'items').where((i) => i['kind'] == t['kind']).length == 1
              ? 'Public autorisé (accès unique : commun à tous)'
              : 'Public autorisé',
        if (canIncludeInProximity(t))
          'proximityEnabled': 'Inclure dans les préférences de proximité',
        'x': 'X (m)',
        'y': 'Y (m)',
        'w': 'Longueur / diamètre (m)',
        'h': 'Largeur (m)',
        if (t['kind'] == 'zone') 'baseZ': 'Hauteur de départ Z (m, 0 = sol)',
        if (t['kind'] == 'obstacle') ...{
          'baseZ': 'Départ Z hors zone aménageable (m)',
          'obstacleHeight': 'Hauteur de l’obstacle (m)',
        },
        if (t['kind'] == 'zone')
          'zoneHeight': 'Épaisseur 3D (m, 0 = surface plane)',
        if (hasPlanStyle(t)) ...{
          'zoneColor': 'Couleur',
          'zoneFill': 'Remplissage',
        },
        if (t['kind'] == 'zone') ...{
          '_zoneAmendable': 'Zone aménageable',
          'stage': 'Utiliser cette zone comme scène',
          'stageGap': 'Passage devant la scène (m, 0 = contact possible)',
          'mainAisle': 'Allée principale pour le placement PMR',
          if (parcoursAvailable(p!))
            'parcoursAccess': 'Rôle dans le parcours visiteurs',
          if (parcoursAvailable(p!))
            'parcoursPassage': 'Traversable par les visiteurs (allée)',
        },
        if (t['kind'] == 'table') ...{
          'usage': 'Usage',
          'numberLocked': 'Conserver ce numéro lors d’une renumérotation',
          'note': 'Note d’organisation (interne)',
          '_joinGapMode': 'Jonctions : hériter du type ou personnaliser',
          '_joinGapM': 'Espacement de jonction (m, 0 = contact)',
          '_joinGapSides': 'Bords concernés (suivent la rotation)',
          '_applyJoinGapNow':
              'Appliquer l’écart aux jonctions existantes maintenant',
          'capacity': 'Capacité individuelle (0 = service)',
          'seating': 'Assises',
          'sides': 'Côtés assis',
          'seatSide': 'Côté assis si un seul côté',
        },
        if (t['kind'] == 'door') ...{
          'opening': 'Sens d’ouverture de la porte',
          'doorPmr': 'Accès PMR',
        },
      },
      fieldVisible: (values, key) => key == 'stageGap'
          ? values['stage'] == 'Oui'
          : t['kind'] != 'table' ||
                (!['seating', 'sides', 'seatSide'].contains(key) ||
                    values['usage'] == furnitureUses.first &&
                        (key != 'seatSide' || values['sides'] == 'Un côté')),
      extraContent:
          t['kind'] == 'table' && furnitureUse(t) == furnitureUses.first
          ? TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pop(<String, dynamic>{'_seatEditor': true}),
              child: const Text('Places numérotées et réservées'),
            )
          : null,
      numeric: {
        'w',
        'h',
        if (t['kind'] == 'obstacle') 'obstacleHeight',
        if (t['kind'] == 'zone') 'stageGap',
        if (hasPlanStyle(t)) 'baseZ',
        if (t['kind'] == 'zone') 'zoneHeight',
        if (t['kind'] == 'table') '_joinGapM',
      },
      integer: {if (t['kind'] == 'table') 'capacity'},
      choices: {
        if (isPlanAccess(t)) 'accessAudience': accessAudiences,
        if (canIncludeInProximity(t)) 'proximityEnabled': ['Non', 'Oui'],
        if (t['kind'] == 'table') '_joinGapMode': ['Hériter', 'Personnaliser'],
        if (t['kind'] == 'table') '_joinGapSides': joinGapSideNames,
        if (t['kind'] == 'table') '_applyJoinGapNow': ['Oui', 'Non'],
        if (hasPlanStyle(t)) ...{
          'zoneColor': zoneColors.keys.toList(),
          'zoneFill': zoneFills,
        },
        if (t['kind'] == 'zone') ...{
          '_zoneAmendable': ['Non', 'Oui'],
          'stage': ['Non', 'Oui'],
          'mainAisle': ['Non', 'Oui'],
          if (parcoursAvailable(p!)) 'parcoursAccess': parcoursZoneAccess,
          if (parcoursAvailable(p!)) 'parcoursPassage': ['Non', 'Oui'],
        },
        if (t['kind'] == 'table') 'usage': furnitureUses,
        if (t['kind'] == 'table') 'numberLocked': ['Non', 'Oui'],
        if (t['kind'] == 'table') 'seating': ['Chaises', 'Bancs', 'Mixte'],
        if (t['kind'] == 'table') 'sides': seatingModes,
        if (t['kind'] == 'table') 'seatSide': seatingSideNames,
        if (t['kind'] == 'door') ...{
          'opening': doorOpenings,
          'doorPmr': ['Non', 'Oui'],
        },
      },
    );
    if (v?['_seatEditor'] == true) {
      await numberedSeatsEdit(t);
      return;
    }
    if (v != null) {
      if (t['kind'] == 'zone') {
        v['zoneExclusion'] = v.remove('_zoneAmendable') == 'Oui'
            ? 'Non'
            : 'Oui';
      }
      if (t['kind'] == 'table') {
        saveJoinGapForm(v);
        v['numberLocked'] = v['numberLocked'] == 'Oui';
      }
      for (final k in ['x', 'y']) {
        final n = double.tryParse('${v[k]}'.replaceAll(',', '.'));
        if (n == null || !n.isFinite || n < 0) {
          toast('Position positive en mètres attendue.');
          return;
        }
        v[k] = n;
      }
      if (['cercle', 'carré'].contains(v['shape'])) v['h'] = v['w'];
      final applyGap = v.remove('_applyJoinGapNow') == 'Oui';
      if (v['capacity'] != 0 &&
          furnitureUse(t) != furnitureUse(v) &&
          !await confirm(
            'Changer l’usage ?',
            'Les attributions de cette pièce seront retirées. Les réservations et la disposition restent conservées.',
          )) {
        return;
      }
      final before = clone(p!);
      String? result;
      change(() {
        if (furnitureUse(t) != furnitureUse(v)) {
          changeFurnitureUsage(p!, {t['id'] as String}, furnitureUse(v));
        }
        saveStageChoice(p!, v);
        rows(p!, 'items')[rows(p!, 'items').indexOf(t)] = v;
        if (applyGap && t['kind'] == 'table') {
          result = applyTableJoinGapLocally(p!, before, v['id'] as String);
        }
      });
      if (result != null) toast(result!);
    }
  }

  Future<void> groupEdit([Json? g]) async {
    final counts = g == null
        ? (wheelchairs: 0, other: 0, companions: 0)
        : reservationMobility(g);
    MobilityCounts requested(Json values) => (
      wheelchairs: values['_mobilityWheelchairs'] as int,
      other: values['_mobilityOther'] as int,
      companions: values['_mobilityCompanions'] as int,
    );
    final bookingModes = eventBookingModes(p!);
    if (g != null &&
        !bookingModes.contains(g['bookingKind'] ?? assignmentModes.first)) {
      bookingModes.add(g['bookingKind'] ?? assignmentModes.first);
    }
    final defaultMode = bookingModes.contains(eventAssignmentMode(p!))
        ? eventAssignmentMode(p!)
        : bookingModes.first;
    var openIndividuals = false;
    final draftPreferences = g == null
        ? <String, String>{}
        : reservationPreferences(p!, g);
    final draftPlaces = g == null
        ? <String, String>{}
        : reservationPlacePreferences(g);
    bool editedPreferences = false;
    final v = await form(
      'Réservation',
      {
        'id': uid(),
        'bookingKind': g == null
            ? defaultMode
            : g['bookingKind'] ?? assignmentModes.first,
        'standUnit': p!['standUnit'] ?? standUnits.first,
        'requestedTables': 1,
        'requestedMetres': 3.0,
        'shareTable': 'Oui',
        'requestedType': '',
        'contact': '',
        'email': '',
        'phone': '',
        'childChairs': 0,
        'waiting': false,
        'standAlloc': <Json>[],
        'name': '',
        'count': 4,
        'meal': 'Normal',
        'allergy': '',
        'needs': '',
        'companion': 'Non',
        '_mobilityWheelchairs': counts.wheelchairs,
        '_mobilityOther': counts.other,
        '_mobilityCompanions': counts.companions,
        'alloc': <Json>[],
        'locked': false,
        'reserved': '',
        ...?g,
      },
      {
        'bookingKind': 'Réservation pour',
        'name': 'Nom du groupe ou du référent',
        'count': 'Nombre de personnes',
        'contact': 'Contact (facultatif)',
        'email': 'Adresse e-mail (facultatif)',
        'phone': 'Téléphone (facultatif)',
        'standUnit': 'Demande de stand : unité',
        'requestedTables': 'Nombre de tables demandé',
        'requestedMetres': 'Mètres linéaires demandés',
        'requestedType': 'Modèle de table souhaité',
        'shareTable': 'Partager une table en mode métrage',
        'childChairs':
            'Chaises enfant (stock encore disponible : ${max(0, childChairStock(p!) - reservedChildChairs(p!, exceptId: g?['id']))})',
        if (mealsEnabled(p!)) 'meal': 'Repas par défaut',
        if (mealsEnabled(p!)) 'allergy': 'Allergies (complément)',
        '_mobilityWheelchairs': 'Personnes en fauteuil roulant',
        '_mobilityOther': 'Personnes avec un autre besoin de mobilité',
        '_mobilityCompanions': 'Nombre d’accompagnants',
        'note': 'Note d’organisation (interne)',
      },
      contextualContent: (values) =>
          ![
            '_mobilityWheelchairs',
            '_mobilityOther',
          ].any((k) => (int.tryParse('${values[k]}') ?? 0) > 0)
          ? null
          : const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Une place PMR peut réduire la capacité de la table. Pour réserver le dégagement avant l’attribution, sélectionnez une table puis « Places adaptées ». Après une modification, vérifiez les passages dans « Contrôles ».',
              ),
            ),
      fieldVisible: (values, key) {
        if (key == 'bookingKind') return bookingModes.length > 1;
        final stand = values['bookingKind'] == assignmentModes[1];
        if ([
          'standUnit',
          'requestedTables',
          'requestedMetres',
          'requestedType',
          'shareTable',
        ].contains(key)) {
          return stand &&
              (key != 'requestedTables' || values['standUnit'] == 'Tables') &&
              (key != 'requestedMetres' && key != 'shareTable' ||
                  values['standUnit'] == 'Mètres linéaires');
        }
        if (['meal', 'allergy'].contains(key)) {
          return !stand && mealsEnabled(p!);
        }
        return true;
      },
      choiceLabels: {
        for (final t in rows(p!, 'types'))
          t['id'] as String: t['name'] as String,
      },
      choices: {
        if (mealsEnabled(p!)) 'meal': List<String>.from(p!['meals']),
        'bookingKind': bookingModes,
        'standUnit': standUnits,
        'shareTable': ['Oui', 'Non'],
        'requestedType': [
          '',
          ...rows(p!, 'types')
              .where(
                (t) => ![
                  'banc',
                  'chaise',
                  'chaise enfant',
                  'emplacement PMR',
                  'autre',
                ].contains(t['shape']),
              )
              .map((t) => t['id'] as String),
        ],
      },
      validate: (values) =>
          childChairReservationError(p!, values) ??
          mobilityCountError(values['count'], requested(values)),
      bookingForm: true,
      advancedFields: {'note', 'allergy', 'meal'},
      preferenceSection: (draft) => StatefulBuilder(
        builder: (c, rebuild) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.compare_arrows),
          title: const Text('Préférences de placement'),
          subtitle: Text(
            editedPreferences ||
                    draftPreferences.isNotEmpty ||
                    draftPlaces.isNotEmpty
                ? '${draftPreferences.length + draftPlaces.length} souhait(s) de proximité ou d’éloignement'
                : 'Rapprocher ou éloigner des groupes, choisir un accès ou une zone',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final preview = clone(draft);
            preview['count'] =
                int.tryParse('${preview['count']}')?.clamp(1, 10000) ?? 1;
            if ('${preview['name']}'.trim().isEmpty) {
              preview['name'] = 'la nouvelle réservation';
            }
            for (final key in [
              '_mobilityWheelchairs',
              '_mobilityOther',
              '_mobilityCompanions',
            ]) {
              preview[key] = int.tryParse('${preview[key]}') ?? 0;
            }
            if (mobilityCountError(preview['count'], requested(preview)) ==
                null) {
              setReservationMobility(preview, requested(preview));
            }
            await proximityEdit(
              preview,
              onDraft: (groups, places) {
                draftPreferences
                  ..clear()
                  ..addAll(groups);
                draftPlaces
                  ..clear()
                  ..addAll(places);
                editedPreferences = true;
              },
              initialGroups: draftPreferences,
              initialPlaces: draftPlaces,
            );
            if (c.mounted) rebuild(() {});
          },
        ),
      ),
      individualSection: StatefulBuilder(
        builder: (c, update) => CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Détailler les participants après enregistrement'),
          value: openIndividuals,
          onChanged: (value) => update(() => openIndividuals = value == true),
        ),
      ),
      integer: {
        'count',
        'requestedTables',
        'childChairs',
        '_mobilityWheelchairs',
        '_mobilityOther',
        '_mobilityCompanions',
      },
      numeric: {'requestedMetres'},
    );
    if (v != null) {
      final childError = childChairReservationError(p!, v);
      if (childError != null) {
        toast(childError);
        return;
      }
      final duplicates = similarReservations(p!, v);
      if (duplicates.isNotEmpty &&
          !await confirm(
            'Réservation similaire',
            'Une réservation porte le même nom ou contact : ${duplicates.map((g) => g['name']).join(', ')}. Conserver cette réservation distincte ?',
          )) {
        return;
      }
      if (g != null &&
          (g['bookingKind'] ?? assignmentModes.first) != v['bookingKind'] &&
          !await confirm(
            'Changer le mode de réservation ?',
            'Les attributions de cette réservation seront retirées. Identités et préférences sont conservées.',
          )) {
        return;
      }
      final previousCount = g?['count'] as int?;
      final mobility = requested(v);
      v.removeWhere((key, _) => key.startsWith('_mobility'));
      change(() {
        if (g == null) {
          setReservationMobility(v, mobility);
          rows(p!, 'groups').add(v);
        } else {
          if ((g['bookingKind'] ?? assignmentModes.first) !=
              (v['bookingKind'] ?? assignmentModes.first)) {
            v['alloc'] = <Json>[];
            v['standAlloc'] = <Json>[];
            for (final seat in (v['seats'] as List? ?? [])) {
              seat.remove('table');
              seat.remove('slot');
            }
          }
          resizeReservation(v, v['count'], previousCount: g['count']);
          setReservationMobility(v, mobility);
          rows(p!, 'groups')[rows(p!, 'groups').indexOf(g)] = v;
        }
        if (editedPreferences) {
          final allowed = groupProximityTargets(
            p!,
            v,
          ).map((i) => i['id']).toSet();
          v['placeProximity'] = {
            for (final e in draftPlaces.entries)
              if (allowed.contains(e.key)) e.key: e.value,
          };
          for (final other in rows(p!, 'groups')) {
            if (other['id'] != v['id']) {
              setReservationPreference(
                p!,
                v,
                other['id'],
                draftPreferences[other['id']],
              );
            }
          }
        }
      });
      if (previousCount != null && previousCount != v['count']) {
        final assigned = (v['alloc'] as List).fold<int>(
          0,
          (sum, a) => sum + (a['count'] as int),
        );
        final remaining = max(0, (v['count'] as int) - assigned);
        toast(
          'Effectif modifié : $previousCount → ${v['count']} personnes. $assigned attribuées, $remaining à placer.',
        );
      }
      if (openIndividuals && mounted) await anonymousSeats(v);
    }
  }

  Future<void> proximityEdit(
    Json group, {
    Map<String, String>? initialGroups,
    Map<String, String>? initialPlaces,
    void Function(Map<String, String>, Map<String, String>)? onDraft,
  }) async {
    final others = rows(
      p!,
      'groups',
    ).where((g) => g['id'] != group['id']).toList();
    final draft = initialGroups == null
        ? reservationPreferences(p!, group)
        : Map<String, String>.of(initialGroups);
    final placeDraft = initialPlaces == null
        ? reservationPlacePreferences(group)
        : Map<String, String>.of(initialPlaces);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text('Proximité de ${group['name']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Préférences entre réservations, dans les deux sens, et avec les zones et accès activés sur le plan. Proche : repère 3 m. Loin : repère ${farPreferenceDistance(p!).toStringAsFixed(1)} m. Distances entre centres des tables ; priorité à l’éloignement si les souhaits se concurrencent. Relancer l’attribution après modification.',
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'Accès : une entrée ou sortie unique est commune à tous. Avec plusieurs accès, les choix tiennent compte de la mobilité des personnes du groupe, accompagnants compris.',
                    ),
                  ),
                  if (proximityTargets(p!).any(
                    (item) =>
                        !accessCompatible(p!, item, group) &&
                        placeDraft.containsKey(item['id']),
                  ))
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text(
                        'Un souhait enregistré concerne un accès devenu incompatible. Il sera retiré en enregistrant ces préférences.',
                      ),
                    ),
                  ...groupProximityTargets(p!, group).map(
                    (place) => Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('proximity-place-${place['id']}'),
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: proximityTargetName(place),
                        ),
                        initialValue: placeDraft[place['id']] ?? '',
                        items: const [
                          DropdownMenuItem(
                            value: '',
                            child: Text('Sans préférence'),
                          ),
                          DropdownMenuItem(
                            value: 'near',
                            child: Text('Proche'),
                          ),
                          DropdownMenuItem(value: 'far', child: Text('Loin')),
                        ],
                        onChanged: (value) => update(() {
                          placeDraft.remove(place['id']);
                          if (value != null && value.isNotEmpty) {
                            placeDraft[place['id'] as String] = value;
                          }
                        }),
                      ),
                    ),
                  ),
                  ...others.map(
                    (other) => Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: InputDecoration(labelText: other['name']),
                        initialValue: draft[other['id']] ?? '',
                        items: const [
                          DropdownMenuItem(
                            value: '',
                            child: Text('Sans préférence'),
                          ),
                          DropdownMenuItem(
                            value: 'near',
                            child: Text('Proche de ce groupe'),
                          ),
                          DropdownMenuItem(
                            value: 'far',
                            child: Text('Loin de ce groupe'),
                          ),
                        ],
                        onChanged: (value) => update(() {
                          draft.remove(other['id']);
                          if (value != '') {
                            draft[other['id'] as String] = value!;
                          }
                        }),
                      ),
                    ),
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
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                onDraft == null ? 'Enregistrer' : 'Valider les souhaits',
              ),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      if (onDraft != null) {
        onDraft(draft, placeDraft);
        return;
      }
      change(() {
        final allowed = groupProximityTargets(
          p!,
          group,
        ).map((item) => item['id']).toSet();
        group['placeProximity'] = {
          for (final entry in placeDraft.entries)
            if (allowed.contains(entry.key)) entry.key: entry.value,
        };
        for (final other in others) {
          setReservationPreference(
            p!,
            group,
            other['id'] as String,
            draft[other['id']],
          );
        }
      });
      toast(
        'Préférences enregistrées. Relancer l’attribution automatique pour les prendre en compte.',
      );
    }
  }

  Future<void> allocationEdit(Json g) async {
    if (g['waiting'] == true) {
      toast('Confirmer la réservation avant de l’attribuer.');
      return;
    }
    if (isStandBooking(g)) {
      await standAllocationEdit(g);
      return;
    }
    final ts = tables(p!).where((t) => t['kind'] != 'other').toList();
    final counts = {
      for (final t in ts)
        t['id'] as String: TextEditingController(
          text:
              '${(g['alloc'] as List).where((a) => a['table'] == t['id']).fold<int>(0, (s, a) => s + (a['count'] as int))}',
        ),
    };
    var locked = g['locked'] == true;
    var reserved = '${g['reserved'] ?? ''}';
    var separate = '${g['separate'] ?? ''}';
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text('Tables de ${g['name']}'),
          content: SizedBox(
            width: 470,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${g['count']} places. Une attribution manuelle peut nécessiter une correction des passages.',
                  ),
                  const SizedBox(height: 12),
                  ...ts.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        controller: counts[t['id']],
                        decoration: InputDecoration(
                          labelText:
                              '${t['label']} • ${effectiveCapacity(p!, t)} places utilisables (${t['capacity']} déclarées)',
                        ),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    value: locked,
                    onChanged: (v) => update(() => locked = v!),
                    title: const Text(
                      'Conserver ces attributions lors du placement auto',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: ts.any((t) => t['id'] == reserved)
                        ? reserved
                        : '',
                    decoration: const InputDecoration(
                      labelText: 'Table imposée au placement automatique',
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Aucune')),
                      ...ts.map(
                        (t) => DropdownMenuItem(
                          value: t['id'] as String,
                          child: Text(t['label']),
                        ),
                      ),
                    ],
                    onChanged: (v) => reserved = v!,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue:
                        rows(p!, 'groups').any((v) => v['id'] == separate)
                        ? separate
                        : '',
                    decoration: const InputDecoration(
                      labelText: 'Séparé de ce groupe (tables différentes)',
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Aucun')),
                      ...rows(p!, 'groups')
                          .where((v) => v['id'] != g['id'])
                          .map(
                            (v) => DropdownMenuItem(
                              value: v['id'] as String,
                              child: Text(v['name']),
                            ),
                          ),
                    ],
                    onChanged: (v) => separate = v!,
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                var sum = 0;
                for (final t in ts) {
                  final n = int.tryParse(counts[t['id']]!.text);
                  if (n == null || n < 0) {
                    update(() => error = 'Entiers positifs ou zéro attendus.');
                    return;
                  }
                  sum += n;
                }
                if (sum > g['count']) {
                  update(() => error = 'Effectif du groupe dépassé.');
                  return;
                }
                final trial = clone(p!);
                final draft = rows(
                  trial,
                  'groups',
                ).firstWhere((v) => v['id'] == g['id']);
                draft['alloc'] = [
                  for (final t in ts)
                    if (int.parse(counts[t['id']]!.text) > 0)
                      {
                        'table': t['id'],
                        'count': int.parse(counts[t['id']]!.text),
                      },
                ];
                final geo = PlanGeometry(trial, rows(trial, 'items'));
                for (final t in ts) {
                  if (int.parse(counts[t['id']]!.text) == 0) continue;
                  final available = geo.capacity(t);
                  if (occupancy(trial, t['id']) > available) {
                    update(
                      () => error =
                          '${t['label']} : capacité dépassée. $available places utilisables après prise en compte des besoins du groupe.',
                    );
                    return;
                  }
                }
                Navigator.pop(c, true);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      change(() {
        g['alloc'] = ts
            .where((t) => int.parse(counts[t['id']]!.text) > 0)
            .map(
              (t) => {
                'table': t['id'],
                'count': int.parse(counts[t['id']]!.text),
              },
            )
            .toList();
        g['locked'] = locked;
        g['reserved'] = reserved;
        g['separate'] = separate;
        g['placementReview'] = false;
      });
    }
  }

  Future<void> adaptedPlacesEdit(Json table) async {
    final draft = clone(table);
    final places = adaptedPlaces(draft).map(clone).toList();
    draft['adaptedPlaces'] = places;
    String? error;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final capacity = effectiveCapacity(p!, draft);
          return KeyboardDialog(
            title: Text('Places adaptées • ${table['label']}'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Réserver un emplacement pour un fauteuil. La largeur supplémentaire réduit la capacité : une place ordinaire suit le réglage de confort de l’événement. La profondeur réserve le dégagement des assises. Dimensions à ajuster à votre situation.',
                    ),
                    if (p!['comfort'] != null)
                      Text(
                        'Minimums de l’événement : ${eventComfort(p!)["pmrSeatWidth"]} m de largeur et ${eventComfort(p!)["pmrDepth"]} m de profondeur. Un emplacement individuel peut réserver davantage.',
                      ),
                    Text(
                      '${table['capacity']} places déclarées → $capacity places utilisables ; ${occupancy(p!, table['id'])} personnes attribuées.',
                    ),
                    for (var index = 0; index < places.length; index++)
                      Padding(
                        key: ObjectKey(places[index]),
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          children: [
                            DropdownButtonFormField<int>(
                              isExpanded: true,
                              initialValue:
                                  (places[index]['slot'] as int) < capacity
                                  ? places[index]['slot']
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Emplacement sur la table',
                              ),
                              items: [
                                for (var n = 0; n < capacity; n++)
                                  DropdownMenuItem(
                                    value: n,
                                    child: Text('Place ${n + 1}'),
                                  ),
                              ],
                              onChanged: (v) => places[index]['slot'] = v,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${places[index]['width']}',
                                    decoration: const InputDecoration(
                                      labelText: 'Largeur (m)',
                                    ),
                                    onChanged: (v) => update(
                                      () => places[index]['width'] = v,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '${places[index]['depth']}',
                                    decoration: const InputDecoration(
                                      labelText: 'Profondeur (m)',
                                    ),
                                    onChanged: (v) => update(
                                      () => places[index]['depth'] = v,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Retirer cet emplacement adapté',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () =>
                                      update(() => places.removeAt(index)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Ajouter un emplacement adapté'),
                      onPressed: capacity <= places.length
                          ? null
                          : () => update(() {
                              final used = places.map((v) => v['slot']).toSet();
                              places.add({
                                'slot': List.generate(
                                  capacity,
                                  (i) => i,
                                ).firstWhere((i) => !used.contains(i)),
                                'width': number(
                                  eventComfort(p!)['pmrSeatWidth'],
                                ),
                                'depth': number(eventComfort(p!)['pmrDepth']),
                              });
                            }),
                    ),
                    if (occupancy(p!, table['id']) > capacity)
                      const Text(
                        'La capacité sera dépassée : réattribuer les personnes après enregistrement.',
                        style: TextStyle(color: Colors.red),
                      ),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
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
                onPressed: () {
                  final slots = <int>{};
                  for (final place in places) {
                    final width = number(place['width'], double.nan),
                        depth = number(place['depth'], double.nan);
                    final slot = place['slot'] as int?;
                    if (!width.isFinite ||
                        width < .6 ||
                        width > 3 ||
                        !depth.isFinite ||
                        depth < .55 ||
                        depth > 3 ||
                        slot == null ||
                        slot < 0 ||
                        slot >= capacity ||
                        !slots.add(slot)) {
                      update(
                        () => error = 'Choisir des places distinctes utilisables, une largeur de 0,60 à 3 m et une profondeur de 0,55 à 3 m.',
                      );
                      return;
                    }
                    place['width'] = width;
                    place['depth'] = depth;
                  }
                  Navigator.pop(c, true);
                },
                child: const Text('Enregistrer'),
              ),
            ],
          );
        },
      ),
    );
    if (accepted == true) change(() => table['adaptedPlaces'] = places);
  }

  Future<void> csvExport() async {
    String section = 'Réservations';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Exporter en CSV'),
          content: SizedBox(
            width: 360,
            child: DropdownButtonFormField<String>(
              initialValue: section,
              decoration: const InputDecoration(labelText: 'Contenu'),
              items: [
                'Réservations',
                'Liste d’attente',
                'Attributions',
                if (mealsEnabled(p!)) 'Totaux des repas',
              ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => update(() => section = v!),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Exporter'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    final captured = clone(p!);
    final initial =
        '${widget.store.directory}${Platform.pathSeparator}sallunio-${section.toLowerCase().replaceAll(' ', '-')}.csv';
    final path = await ask(
      'Enregistrer le CSV',
      initial,
      label: 'Chemin complet',
      browse: FileRequest(
        title: 'Exporter en CSV',
        initialPath: initial,
        extension: 'csv',
        description: 'Fichier CSV (*.csv)',
        save: true,
      ),
    );
    if (path == null) return;
    try {
      if (File(path).existsSync() &&
          !await confirm('Remplacer le fichier ?', path)) {
        return;
      }
      await writeTextSafely(path, eventCsv(captured, section));
      toast('CSV enregistré : $path');
    } catch (e) {
      toast('Export impossible : $e');
    }
  }

  Future<void> anonymousSeats(Json g) async {
    final draft = clone(g);
    draft['seats'] = List<Json>.generate(
      g['count'],
      (i) => individualSeat(g, i),
    );
    pruneIndividualPlaces(p!, draft);
    var revision = 0;
    String? placementError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text('Personnes et places • ${g['name']}'),
          content: SizedBox(
            width: 720,
            height: 460,
            child: Column(
              children: [
                const Text(
                  'Les noms sont facultatifs. Les personnes suivent les quantités attribuées aux tables ; un emplacement peut être précisé après attribution. Retirer une place réduit le nombre de personnes.',
                ),
                if (placementError != null)
                  Text(
                    placementError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    key: ValueKey(revision),
                    itemCount: (draft['seats'] as List).length,
                    itemBuilder: (c, i) {
                      final s = draft['seats'][i] as Json;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Place ${i + 1}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Retirer la place anonyme ${i + 1}',
                                  icon: const Icon(
                                    Icons.person_remove_outlined,
                                  ),
                                  onPressed: () async {
                                    if (draft['count'] == 1) {
                                      toast(
                                        'Supprimer le groupe dans Réservations pour retirer sa dernière place.',
                                      );
                                      return;
                                    }
                                    if (await confirm(
                                      'Retirer la place anonyme ${i + 1} ?',
                                      'Le nombre de personnes du groupe passera de ${draft['count']} à ${(draft['count'] as int) - 1}. Préférences de cette place retirées, liens d’accompagnant renumérotés. La modification reste annulable tant que vous ne cliquez pas Enregistrer.',
                                    )) {
                                      if (!c.mounted) return;
                                      update(() {
                                        removeAnonymousPlace(draft, i);
                                        revision++;
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: ValueKey('person-name-$i'),
                              initialValue: s['name'] ?? '',
                              maxLength: 200,
                              decoration: const InputDecoration(
                                labelText: 'Nom de la personne (facultatif)',
                              ),
                              onChanged: (v) => s['name'] = v,
                            ),
                            const SizedBox(height: 8),
                            Builder(
                              builder: (_) {
                                final choices = assignedTables(p!, g);
                                if (choices.isEmpty) {
                                  return const Text(
                                    'Aucune table attribuée pour cette personne.',
                                  );
                                }
                                final selectedTable = choices
                                    .where((t) => t['id'] == s['table'])
                                    .toList();
                                final automatic =
                                    assignedPeople(p!, g)[i]['table'] as Json?;
                                final table = selectedTable.isNotEmpty
                                    ? selectedTable.first
                                    : automatic;
                                final capacity = table == null
                                    ? 0
                                    : effectiveCapacity(p!, table);
                                final slot =
                                    table != null && s['table'] == table['id']
                                    ? int.tryParse('${s['slot']}')
                                    : null;
                                return Column(
                                  children: [
                                    DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      key: ValueKey(
                                        'person-table-$i-${s['table']}',
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'Table de cette personne',
                                      ),
                                      initialValue: selectedTable.isEmpty
                                          ? ''
                                          : s['table'],
                                      items: [
                                        const DropdownMenuItem(
                                          value: '',
                                          child: Text('Automatique'),
                                        ),
                                        ...choices.map(
                                          (t) => DropdownMenuItem(
                                            value: t['id'] as String,
                                            child: Text(t['label']),
                                          ),
                                        ),
                                      ],
                                      onChanged: (v) => update(() {
                                        s.remove('slot');
                                        if (v == '') {
                                          s.remove('table');
                                        } else {
                                          s['table'] = v;
                                        }
                                      }),
                                    ),
                                    if (table != null) ...[
                                      const SizedBox(height: 8),
                                      DropdownButtonFormField<int>(
                                        key: ValueKey(
                                          'person-slot-$i-${table['id']}',
                                        ),
                                        decoration: InputDecoration(
                                          labelText:
                                              '${table['label']} : emplacement',
                                        ),
                                        initialValue:
                                            slot != null &&
                                                slot >= 0 &&
                                                slot < capacity
                                            ? slot
                                            : -1,
                                        items: [
                                          const DropdownMenuItem(
                                            value: -1,
                                            child: Text('Automatique'),
                                          ),
                                          for (var n = 0; n < capacity; n++)
                                            DropdownMenuItem(
                                              value: n,
                                              child: Text(
                                                'Place ${n + 1}${adaptedPlaces(table).any((a) => a['slot'] == n) ? ' — adaptée' : ''}',
                                              ),
                                            ),
                                        ],
                                        onChanged: (v) {
                                          if (v == -1) {
                                            s.remove('slot');
                                          } else {
                                            s['table'] = table['id'];
                                            s['slot'] = v;
                                          }
                                        },
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (mealsEnabled(p!))
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      initialValue: s['meal'],
                                      decoration: const InputDecoration(
                                        labelText: 'Repas',
                                      ),
                                      items: List<String>.from(p!['meals'])
                                          .map(
                                            (m) => DropdownMenuItem(
                                              value: m,
                                              child: Text(m),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (v) => s['meal'] = v,
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: s['need'],
                                    decoration: const InputDecoration(
                                      labelText: 'Mobilité',
                                    ),
                                    items: ['', 'Fauteuil', 'Autre mobilité']
                                        .map(
                                          (m) => DropdownMenuItem(
                                            value: m,
                                            child: Text(
                                              m.isEmpty ? 'Aucun besoin' : m,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) => s['need'] = v,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (mealsEnabled(p!))
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: s['allergy'],
                                      onChanged: (v) => s['allergy'] = v,
                                      decoration: const InputDecoration(
                                        labelText: 'Allergies',
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: s['companion'],
                                    onChanged: (v) => s['companion'] = v,
                                    decoration: const InputDecoration(
                                      labelText: 'Accompagnant : n° place liée',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final pinned = <String, int>{}, slots = <String>{};
                for (final seat in (draft['seats'] as List).cast<Json>()) {
                  final table = seat['table'];
                  if (table == null) continue;
                  pinned[table] = (pinned[table] ?? 0) + 1;
                  final count = (draft['alloc'] as List)
                      .where((a) => a['table'] == table)
                      .fold<int>(0, (sum, a) => sum + (a['count'] as int));
                  if (pinned[table]! > count ||
                      seat['slot'] != null &&
                          !slots.add('$table-${seat['slot']}')) {
                    update(
                      () => placementError = 'Choisir des places distinctes et respecter le nombre de personnes attribué à chaque table.',
                    );
                    return;
                  }
                }
                Navigator.pop(c, true);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      change(() {
        resizeReservation(draft, draft['count']);
        draft['needs'] = '';
        draft['companion'] = 'Non';
        g.clear();
        g.addAll(draft);
      });
    }
  }

  Future<void> resetReservations() async {
    final stats = workspaceStats(p!);
    if (await confirm(
      'Supprimer toutes les réservations ?',
      '${stats['reservations']} groupe(s), ${stats['reserved']} personne(s) seront supprimés, avec leurs besoins, repas et attributions. Salle, mobilier, capacités, positions des tables et objectif de l’événement conservés.',
    )) {
      change(() {
        clearReservations(p!);
        search = '';
      });
    }
  }

  Future<List<Json>?> chooseImportSources(List<Json> events) async {
    if (events.length < 2) return events;
    int? source;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: const Text('Origine du contenu à importer'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Utiliser le contenu d’un seul événement ou fusionner les événements sélectionnés ?',
                  ),
                  for (var i = 0; i < events.length; i++)
                    ListTile(
                      title: Text('Événement ${i + 1} : ${events[i]['name']}'),
                      leading: Icon(
                        source == i
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                      ),
                      onTap: () => update(() => source = i),
                    ),
                  ListTile(
                    title: const Text('Fusionner les événements sélectionnés'),
                    subtitle: const Text(
                      'Choix explicite pour les salles, modèles ou réservations en commun.',
                    ),
                    leading: Icon(
                      source == -1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: () => update(() => source = -1),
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
              onPressed: source == null ? null : () => Navigator.pop(c, true),
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true) return null;
    return source == -1 ? events : [events[source!]];
  }

  Future<Map<String, String>?> resolveBackupConflicts(
    BackupMergePlan plan,
  ) async {
    if (plan.conflicts.isEmpty) return {};
    final decisions = <String, String>{};
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text('Éléments en commun (${plan.conflicts.length})'),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choisissez la version à conserver pour chaque élément, y compris ceux de l’événement ouvert. Aucun choix n’est fait automatiquement.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pour le mobilier, garder une version garde son modèle et ses tables. Les versions écartées et leurs tables sont retirées du résultat, y compris celles de l’événement ouvert ; leurs attributions deviennent à réattribuer. Les réservations écartées ne sont pas conservées. La salle active reste inchangée.',
                  ),
                  TextButton(
                    onPressed: () => update(() {
                      for (final conflict in plan.conflicts) {
                        decisions[conflict.key] = keepAllVersions;
                      }
                    }),
                    child: const Text('Tout conserver séparément'),
                  ),
                  for (final conflict in plan.conflicts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            conflict.label,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          for (final version in conflict.versions)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text(
                                '${version.origin}\n${version.description}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          DropdownButtonFormField<String>(
                            key: ValueKey(
                              '${conflict.key}/${decisions[conflict.key]}',
                            ),
                            isExpanded: true,
                            initialValue: decisions[conflict.key],
                            decoration: const InputDecoration(
                              labelText: 'Version à garder',
                            ),
                            items: [
                              for (final version in conflict.versions)
                                DropdownMenuItem(
                                  value: version.token,
                                  child: Text(
                                    '${version.origin} — ${version.description}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              const DropdownMenuItem(
                                value: keepAllVersions,
                                child: Text(
                                  'Conserver les versions séparément',
                                ),
                              ),
                            ],
                            onChanged: (value) =>
                                update(() => decisions[conflict.key] = value!),
                          ),
                        ],
                      ),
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
              onPressed: decisions.length == plan.conflicts.length
                  ? () => Navigator.pop(c, true)
                  : null,
              child: const Text('Importer les choix'),
            ),
          ],
        ),
      ),
    );
    return accepted == true ? decisions : null;
  }

  Future<List<Json>?> selectBackupEvents(
    List<Json> events, {
    required bool importing,
    int roomCount = 0,
  }) {
    final chosen = <int>{
      for (var i = 0; i < events.length; i++)
        if (importing || events[i]['id'] == p?['id']) i,
    };
    return showDialog<List<Json>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => KeyboardDialog(
          title: Text(
            importing ? 'Événements à importer' : 'Événements à sauvegarder',
          ),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  title: Text(importing ? 'Tout importer' : 'Tout sauvegarder'),
                  subtitle: roomCount == 0
                      ? null
                      : Text(
                          'La sauvegarde complète inclut également $roomCount salle(s) de la bibliothèque.',
                        ),
                  value: chosen.length == events.length,
                  onChanged: (value) => update(() {
                    chosen.clear();
                    if (value == true) {
                      chosen.addAll(List.generate(events.length, (i) => i));
                    }
                  }),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (var i = 0; i < events.length; i++)
                          CheckboxListTile(
                            title: Text(events[i]['name']),
                            subtitle: Text(
                              '${events[i]['room']['name']} • ${rows(events[i], 'groups').length} réservations',
                            ),
                            value: chosen.contains(i),
                            onChanged: (value) => update(() {
                              value == true ? chosen.add(i) : chosen.remove(i);
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => Navigator.pop(c, [
                      for (var i = 0; i < events.length; i++)
                        if (chosen.contains(i)) events[i],
                    ]),
              child: Text(importing ? 'Importer la sélection' : 'Continuer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> saveImportedEvents(
    List<Json> events, {
    List<Json>? library,
  }) async {
    final navigator = Navigator.of(context);
    final progress = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: KeyboardDialog(
          title: Text('Import en cours'),
          content: SizedBox(
            height: 60,
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ),
    );
    navigator.push(progress);
    try {
      await pending;
      if (library == null) {
        await widget.store.saveEvents(events);
      } else {
        await widget.store.saveLibrary(library, events: events);
      }
    } finally {
      if (navigator.mounted && progress.isActive) {
        navigator.removeRoute(progress);
      }
    }
  }

  Future<void> fileAction(String action) async {
    if (action == 'Importer projet' && eventReadOnly) {
      toast('Déverrouiller l’événement avant un import.');
      return;
    }
    final isPdf = action == 'Export PDF';
    var exportPlaceLabels = showPlaceLabels;
    final snapshot = action == 'Importer projet' ? null : clone(p!);
    final atClick = DateTime.now();
    final reference = uid();
    Json? backup;
    if (action == 'Exporter projet') {
      final events = projects
          .map((event) => clone(event['id'] == p!['id'] ? p! : event))
          .toList();
      final chosen = await selectBackupEvents(
        events,
        importing: false,
        roomCount: widget.store.roomLibrary.length,
      );
      if (chosen == null) return;
      backup = eventBackup(
        chosen,
        library: chosen.length == events.length
            ? widget.store.roomLibrary
            : const [],
      );
    }
    if (!mounted) return;
    var includePlan = true, includeSummary = true, includeCards = true;
    var includeReception = false, includeService = false;
    var includeWaiting = false;
    var includeLegend = true;
    var planAudience = 'Organisation';
    var planColumns = 1, planRows = 1;
    if (isPdf) {
      final occupied = tables(snapshot!)
          .any((t) => occupancy(snapshot, t['id']) > 0);
      includeCards = occupied;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, update) => KeyboardDialog(
            title: const Text('Export PDF'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Choisissez les éléments à réunir dans un seul PDF.',
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: planAudience,
                      decoration: const InputDecoration(
                        labelText: 'Réglages pour le destinataire du plan',
                      ),
                      items: [
                        for (final v in [
                          'Organisation',
                          'Visiteurs',
                          if (showsStands) 'Exposants',
                        ])
                          DropdownMenuItem(value: v, child: Text(v)),
                      ],
                      onChanged: (value) => update(() {
                        planAudience = value!;
                        includePlan = true;
                        includeSummary = planAudience == 'Organisation';
                        includeCards =
                            planAudience == 'Organisation' && occupied;
                        includeWaiting = false;
                        includeReception = false;
                        includeService = false;
                        exportPlaceLabels =
                            planAudience == 'Organisation' && showPlaceLabels;
                      }),
                    ),
                    CheckboxListTile(
                      title: const Text('Plan de salle'),
                      value: includePlan,
                      onChanged: (value) => update(() => includePlan = value!),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: CheckboxListTile(
                        title: const Text('Afficher la légende sur le plan'),
                        value: includeLegend,
                        onChanged: includePlan
                            ? (value) => update(() => includeLegend = value!)
                            : null,
                      ),
                    ),
                    if (includePlan)
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: planColumns,
                              decoration: const InputDecoration(
                                labelText: 'Feuilles en largeur',
                              ),
                              items: [
                                for (var n = 1; n <= 6; n++)
                                  DropdownMenuItem(value: n, child: Text('$n')),
                              ],
                              onChanged: (v) => update(() => planColumns = v!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: planRows,
                              decoration: const InputDecoration(
                                labelText: 'Feuilles en hauteur',
                              ),
                              items: [
                                for (var n = 1; n <= 6; n++)
                                  DropdownMenuItem(value: n, child: Text('$n')),
                              ],
                              onChanged: (v) => update(() => planRows = v!),
                            ),
                          ),
                        ],
                      ),
                    if (includePlan && (planColumns > 1 || planRows > 1))
                      Text(
                        'Plan sur ${planColumns * planRows} pages A4, avec repères d’assemblage.',
                      ),
                    CheckboxListTile(
                      title: const Text('Récapitulatif de l’événement'),
                      subtitle: const Text(
                        'Réservations, attributions, repas et besoins',
                      ),
                      value: includeSummary,
                      onChanged: (value) =>
                          update(() => includeSummary = value!),
                    ),
                    CheckboxListTile(
                      title: const Text('Fiches de table'),
                      subtitle: Text(
                        occupied
                            ? 'Quatre fiches A6 par feuille A4, tables occupées uniquement'
                            : 'Aucune table occupée : attribuez les réservations pour créer des fiches',
                      ),
                      value: includeCards,
                      onChanged: occupied
                          ? (value) => update(() => includeCards = value!)
                          : null,
                    ),
                    CheckboxListTile(
                      title: const Text('Liste d’accueil'),
                      subtitle: const Text(
                        'Référents classés par nom, effectifs, tables et cases de pointage imprimées',
                      ),
                      value: includeReception,
                      onChanged: (value) =>
                          update(() => includeReception = value!),
                    ),
                    CheckboxListTile(
                      title: const Text('Liste d’attente'),
                      subtitle: const Text(
                        'Réservations en attente, demandes et coordonnées',
                      ),
                      value: includeWaiting,
                      onChanged: (value) =>
                          update(() => includeWaiting = value!),
                    ),
                    if (mealsEnabled(p!))
                      CheckboxListTile(
                        title: const Text('Fiche cuisine et service'),
                        subtitle: const Text(
                          'Quantités de repas, service par table, allergies et besoins particuliers',
                        ),
                        value: includeService,
                        onChanged: (value) =>
                            update(() => includeService = value!),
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
                onPressed:
                    includePlan ||
                        includeSummary ||
                        includeCards ||
                        includeReception ||
                        includeWaiting ||
                        includeService
                    ? () => Navigator.pop(c, true)
                    : null,
                child: const Text('Continuer'),
              ),
            ],
          ),
        ),
      );
      if (accepted != true) return;
    }
    final defaultPath = isPdf
        ? newPdfPath(widget.store.directory)
        : '${widget.store.directory}${Platform.pathSeparator}projet-sallunio.tableo.json';
    final path = await ask(
      '$action • chemin du fichier',
      defaultPath,
      label: 'Chemin complet (dossier existant)',
      browse: FileRequest(
        title: action,
        initialPath: defaultPath,
        extension: isPdf ? 'pdf' : 'tableo.json',
        description: isPdf ? 'PDF (*.pdf)' : 'Projet Sallunio (*.json)',
        save: action != 'Importer projet',
      ),
    );
    if (path == null) return;
    try {
      if (action == 'Importer projet') {
        final library = <Json>[];
        final importedContents = await readImportContents(
          path,
          library: library,
        );
        if (importedContents == null) return;
        final available = importedContents.cast<Json>();
        if (!mounted) return;
        final chosen = await selectBackupEvents(
          available,
          importing: true,
          roomCount: library.length,
        );
        if (chosen == null) return;
        if (!mounted) return;
        var complete = true,
            furniture = false,
            reservations = false,
            rooms = false;
        final mode = await showDialog<bool>(
          context: context,
          builder: (c) => StatefulBuilder(
            builder: (c, update) => KeyboardDialog(
              title: const Text('Contenu à importer'),
              content: SizedBox(
                width: 540,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CheckboxListTile(
                        title: const Text(
                          'Restauration complète des événements',
                        ),
                        subtitle: const Text(
                          'Restaure tout : événements, salles, plan et disposition, mobilier, réservations et attributions, zones, obstacles, entrées, sorties et autres réglages. Recrée les événements de la sauvegarde, séparément de l’événement ouvert.',
                        ),
                        value: complete,
                        onChanged: (value) => update(() {
                          complete = value!;
                          if (complete) {
                            furniture = false;
                            reservations = false;
                            rooms = false;
                          }
                        }),
                      ),
                      const Divider(),
                      Text(
                        p == null
                            ? 'Ouvrez un événement pour y ajouter du contenu.'
                            : 'Import partiel dans l’événement ouvert : ${p!['name']}',
                      ),
                      CheckboxListTile(
                        title: const Text(
                          'Tout sélectionner pour l’événement ouvert',
                        ),
                        value: rooms && furniture && reservations,
                        onChanged: p == null || planReadOnly
                            ? null
                            : (value) => update(() {
                                rooms = furniture = reservations = value!;
                                if (value == true) complete = false;
                              }),
                      ),
                      CheckboxListTile(
                        title: const Text('Salles'),
                        subtitle: const Text(
                          'Dimensions et contours, ajoutés aux salles mémorisées. La salle active reste inchangée.',
                        ),
                        value: rooms,
                        onChanged: p == null
                            ? null
                            : (value) => update(() {
                                rooms = value!;
                                if (rooms) complete = false;
                              }),
                      ),
                      CheckboxListTile(
                        title: const Text('Mobilier'),
                        subtitle: const Text(
                          'Modèles et mobilier placé. Conserve la salle actuelle ; vérifier les positions après import.',
                        ),
                        value: furniture,
                        onChanged: p == null || planReadOnly
                            ? null
                            : (value) => update(() {
                                furniture = value!;
                                if (furniture) complete = false;
                              }),
                      ),
                      CheckboxListTile(
                        title: const Text('Réservations'),
                        subtitle: const Text(
                          'Groupes, repas et besoins. Les attributions sont reprises seulement si le mobilier est importé aussi.',
                        ),
                        value: reservations,
                        onChanged: p == null
                            ? null
                            : (value) => update(() {
                                reservations = value!;
                                if (reservations) complete = false;
                              }),
                      ),
                      if (!complete)
                        const Text(
                          'Import partiel limité aux salles, au mobilier et aux réservations cochés. Pour reprendre aussi tout le plan, les zones, obstacles, entrées et sorties, choisissez « Restauration complète des événements ».',
                        ),
                      if (planReadOnly)
                        const Text(
                          'Plan verrouillé : déverrouiller le plan pour importer du mobilier. Les réservations restent importables.',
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
                  onPressed: complete || rooms || furniture || reservations
                      ? () => Navigator.pop(c, true)
                      : null,
                  child: const Text('Importer'),
                ),
              ],
            ),
          ),
        );
        if (mode != true) return;
        if (!mounted) return;
        if (complete) {
          final imported = chosen
              .map((event) => clone(event)..['id'] = uid())
              .toList();
          final withRooms =
              library.isNotEmpty && chosen.length == available.length;
          await saveImportedEvents(
            imported,
            library: withRooms
                ? mergeRooms(widget.store.roomLibrary, library)
                : null,
          );
          if (!mounted) return;
          setState(() {
            projects.addAll(imported);
            p = imported.first;
            selected = null;
            undo.clear();
            redo.clear();
            transform.value = Matrix4.identity();
          });
        } else {
          final sources = await chooseImportSources(chosen);
          if (sources == null || !mounted) return;
          final plan = BackupMergePlan(
            p!,
            sources,
            rooms: rooms,
            furniture: furniture,
            reservations: reservations,
          );
          final decisions = await resolveBackupConflicts(plan);
          if (decisions == null || !mounted) return;
          final merged = plan.apply(decisions);
          await saveImportedEvents([merged]);
          if (!mounted) return;
          checkpoint();
          setState(() {
            p!.clear();
            p!.addAll(merged);
            selected = null;
          });
        }
      } else {
        var overwrite = false;
        if (File(path).existsSync() &&
            !await confirm('Remplacer le fichier ?', path)) {
          return;
        }
        overwrite = File(path).existsSync();
        if (isPdf) {
          await exportPdf(
            snapshot!,
            path,
            exportedAt: atClick,
            exportReference: reference,
            overwriteConfirmed: overwrite,
            includePlan: includePlan,
            includeSummary: includeSummary,
            includeCards: includeCards,
            includeReception: includeReception,
            includeService: includeService,
            includeWaiting: includeWaiting,
            includePlaceLabels: exportPlaceLabels,
            includeLegend: includeLegend,
            planAudience: planAudience,
            planColumns: planColumns,
            planRows: planRows,
          );
          if (!mounted) return;
          setState(
            () => exportedPlans[snapshot['id']] = jsonEncode(snapshot).hashCode,
          );
          await showDialog<void>(
            context: context,
            builder: (c) => KeyboardDialog(
              title: const Text('PDF exporté'),
              content: SizedBox(
                width: 650,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Événement : ${snapshot['name']}\nSalle : ${snapshot['room']['name']}\nÉtat pris au clic : ${atClick.toIso8601String()}\nRéférence : $reference',
                    ),
                    const SizedBox(height: 12),
                    const Text('Nouveau fichier écrit complètement :'),
                    SelectableText(File(path).absolute.path),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Fermer'),
                ),
              ],
            ),
          );
          return;
        } else {
          await writeTextSafely(
            path,
            const JsonEncoder.withIndent('  ').convert(backup),
          );
        }
      }
      toast('$action terminé : $path');
    } catch (e) {
      toast('$action impossible : ${operationError(e)}');
    }
  }

  String? savedCsvExample;
  String get bundledCsvExample {
    final bundled =
        '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}examples${Platform.pathSeparator}modele-reservations.csv';
    return File(bundled).existsSync()
        ? bundled
        : File('examples/modele-reservations.csv').absolute.path;
  }

  Future<void> csvExample() async {
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => KeyboardDialog(
        title: const Text('CSV d’exemple • réservations par groupe'),
        content: SizedBox(
          width: 650,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Une ligne par groupe, uniquement des exemples fictifs. Fichier UTF-8 avec accents et séparateur point-virgule, compatible avec un tableur français.',
                ),
                const SizedBox(height: 14),
                const Text(
                  'Obligatoires',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Text(
                  'référent : nom du groupe ou référent, prénom possible, non vide.\neffectif : entier de 1 à 10 000, nombre réel de personnes du groupe.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Facultatifs',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Text(
                  'repas : Normal, Végétarien, Sans gluten, Ne mange pas ; vide = Normal. Un repas personnalisé doit déjà exister dans l’événement.\nmobilité : vide, Fauteuil ou Autre mobilité ; besoin à vérifier, sans garantie PMR.\nallergies : indication complémentaire libre, cumulable avec repas et mobilité.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ne mange pas conserve une place, sans compter comme repas. Les valeurs CSV décrivent le groupe ; les exceptions par place anonyme et l’accompagnant se règlent après import dans Préférences. Garder la première ligne d’en-tête ; aucune ligne de commentaire.',
                ),
                const SizedBox(height: 12),
                const Text('Modèle inclus dans l’application :'),
                SelectableText(bundledCsvExample),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Fermer'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(c, true),
            icon: const Icon(Icons.save_alt),
            label: const Text('Enregistrer une copie'),
          ),
        ],
      ),
    );
    if (save != true) return;
    final path = await ask(
      'Enregistrer le CSV d’exemple',
      '${widget.store.directory}${Platform.pathSeparator}modele-reservations.csv',
      label: 'Chemin complet dans un dossier existant',
      browse: FileRequest(
        title: 'Enregistrer le CSV d’exemple',
        initialPath:
            '${widget.store.directory}${Platform.pathSeparator}modele-reservations.csv',
        extension: 'csv',
        description: 'Réservations CSV (*.csv)',
        save: true,
      ),
    );
    if (path == null) return;
    try {
      if (File(path).existsSync() &&
          !await confirm('Remplacer le fichier ?', path)) {
        return;
      }
      await saveExampleCsv(path);
      savedCsvExample = path;
      toast(
        'CSV d’exemple enregistré : $path. Le bouton d’import proposera ce chemin ; aucune réservation modifiée.',
      );
    } catch (e) {
      toast('Enregistrement impossible : $e');
    }
  }

  Future<void> csvImport() async {
    if (eventReadOnly) return;
    final path = await ask(
      'Importer réservations CSV',
      savedCsvExample ?? bundledCsvExample,
      label: 'Chemin du fichier UTF-8',
      browse: FileRequest(
        title: 'Ouvrir les réservations CSV',
        initialPath: savedCsvExample ?? bundledCsvExample,
        extension: 'csv',
        description: 'Réservations CSV (*.csv)',
        save: false,
      ),
    );
    if (path == null) return;
    try {
      final importedContents = await readImportContents(path, csv: true);
      if (importedContents == null) return;
      final csv = importedContents
          .map((row) => (row as List).cast<String>())
          .toList();
      if (csv.length < 2) {
        throw const FormatException(
          'En-tête et au moins une ligne nécessaires',
        );
      }
      final headers = csv.first;
      int find(String key, int fallback) {
        final i = headers.indexWhere((h) => h.toLowerCase().contains(key));
        return i >= 0 ? i : fallback;
      }

      var nameCol = find('référ', 0),
          countCol = find('effect', min(1, headers.length - 1)),
          mealCol = find('repas', -1),
          needCol = find('mobil', -1),
          allergyCol = find('allerg', -1);
      var mode = 'Delta';
      if (!mounted) return;
      final mapping = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, update) {
            Widget column(String label, int value, void Function(int) set) =>
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: value,
                    decoration: InputDecoration(labelText: label),
                    items: [
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('Non fourni'),
                      ),
                      ...List.generate(
                        headers.length,
                        (i) => DropdownMenuItem(
                          value: i,
                          child: Text('${i + 1}. ${headers[i]}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => set(v!),
                  ),
                );
            return KeyboardDialog(
              title: const Text('Prévisualisation et mapping'),
              content: SizedBox(
                width: 700,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${csv.length - 1} lignes. Extrait :'),
                      SelectableText(
                        csv.take(5).map((r) => r.join(' | ')).join('\n'),
                      ),
                      const SizedBox(height: 15),
                      column('Référent', nameCol, (v) => nameCol = v),
                      column('Effectif', countCol, (v) => countCol = v),
                      column('Repas', mealCol, (v) => mealCol = v),
                      column('Mobilité', needCol, (v) => needCol = v),
                      column('Allergies', allergyCol, (v) => allergyCol = v),
                      if (rows(p!, 'groups').isEmpty)
                        const Text(
                          'Liste vide : import en ajout, sans remplacement.',
                        )
                      else
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: mode,
                          items: ['Delta', 'Remplacer réservations']
                              .map(
                                (v) =>
                                    DropdownMenuItem(value: v, child: Text(v)),
                              )
                              .toList(),
                          onChanged: (v) => mode = v!,
                          decoration: const InputDecoration(labelText: 'Mode'),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () {
                    if (nameCol < 0 || countCol < 0 || nameCol == countCol) {
                      toast(
                        'Choisir deux colonnes distinctes pour référent et effectif.',
                      );
                      return;
                    }
                    Navigator.pop(c, true);
                  },
                  child: const Text('Valider les lignes'),
                ),
              ],
            );
          },
        ),
      );
      if (mapping != true) return;
      final incoming = <Json>[];
      for (var i = 1; i < csv.length; i++) {
        final r = csv[i];
        String cell(int col) => col >= 0 && col < r.length ? r[col] : '';
        final n = int.tryParse(cell(countCol));
        if (cell(nameCol).isEmpty || n == null || n < 1 || n > 10000) {
          throw FormatException(
            'Ligne ${i + 1} : référent/effectif invalide. Import annulé.',
          );
        }
        final meal = cell(mealCol).isEmpty ? 'Normal' : cell(mealCol);
        if (!(p!['meals'] as List).contains(meal)) {
          throw FormatException(
            'Ligne ${i + 1} : repas inconnu "$meal". Ajouter ce repas avant import.',
          );
        }
        incoming.add({
          'id': uid(),
          'name': cell(nameCol),
          'count': n,
          'meal': meal,
          'needs': cell(needCol),
          'allergy': cell(allergyCol),
          'companion': 'Non',
          'alloc': <Json>[],
        });
      }
      final nearMatches = <String>{};
      for (final incomingGroup in incoming) {
        for (final existing
            in (mode == 'Remplacer réservations'
                ? <Json>[]
                : similarReservations(p!, incomingGroup))) {
          if ('${existing['name']}'.trim().toLowerCase() !=
              '${incomingGroup['name']}'.trim().toLowerCase()) {
            nearMatches.add('${incomingGroup['name']} / ${existing['name']}');
          }
        }
      }
      if (nearMatches.isNotEmpty &&
          !await confirm(
            'Noms similaires à l’import',
            'Vérifier ces correspondances avant de continuer : ${nearMatches.join(', ')}. Aucun rapprochement automatique supplémentaire ne sera fait.',
          )) {
        return;
      }
      final empty = rows(p!, 'groups').isEmpty;
      final plan = CsvImportPlan(
        mode == 'Remplacer réservations' ? [] : rows(p!, 'groups'),
        incoming,
      );
      if (empty && !plan.hasDuplicates) {
        if (!await confirm(
          'Ajouter ${incoming.length} réservations ?',
          '${incoming.fold<int>(0, (s, g) => s + (g['count'] as int))} personnes. La liste est vide : toutes les lignes validées seront ajoutées.',
        )) {
          return;
        }
        change(() => applyCsvImport(p!, plan), reason: 'Avant import CSV');
        toast('Réservations ajoutées.');
        return;
      }
      if (mode == 'Remplacer réservations' && !plan.hasDuplicates) {
        if (!await confirm(
          'Remplacer ${rows(p!, 'groups').length} réservations ?',
          '${incoming.length} nouveaux groupes. Seules les réservations et leurs attributions sont remplacées ; le plan est conservé.',
        )) {
          return;
        }
        change(() => p!['groups'] = incoming, reason: 'Avant import CSV');
        toast('Réservations remplacées.');
        return;
      }
      final decisions = plan.decisions,
          matches = plan.matches,
          targets = plan.targets;
      String? importError;
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, update) => KeyboardDialog(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  plan.hasDuplicates
                      ? 'Import • doublons à vérifier'
                      : 'Import • nouvelles réservations et correspondances',
                ),
                if (importError != null)
                  Text(
                    importError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
              ],
            ),
            content: SizedBox(
              width: 760,
              height: 460,
              child: ListView.builder(
                itemCount: incoming.length,
                itemBuilder: (_, i) {
                  final g = incoming[i], m = matches[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ligne ${i + 2} : ${g['name']} • ${g['count']} • ${g['meal']} • ${g['needs']} • allergies : ${g['allergy']}',
                          ),
                          Text(plan.label(i)),
                          if (m.isNotEmpty)
                            Text(
                              'Existants : ${m.map((v) => '${v['count']} personnes / ${v['meal']} / ${v['needs']} / allergies : ${v['allergy']}').join(' ; ')}',
                            ),
                          DropdownButton<String>(
                            value: decisions[i],
                            hint: const Text('Choisir une action'),
                            items:
                                [
                                      'Ignorer',
                                      'Ajouter distinct',
                                      if (m.isNotEmpty) 'Mettre à jour',
                                    ]
                                    .map(
                                      (v) => DropdownMenuItem(
                                        value: v,
                                        child: Text(
                                          v == 'Ajouter distinct' &&
                                                  m.isEmpty &&
                                                  !plan.duplicates[i]
                                              ? 'Ajouter'
                                              : v,
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (v) => update(() => decisions[i] = v!),
                          ),
                          if (decisions[i] == 'Mettre à jour')
                            DropdownButton<String>(
                              hint: const Text('Choisir le groupe existant'),
                              value: targets[i],
                              items: m
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v['id'] as String,
                                      child: Text(
                                        '${v['name']} • ${v['count']} • ${v['id'].toString().substring(v['id'].toString().length - 6)}',
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) => update(() => targets[i] = v),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  try {
                    plan.validate();
                  } catch (e) {
                    update(() => importError = '$e');
                    return;
                  }
                  Navigator.pop(c, true);
                },
                child: const Text('Confirmer l’import'),
              ),
            ],
          ),
        ),
      );
      if (ok == true) {
        if (mode == 'Remplacer réservations' &&
            !await confirm(
              'Remplacer les réservations ?',
              'Seules les lignes retenues remplaceront les groupes et leurs attributions ; salle, mobilier et objectif conservés.',
            )) {
          return;
        }
        change(
          () => applyCsvImport(
            p!,
            plan,
            replace: mode == 'Remplacer réservations',
          ),
          reason: 'Avant import CSV',
        );
      }
    } catch (e) {
      toast('Import annulé : $e');
    }
  }

  Future<void> reorderEvents(int oldIndex, int newIndex) async {
    if (reorderingEvents) return;
    final before = [...projects];
    if (newIndex == oldIndex) return;
    setState(() {
      reorderingEvents = true;
      projects.insert(newIndex, projects.removeAt(oldIndex));
    });
    try {
      await widget.store.saveEventOrder(
        projects.map((e) => e['id'] as String).toList(),
      );
    } catch (_) {
      if (mounted) {
        setState(() => projects = before);
        toast('Impossible d’enregistrer l’ordre des événements.');
      }
    } finally {
      if (mounted) setState(() => reorderingEvents = false);
    }
  }

  Future<void> removePlanSelection({Set<String>? itemIds}) async {
    if (p == null || page != 0 || removingSelection || arranging) return;
    final ids = itemIds ?? {...selectedObjects, ...selectedTables, ?selected};
    final removable = rows(p!, 'items')
        .where((i) => ids.contains(i['id']) && i['fixed'] != true)
        .map((i) => i['id'])
        .toSet();
    if (removable.isEmpty) return;
    removingSelection = true;
    try {
      change(() {
        rows(p!, 'items').removeWhere((i) => removable.contains(i['id']));
        prunePlacePreferences(p!);
        for (final g in rows(p!, 'groups')) {
          (g['standAlloc'] as List?)?.removeWhere(
            (a) => removable.contains(a['table']),
          );
          (g['alloc'] as List).removeWhere(
            (a) => removable.contains(a['table']),
          );
          if (removable.contains(g['reserved'])) g['reserved'] = '';
          for (final seat in (g['seats'] as List? ?? [])) {
            if (removable.contains(seat['table'])) {
              seat.remove('table');
              seat.remove('slot');
            }
          }
        }
        selectedTables.removeAll(removable);
        selectedObjects.removeAll(removable);
        if (removable.contains(selected)) selected = null;
      });
    } finally {
      removingSelection = false;
    }
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, event) {
      if (event is KeyDownEvent &&
          page == 0 &&
          p != null &&
          ModalRoute.of(context)?.isCurrent == true &&
          (event.logicalKey == LogicalKeyboardKey.f11 ||
              (focusPlan && event.logicalKey == LogicalKeyboardKey.escape))) {
        togglePlanFocus();
        return KeyEventResult.handled;
      }
      if (isNavigationKey(event.logicalKey) &&
          page == 0 &&
          ModalRoute.of(context)?.isCurrent == true &&
          FocusManager.instance.primaryFocus?.context
                  ?.findAncestorStateOfType<EditableTextState>() ==
              null) {
        spacePan.value = panMode || event is! KeyUpEvent;
        return KeyEventResult.handled;
      }
      if (eventReadOnly && event.logicalKey != LogicalKeyboardKey.escape) {
        return KeyEventResult.ignored;
      }
      if (planReadOnly &&
          event.logicalKey == LogicalKeyboardKey.delete &&
          page == 0) {
        return KeyEventResult.handled;
      }
      final focusContext = FocusManager.instance.primaryFocus?.context;
      if (event is KeyDownEvent &&
          page == 0 &&
          !planReadOnly &&
          ModalRoute.of(context)?.isCurrent == true &&
          focusContext?.findAncestorStateOfType<EditableTextState>() == null &&
          [
            LogicalKeyboardKey.arrowLeft,
            LogicalKeyboardKey.arrowRight,
            LogicalKeyboardKey.arrowUp,
            LogicalKeyboardKey.arrowDown,
          ].contains(event.logicalKey)) {
        final ids = selectedPlanIds();
        if (ids.isNotEmpty) {
          final step = HardwareKeyboard.instance.isShiftPressed ? .1 : .01;
          final dx = event.logicalKey == LogicalKeyboardKey.arrowLeft
              ? -step
              : event.logicalKey == LogicalKeyboardKey.arrowRight
              ? step
              : 0.0;
          final dy = event.logicalKey == LogicalKeyboardKey.arrowUp
              ? -step
              : event.logicalKey == LogicalKeyboardKey.arrowDown
              ? step
              : 0.0;
          runOrganizerChange(() => nudgeSelection(p!, ids, dx, dy));
          return KeyEventResult.handled;
        }
      }

      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape &&
          page == 0 &&
          ModalRoute.of(context)?.isCurrent == true) {
        clearPlanSelection();
        return KeyEventResult.handled;
      }
      if (event is! KeyDownEvent ||
          event.logicalKey != LogicalKeyboardKey.delete ||
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isAltPressed ||
          HardwareKeyboard.instance.isMetaPressed ||
          page != 0 ||
          ModalRoute.of(context)?.isCurrent != true ||
          focusContext?.findAncestorStateOfType<EditableTextState>() != null) {
        return KeyEventResult.ignored;
      }
      removePlanSelection();
      return KeyEventResult.handled;
    },
    child: buildContent(context),
  );

  Widget buildContent(BuildContext context) {
    if (p == null) {
      if (loaded) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Sallunio'),
            actions: [guideButton(), helpButton(), themeButton()],
          ),
          bottomNavigationBar: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [versionMenu()],
            ),
          ),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(loadError ?? 'Aucun événement'),
                if (loadError == null)
                  TextButton.icon(
                    icon: const Icon(Icons.meeting_room_outlined),
                    label: const Text('Mes salles'),
                    onPressed: openEmptyLibrary,
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: createEvent,
                  icon: const Icon(Icons.add),
                  label: const Text('Créer un événement'),
                ),
                TextButton.icon(
                  onPressed: () => fileAction('Importer projet'),
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('Importer une sauvegarde'),
                ),
                TextButton.icon(
                  onPressed: showRecoveryCopies,
                  icon: const Icon(Icons.restore),
                  label: const Text('Récupérer une version précédente'),
                ),
                if (loadError != null)
                  TextButton(onPressed: load, child: const Text('Réessayer')),
              ],
            ),
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: const Text('Sallunio'),
          actions: [guideButton(), helpButton(), themeButton()],
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (focusPlan && page == 0) return immersivePlan();
    final review = planReview();
    final alerts = review.alerts;
    final geometry = review.geometry;
    final stats = review.stats;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/branding/sallunio.png', width: 32, height: 32),
            const SizedBox(width: 10),
            if (MediaQuery.sizeOf(context).width >= 1150)
              const Text('Sallunio'),
            SizedBox(width: MediaQuery.sizeOf(context).width >= 1150 ? 24 : 8),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ReorderableListView.builder(
                        key: const ValueKey('event-tabs'),
                        scrollDirection: Axis.horizontal,
                        buildDefaultDragHandles: false,
                        itemCount: projects.length,
                        onReorderItem: reorderEvents,
                        proxyDecorator: (child, index, animation) => Material(
                          color: Colors.transparent,
                          elevation: 4,
                          child: child,
                        ),
                        itemBuilder: (context, index) {
                          final event = projects[index];
                          return ReorderableDragStartListener(
                            key: ValueKey('event-tab-${event['id']}'),
                            index: index,
                            enabled: !reorderingEvents,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Center(
                                child: Tooltip(
                                  message:
                                      'Glisser pour réorganiser les événements',
                                  child: ChoiceChip(
                                    avatar: Icon(
                                      eventIcon(event),
                                      size: 18,
                                      semanticLabel: eventIconName(event),
                                    ),
                                    showCheckmark: false,
                                    label: Text(event['name']),
                                    selected: event['id'] == p!['id'],
                                    onSelected: (_) => selectEvent(event),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width < 900)
                    IconButton(
                      onPressed: createEvent,
                      tooltip: 'Créer un événement',
                      icon: const Icon(Icons.add),
                    )
                  else
                    TextButton.icon(
                      onPressed: createEvent,
                      icon: const Icon(Icons.add),
                      label: const Text('Événement'),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Annuler',
            onPressed:
                undo.isEmpty ||
                    eventReadOnly ||
                    (planReadOnly &&
                        protectedPlan(undo.last) != protectedPlan(p!))
                ? null
                : () {
                    redo.add(clone(p!));
                    final prev = undo.removeLast();
                    setState(() {
                      p!.clear();
                      p!.addAll(prev);
                    });
                    persist();
                  },
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Rétablir',
            onPressed:
                redo.isEmpty ||
                    eventReadOnly ||
                    (planReadOnly &&
                        protectedPlan(redo.last) != protectedPlan(p!))
                ? null
                : () {
                    undo.add(clone(p!));
                    final next = redo.removeLast();
                    setState(() {
                      p!.clear();
                      p!.addAll(next);
                    });
                    persist();
                  },
            icon: const Icon(Icons.redo),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'Variantes du plan') {
                manageVariants();
              } else if (v == 'Récupérer une version précédente') {
                showRecoveryCopies();
              } else if (v == 'Exporter CSV') {
                csvExport();
              } else {
                fileAction(v);
              }
            },
            itemBuilder: (_) =>
                [
                      'Exporter projet',
                      'Importer projet',
                      'Export PDF',
                      'Exporter CSV',
                      'Variantes du plan',
                      'Récupérer une version précédente',
                    ]
                    .map(
                      (v) => PopupMenuItem(
                        value: v,
                        child: Text(switch (v) {
                          'Exporter projet' => 'Sauvegarder une copie',
                          'Importer projet' => 'Importer une sauvegarde',
                          _ => v,
                        }),
                      ),
                    )
                    .toList(),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Fichiers ▾'),
            ),
          ),
          IconButton(
            key: const ValueKey('event-lock'),
            tooltip: eventReadOnly
                ? 'Déverrouiller l’événement'
                : 'Verrouiller l’événement — lecture seule',
            onPressed: () => toggleEventLock(p!),
            icon: Icon(eventReadOnly ? Icons.lock : Icons.lock_open),
          ),
          themeButton(),
          guideButton(),
          helpButton(),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            scrollable: true,
            trailingAtBottom: true,
            extended: MediaQuery.sizeOf(context).width >= 1150,
            minWidth: 112,
            labelType: MediaQuery.sizeOf(context).width >= 1150
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            selectedIndex: page,
            onDestinationSelected: (v) => setState(() => page = v),
            destinations: [
              NavigationRailDestination(
                icon: Icon(Icons.map_outlined),
                label: Text('Plan de salle'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.inventory_2_outlined),
                label: Text('Mobilier'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.groups_outlined),
                label: Text('Réservations'),
              ),
              NavigationRailDestination(
                icon: Tooltip(
                  message: alerts.isEmpty
                      ? 'Aucune alerte'
                      : '${alerts.length} alertes à examiner',
                  child: Badge(
                    isLabelVisible: alerts.isNotEmpty,
                    label: Text('${alerts.length}'),
                    child: const Icon(Icons.fact_check_outlined),
                  ),
                ),
                label: Text('Contrôles'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.folder_outlined),
                label: Text('Événements'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.assignment_outlined),
                label: Text('Attributions'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.meeting_room_outlined),
                label: Text('Mes salles'),
              ),
            ],
            trailing: MediaQuery.sizeOf(context).width < 1150
                ? null
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: 145,
                      child: Text(
                        'Hors ligne\n${saving ? 'En cours…' : status}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                if (unsavedEvents.isNotEmpty) saveWarning(),
                if (loadError != null)
                  MaterialBanner(
                    content: Text(loadError!),
                    actions: [
                      TextButton(
                        onPressed: showRecoveryCopies,
                        child: const Text('Récupérer une copie'),
                      ),
                      TextButton(
                        onPressed: load,
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                if (eventReadOnly || planReadOnly)
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      eventReadOnly ? 'Événement verrouillé — lecture seule' : 'Plan verrouillé — réservations et attributions modifiables',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (widget.store.guidanceEnabled && page == 0)
                  preparationSuggestion(),
                if (page != 6) workspaceCounters(stats),
                Expanded(
                  child: ExcludeFocus(
                    excluding: eventReadOnly && [1, 2, 5].contains(page),
                    child: AbsorbPointer(
                      absorbing: eventReadOnly && [1, 2, 5].contains(page),
                      child: switch (page) {
                        0 => plan(),
                        1 => inventory(),
                        2 => reservations(reservationPreferenceChecks(p!)),
                        3 => controls(),
                        5 => attributions(),
                        6 => libraryPage(),
                        _ => events(),
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        color: surfaceFor(const Color(0xffe7eeeb)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${tables(p!).length} tables • ${tables(p!).fold<int>(0, (s, t) => s + geometry.capacity(t))} places utilisables • ${rows(p!, 'groups').fold<int>(0, (s, g) => s + (g['count'] as int))} participants • ${alerts.length} points à examiner. Repères indicatifs, sans garantie de conformité.',
              ),
            ),
            const SizedBox(width: 16),
            if (page == 0 && MediaQuery.sizeOf(context).width >= 1400)
              ValueListenableBuilder<Offset?>(
                valueListenable: cursorPosition,
                builder: (_, point, _) {
                  final chosen = rows(
                    p!,
                    'items',
                  ).where((item) => item['id'] == selected);
                  final item = chosen.isEmpty ? null : chosen.first;
                  return SizedBox(
                    width: 330,
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Text(
                        [
                          if (point != null)
                            'Curseur : X ${point.dx.toStringAsFixed(2)} m • Y ${point.dy.toStringAsFixed(2)} m',
                          if (item != null)
                            '${item['label']} : X ${number(item['x']).toStringAsFixed(2)} m • Y ${number(item['y']).toStringAsFixed(2)} m',
                        ].join('\n'),
                        style: const TextStyle(fontSize: 11),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                },
              ),
            versionMenu(),
          ],
        ),
      ),
    );
  }

  Widget heading(String title, String subtitle, List<Widget> actions) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final titleBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(subtitle),
              ],
            );
            final buttons = Wrap(spacing: 8, runSpacing: 8, children: actions);
            if (constraints.maxWidth < 1100) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleBlock,
                  if (actions.isNotEmpty) const SizedBox(height: 10),
                  buttons,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: titleBlock),
                SizedBox(width: constraints.maxWidth * .65, child: buttons),
              ],
            );
          },
        ),
      );
  Future<void> roomClear() async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    final choices = <String>{};
    final furnitureGroups = <String, List<Json>>{};
    for (final item in tables(p!)) {
      final model = rows(
        p!,
        'types',
      ).where((t) => t['id'] == item['type']).firstOrNull;
      final label = model != null
          ? '${model['name']}'
          : switch (item['kind']) {
              'chair' => 'Chaises sans modèle',
              'bench' => 'Bancs sans modèle',
              'pmr' => 'Emplacements PMR sans modèle',
              'other' => 'Autres mobiliers sans modèle',
              _ => 'Tables sans modèle',
            };
      final key = model != null
          ? 'model:${model['id']}'
          : 'kind:${item['kind']}';
      furnitureGroups.putIfAbsent(key, () => []).add({
        ...item,
        '_clearLabel': label,
      });
    }
    final selectedFurniture = <String>{};
    Set<String> furnitureIds() => {
      for (final key in selectedFurniture)
        for (final item in furnitureGroups[key]!) item['id'] as String,
    };
    var includeLocked = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final preview = clone(p!);
          clearRoom(
            preview,
            choices,
            includeLocked: includeLocked,
            furnitureIds: furnitureIds(),
          );
          final objects =
              rows(p!, 'items').length - rows(preview, 'items').length;
          final before = workspaceStats(p!), after = workspaceStats(preview);
          final assigned =
              (before['assigned'] as int) - (after['assigned'] as int);
          return KeyboardDialog(
            title: const Text('Vider la salle'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Choisir les éléments à retirer. Les réservations, effectifs et préférences entre groupes restent conservés.',
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mobilier placé'),
                      tristate: true,
                      value: selectedFurniture.isEmpty
                          ? false
                          : selectedFurniture.length == furnitureGroups.length
                          ? true
                          : null,
                      onChanged: furnitureGroups.isEmpty
                          ? null
                          : (v) => update(() {
                              if (selectedFurniture.length ==
                                  furnitureGroups.length) {
                                selectedFurniture.clear();
                                choices.remove('tables');
                              } else {
                                selectedFurniture.addAll(furnitureGroups.keys);
                                choices.add('tables');
                              }
                            }),
                    ),
                    for (final entry in furnitureGroups.entries)
                      Padding(
                        padding: const EdgeInsets.only(left: 24),
                        child: CheckboxListTile(
                          title: Text(
                            '${entry.value.first['_clearLabel']} (${entry.value.length})',
                          ),
                          value: selectedFurniture.contains(entry.key),
                          onChanged: (v) => update(() {
                            if (v == true) {
                              selectedFurniture.add(entry.key);
                            } else {
                              selectedFurniture.remove(entry.key);
                            }
                            if (selectedFurniture.isEmpty) {
                              choices.remove('tables');
                            } else {
                              choices.add('tables');
                            }
                          }),
                        ),
                      ),
                    ...roomClearChoices.entries
                        .where((e) => e.key != 'tables')
                        .map(
                          (e) => CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(e.value),
                            value: choices.contains(e.key),
                            onChanged: (v) => update(() {
                              if (v == true) {
                                choices.add(e.key);
                              } else {
                                choices.remove(e.key);
                              }
                            }),
                          ),
                        ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Inclure les éléments verrouillés'),
                      value: includeLocked,
                      onChanged: (v) => update(() => includeLocked = v!),
                    ),
                    Text(
                      '$objects objets retirés • $assigned personnes désattribuées.',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Les éléments verrouillés sont conservés sauf si la case est cochée. Retirer une pièce de mobilier retire aussi ses attributions, même verrouillées. L’inventaire de mobilier est toujours conservé. Annuler permet de revenir en arrière après l’opération.',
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
                onPressed: choices.isEmpty
                    ? null
                    : () => Navigator.pop(c, true),
                child: const Text('Vider les éléments cochés'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      change(() {
        clearRoom(
          p!,
          choices,
          includeLocked: includeLocked,
          furnitureIds: furnitureIds(),
        );
        if (!rows(p!, 'items').any((i) => i['id'] == selected)) selected = null;
      });
      toast('Éléments cochés retirés. Réservations conservées.');
    }
  }

  Future<void> arrangeWithOptions({String? zoneId}) async {
    if (planReadOnly) {
      toast('Plan verrouillé.');
      return;
    }
    if (arranging || arrangementDialogOpen || p == null) return;
    arrangementDialogOpen = true;
    try {
      var corner = p!['arrangementCorner'] ?? arrangementCorners.first;
      var lotoDirection = lotoChoice(p!);
      final available = parcoursAvailable(p!);
      var chosenArea = zoneId ?? '';
      if ((chosenArea == layoutOutside &&
              !rows(p!, 'items').any(isLayoutArea)) ||
          (chosenArea != layoutOutside &&
              !rows(
                p!,
                'items',
              ).any((i) => isLayoutArea(i) && i['id'] == chosenArea))) {
        chosenArea = '';
      }
      var chosenModels =
          ((zoneId == null
                      ? layoutSavedSettings(p!, {'area': ''})
                      : layoutSavedSettings(p!, {'area': zoneId}))['models']
                  as List?)
              ?.cast<String>()
              .toSet() ??
          tables(p!)
              .where(
                (t) => t['kind'] != 'other' && layoutInScope(p!, chosenArea, t),
              )
              .map(layoutModelKey)
              .toSet();
      String mode = p!['arrangementMode'] ?? 'Standard';
      List<Json> selection = [];
      bool hasTables = false, seated = false, audience = false, stands = false;
      void refreshScope({bool reset = false}) {
        final scoped = movableLayoutItems(p!, chosenArea);
        final keys = scoped.map(layoutModelKey).toSet();
        chosenModels = chosenModels.intersection(keys);
        if (reset && chosenModels.isEmpty) {
          chosenModels = scoped
              .where((t) => t['kind'] != 'other')
              .map(layoutModelKey)
              .toSet();
        }
        selection = scoped
            .where((t) => chosenModels.contains(layoutModelKey(t)))
            .toList();
        hasTables = selection.any((t) => t['kind'] == 'table');
        seated = selection.any(
          (t) => t['kind'] == 'table' && furnitureUse(t) == furnitureUses.first,
        );
        audience = selection.any(
          (t) => ['chair', 'bench', 'pmr'].contains(t['kind']),
        );
        stands =
            available &&
            selection.any(
              (t) => t['kind'] == 'table' && t['usage'] != 'Places assises',
            );
        if (!(mode == 'Standard' ||
            mode == 'Scène' && audience ||
            mode == 'Oblique' && hasTables ||
            mode == 'Parcours' && stands)) {
          mode = 'Standard';
        }
      }

      final remembered = layoutSavedSettings(p!, {'area': chosenArea});
      final aisleZones = rows(p!, 'items').where(canAlignAlongZone).toList();
      String savedAisle(Map settings) =>
          aisleZones.any((z) => z['id'] == settings['arrangementAisle'])
          ? settings['arrangementAisle'] as String
          : '';
      var aisle = savedAisle(remembered);
      final comfort = eventComfort(p!);
      bool hasMobility() =>
          eventHasPmr(p!) || selection.any((t) => adaptedPlaces(t).isNotEmpty);
      bool? sharedChoice =
          p!['comfort']?['sharedClearance'] as bool? ??
          (p!['layoutSelection']?['sharedClearance'] as bool?);
      bool sharedEnabled() =>
          sharedChoice ?? (aisle.isNotEmpty && hasMobility());
      var compactWall = comfort['compactChairWall'] == true;
      var pmrGap = number(comfort['sharedPmrGap']);
      final minGap = max(.1, number(comfort['sharedGap']));
      String distanceLabel(double value) =>
          '${value.toStringAsFixed(2).replaceAll('.', ',')} m';
      double exampleDistance() {
        final depths =
            number(comfort['seatDepth']) + number(comfort['pmrDepth']);
        return sharedEnabled()
            ? depths + pmrGap
            : max(
                number(comfort['tableGap']),
                depths + number(comfort['pmrAisleWidth']),
              );
      }

      if (remembered['mode'] is String) {
        mode = remembered['mode'];
      }
      var previousRouteError = mode == 'Parcours' && chosenArea.isEmpty
          ? parcoursFurnitureError(p!)
          : null;
      refreshScope(reset: true);
      final settings = remembered['parcoursSettings'] as Map? ?? {};
      var orientation = settings['orientation'] ?? parcoursOrientations.first;
      var closure = settings['closure'] ?? parcoursClosures.first;
      var circulation = settings['circulation'] ?? 'Fermé';
      var wallLayout = settings['wallLayout'] ?? parcoursWallLayouts.first;
      var wall = remembered['wallSupport'] ?? p!['wallSupport'] ?? 'Aucun';
      var snapshot = clone(p!);
      final selectedZones = rows(p!, 'items')
          .where(
            (i) => i['kind'] == 'zone' && i['parcoursAccess'] == 'À desservir',
          )
          .map((i) => i['id'] as String)
          .toSet();
      final exhibitorGap = eventExhibitorGap(p!);
      var byGoal = false;
      final route = DialogRoute<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, update) => KeyboardDialog(
            title: const Text('Disposition automatique'),
            content: SizedBox(
              width: 460,
              height: wizardPageHeight,
              child: WizardScroll(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    layoutSelectionControls(
                      chosenArea,
                      chosenModels,
                      (area, models) => update(() {
                        final changedArea = chosenArea != area;
                        if (changedArea) {
                          final saved = layoutSavedSettings(p!, {'area': area});
                          mode = saved['mode'] as String? ?? mode;
                          final route = saved['parcoursSettings'] as Map? ?? {};
                          orientation = route['orientation'] ?? orientation;
                          closure = route['closure'] ?? closure;
                          circulation = route['circulation'] ?? circulation;
                          wallLayout = route['wallLayout'] ?? wallLayout;
                          wall = saved['wallSupport'] ?? wall;
                          aisle = savedAisle(saved);
                        }
                        chosenArea = area;
                        chosenModels = models;
                        refreshScope(reset: changedArea);
                        previousRouteError = null;
                      }),
                      expanded: zoneId != null,
                    ),
                    if (hasTables || audience)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '3. Quelle disposition ?',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (selection.isEmpty)
                      const Text(
                        'Aucun mobilier à disposer. Cochez un modèle mobile ou choisissez une autre zone.',
                      )
                    else if (hasTables || audience)
                      _PlanChoices(
                        {
                          'Standard': 'Standard',
                          if (hasTables) 'Oblique': 'Tables en oblique',
                          if (stands) 'Parcours': 'Parcours des exposants en S',
                          if (audience) 'Scène': 'Sièges face à une scène',
                        },
                        mode,
                        (value) => update(() {
                          previousRouteError = null;
                          mode = value;
                        }),
                      ),
                    if (mode != 'Standard' && audience && hasTables)
                      Text(
                        mode == 'Scène'
                            ? 'Les tables resteront en place.'
                            : 'Les sièges indépendants resteront en place.',
                      ),
                    if (selection.isNotEmpty) ...[
                      if (mode == 'Standard' && seated && lotoStage(p!) != null)
                        lotoDirectionPicker(
                          p!,
                          lotoDirection,
                          (v) => update(() => lotoDirection = v),
                        ),
                      ExpansionTile(
                        key: ValueKey('layout-advanced-$mode'),
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Réglages avancés'),
                        subtitle: Text(
                          mode == 'Standard'
                              ? '$corner · Appui : ${supportChoiceLabel(wall)}'
                              : 'Appui : ${supportChoiceLabel(wall)}',
                        ),
                        children: [
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey('layout-support-$chosenArea-$wall'),
                            initialValue: wall,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText:
                                  chosenArea != '' &&
                                      chosenArea != layoutOutside
                                  ? 'Appui sur les limites de la zone'
                                  : 'Appui sur les murs de la salle',
                            ),
                            items: wallModes
                                .map(
                                  (value) => DropdownMenuItem(
                                    value: value,
                                    child: Text(supportChoiceLabel(value)),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) => update(() => wall = value!),
                          ),
                          const SizedBox(height: 12),
                          if (mode == 'Standard')
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: corner,
                              decoration: const InputDecoration(
                                labelText: 'Point de départ',
                              ),
                              items: arrangementCorners
                                  .map(
                                    (value) => DropdownMenuItem(
                                      value: value,
                                      child: Text(value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) =>
                                  update(() => corner = value),
                            ),
                          if (mode == 'Standard' &&
                              aisleZones.isNotEmpty &&
                              hasTables) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              key: ValueKey('layout-aisle-$chosenArea-$aisle'),
                              initialValue: aisle,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText:
                                    'Aligner les tables le long d’une allée',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Sans alignement'),
                                ),
                                for (final z in aisleZones)
                                  DropdownMenuItem(
                                    value: z['id'] as String,
                                    child: Text(
                                      '${z['label']}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (value) =>
                                  update(() => aisle = value ?? ''),
                            ),
                            if (aisle.isNotEmpty)
                              const Text(
                                'Les colonnes partent des deux bords de la zone vers les murs. Les côtés autorisés peuvent toucher l’allée. Le mobilier restant est placé dans l’espace disponible.',
                              ),
                          ],
                          if (mode == 'Standard' && seated) ...[
                            SwitchListTile(
                              key: const ValueKey('layout-shared-clearance'),
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Dégagement partagé entre tables',
                              ),
                              subtitle: Text(
                                sharedEnabled()
                                    ? 'Sans circulation entre les rangées. Vérifiez que chacun peut manœuvrer à tour de rôle.'
                                    : 'Une allée de circulation est ajoutée entre les assises.',
                              ),
                              value: sharedEnabled(),
                              onChanged: (v) => update(() => sharedChoice = v),
                            ),
                            SwitchListTile(
                              key: const ValueKey('layout-compact-wall'),
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Sans allée derrière les chaises côté mur',
                              ),
                              subtitle: Text(
                                compactWall
                                    ? 'Recul de ${distanceLabel(chairWallDistance({'comfort': comfort}))} pour une chaise ordinaire. Passage PMR conservé.'
                                    : 'Une allée reste libre derrière les chaises côté mur.',
                              ),
                              value: compactWall,
                              onChanged: (v) => update(() => compactWall = v),
                            ),
                            if (sharedEnabled())
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Dégagement libre avec fauteuil',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Réduire de 5 cm',
                                    onPressed: pmrGap <= minGap
                                        ? null
                                        : () => update(
                                            () => pmrGap = max(
                                              minGap,
                                              (pmrGap * 100 - 5).round() / 100,
                                            ),
                                          ),
                                    icon: const Icon(Icons.remove),
                                  ),
                                  Text(distanceLabel(pmrGap)),
                                  IconButton(
                                    tooltip: 'Augmenter de 5 cm',
                                    onPressed: pmrGap >= 3
                                        ? null
                                        : () => update(
                                            () => pmrGap = min(
                                              3.0,
                                              (pmrGap * 100 + 5).round() / 100,
                                            ),
                                          ),
                                    icon: const Icon(Icons.add),
                                  ),
                                ],
                              ),
                            Text(
                              'Fauteuil face à une chaise · ${distanceLabel(exampleDistance())} minimum entre les bords des tables',
                              style: Theme.of(c).textTheme.titleSmall,
                            ),
                            const Text(
                              'Réglage de l’événement, également disponible dans Confort.',
                            ),
                          ],
                        ],
                      ),
                      if (mode == 'Parcours') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: circulation,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Type de parcours',
                          ),
                          items: parcoursCirculations
                              .map(
                                (v) => DropdownMenuItem(
                                  value: v,
                                  child: Text('Parcours ${v.toLowerCase()}'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => update(() => circulation = v!),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          circulation == 'Fermé'
                              ? 'Chemin imposé : tous les exposants doivent être visités, sans raccourci. Si les tables et les appuis ne permettent pas de fermer le passage, le calcul le signale.'
                              : 'Circulation libre : disposition optimisée, avec des raccourcis possibles entre les allées.',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Plan actuel — choisir les zones à desservir',
                        ),
                        const SizedBox(height: 8),
                        ParcoursSnapshot(
                          project: snapshot,
                          selected: selectedZones,
                          onToggle: (id) => update(() {
                            if (!selectedZones.add(id)) {
                              selectedZones.remove(id);
                            }
                          }),
                        ),
                        const SizedBox(height: 8),
                        ...rows(snapshot, 'items')
                            .where((i) => i['kind'] == 'zone')
                            .map(
                              (zone) => CheckboxListTile(
                                key: ValueKey('parcours-zone-${zone['id']}'),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  (zone['label'] ?? '')
                                          .toString()
                                          .trim()
                                          .isEmpty
                                      ? 'Zone sans libellé'
                                      : zone['label'],
                                ),
                                subtitle: Text(
                                  zone['zoneFill'] == 'Invisible'
                                      ? 'Zone invisible dans le plan'
                                      : 'Passage le long d’un bord accessible',
                                ),
                                value: selectedZones.contains(zone['id']),
                                onChanged: (v) => update(() {
                                  if (v == true) {
                                    selectedZones.add(zone['id']);
                                  } else {
                                    selectedZones.remove(zone['id']);
                                  }
                                }),
                              ),
                            ),
                        const Text(
                          'Les zones cochées sont desservies par leur bord, sans table contre elles. Les autres restent hors des étapes du parcours. Les allées traversables se règlent dans les propriétés de la zone.',
                        ),
                        ...rows(snapshot, 'items')
                            .where(
                              (zone) =>
                                  zone['kind'] == 'zone' &&
                                  zone['zoneFill'] == 'Invisible',
                            )
                            .map(
                              (zone) => SwitchListTile(
                                key: ValueKey('parcours-passage-${zone['id']}'),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  'Allée traversable : ${(zone['label'] ?? '').toString().trim().isEmpty ? 'zone sans libellé' : zone['label']}',
                                ),
                                subtitle: const Text(
                                  'Tables interdites, visiteurs autorisés',
                                ),
                                value: zone['parcoursPassage'] == 'Oui',
                                onChanged: (value) => update(
                                  () => zone['parcoursPassage'] = value
                                      ? 'Oui'
                                      : 'Non',
                                ),
                              ),
                            ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: orientation,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Orientation des rangées',
                          ),
                          items: parcoursOrientations
                              .map(
                                (v) =>
                                    DropdownMenuItem(value: v, child: Text(v)),
                              )
                              .toList(),
                          onChanged: (v) => update(() => orientation = v!),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          key: const ValueKey('parcours-gap-info'),
                          'Espace exposants dos à dos : ${exhibitorGap.toStringAsFixed(2).replaceAll('.', ',')} m — réglé dans Confort de l’événement.',
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: closure,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Tables de fermeture',
                          ),
                          items: parcoursClosures
                              .map(
                                (v) =>
                                    DropdownMenuItem(value: v, child: Text(v)),
                              )
                              .toList(),
                          onChanged: (v) => update(() => closure = v!),
                        ),
                        const SizedBox(height: 12),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: wallLayout,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Appui des rangées',
                          ),
                          items: parcoursWallLayouts
                              .map(
                                (v) =>
                                    DropdownMenuItem(value: v, child: Text(v)),
                              )
                              .toList(),
                          onChanged: (v) => update(() => wallLayout = v!),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Avec une seule entrée, les rangées alternées et une rangée de liaison imposent une boucle sans demi-tour. Un appui au mur autorisé ferme les raccourcis ; les assises et le passage de retour gardent leur espace.',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Tables rectangulaires ou carrées, pivotées sans redimensionnement. Les exposants se placent dans les îlots fermés. Le passage visiteurs reste celui du plan. Les positions fixées et les tables de service sont conservées.',
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Entre les rangées : la longueur de la table de bout doit correspondre à l’espace choisi pour fermer sans trou. À l’extérieur : elle doit couvrir cet espace. Une fermeture est omise si le mur ferme déjà le bout.',
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              if (rows(
                p!,
                'types',
              ).any((t) => t['enabled'] == true && goalKind(p!, t) >= 0))
                TextButton.icon(
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Objectifs et zones'),
                  onPressed: () {
                    byGoal = true;
                    Navigator.pop(c, false);
                  },
                ),

              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: selection.isEmpty
                    ? null
                    : () {
                        Navigator.pop(c, true);
                      },
                child: const Text('Disposer'),
              ),
            ],
          ),
        ),
      );
      final accepted = await Navigator.of(context).push(route);
      await route.completed;
      if (byGoal && mounted) {
        await goalPlanner(zoneId: chosenArea == '' ? null : chosenArea);
        return;
      }
      if (accepted != true || !mounted) return;
      if (previousRouteError != null && mode == 'Standard') {
        final useStandard = await showDialog<bool>(
          context: context,
          builder: (c) => KeyboardDialog(
            title: const Text('Parcours impossible'),
            content: SingleChildScrollView(child: Text(previousRouteError!)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Fermer'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Essayer la disposition standard'),
              ),
            ],
          ),
        );
        if (!mounted || useStandard != true) return;
      }
      if (mode != 'Standard') {
        chosenModels =
            chosenModels.intersection(
              layoutModelsForMode(p!, chosenArea, mode),
            )..addAll(
              selection.where((t) => t['kind'] == 'other').map(layoutModelKey),
            );
      }
      final layoutSelection = <String, dynamic>{
        'area': chosenArea,
        'models': chosenModels.toList(),
        if (mode == 'Standard' && seated) 'sharedClearance': sharedEnabled(),
        'previousMode': p!['arrangementMode'] ?? 'Standard',
        'wallSupport': wall,
      };
      if (mode == 'Oblique') {
        arrangementDialogOpen = false;
        await obliqueDisposition(selection: layoutSelection);
        return;
      }
      if (mode == 'Scène') {
        arrangementDialogOpen = false;
        await audienceDisposition(selection: layoutSelection);
        return;
      }
      final draft = clone(p!);
      draft['layoutSelection'] = layoutSelection;
      draft['arrangementCorner'] = corner;
      if (mode == 'Standard' && seated && lotoStage(draft) != null) {
        draft['lotoDirection'] = lotoDirection;
      }
      draft['arrangementAisle'] = hasTables ? aisle : '';
      if (mode == 'Standard' &&
          seated &&
          (compactWall ||
              sharedEnabled() ||
              draft['comfort'] != null && sharedChoice != null)) {
        draft['comfort'] = {
          ...comfort,
          'sharedClearance': sharedEnabled(),
          'compactChairWall': compactWall,
          'sharedPmrGap': pmrGap,
        };
      }
      draft['arrangementMode'] = mode;
      draft['wallSupport'] = wall;
      if (mode == 'Parcours' && parcoursFurnitureError(draft) != null) {
        await showDialog<void>(
          context: context,
          builder: (c) => KeyboardDialog(
            title: const Text('Parcours impossible'),
            content: Text(parcoursFurnitureError(draft)!),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Fermer'),
              ),
            ],
          ),
        );
        return;
      }
      if (mode == 'Parcours') {
        for (final zone in rows(
          draft,
          'items',
        ).where((i) => i['kind'] == 'zone')) {
          zone['parcoursAccess'] = selectedZones.contains(zone['id'])
              ? 'À desservir'
              : 'À exclure';
          final draft = rows(
            snapshot,
            'items',
          ).firstWhere((i) => i['id'] == zone['id']);
          zone['parcoursPassage'] =
              draft['parcoursPassage'] ?? zone['parcoursPassage'] ?? 'Non';
        }
        draft['wallSupport'] = wall;
        draft['parcoursSettings'] = {
          'orientation': orientation,
          'closure': closure,
          'exhibitorGap': exhibitorGap,
          'wallLayout': wallLayout,
          'circulation': circulation,
          'imposedLoop': circulation == 'Fermé',
        };
      }
      setState(() => arranging = true);
      try {
        final result = await _placementDialog(
          context,
          'Disposition en cours…',
          'arrange',
          draft,
          runner: widget.arrangementRunner,
        );
        if (result == null || !mounted || planReadOnly) return;
        if (!await reviewLayout(
          result,
          comparisonSource: mode == 'Standard' ? draft : null,
        )) {
          return;
        }
        change(() {
          p!.clear();
          p!.addAll(result);
        }, reason: 'Avant disposition automatique');
        final failed = tables(p!).where((t) => unplacedTable(p!, t)).length;
        toast(
          failed == 0
              ? (parcoursWarnings(p!).isEmpty
                    ? 'Disposition proposée. Examiner les contrôles.'
                    : 'Parcours proposé avec des points à vérifier dans Contrôles.')
              : mode == 'Parcours'
              ? '$failed tables non intégrées au parcours, placées hors salle en rouge. Vérifier les fermetures, les dimensions et les passages dans Contrôles.'
              : 'Pas assez de place : $failed tables placées hors salle, en rouge. Réduire le nombre de tables ou revoir la salle et les passages.',
          details: arrangementDetails,
        );
      } catch (error) {
        if (mounted) {
          toast(
            'Disposition impossible : ${operationError(error)} Le plan précédent est conservé.',
          );
        }
      } finally {
        if (mounted) setState(() => arranging = false);
      }
    } finally {
      arrangementDialogOpen = false;
    }
  }

  Offset boundedPlanDrag(Offset delta) {
    final origins = dragOrigins.values.toList();
    final minX = origins.map((i) => number(i['x'])).reduce(min);
    final minY = origins.map((i) => number(i['y'])).reduce(min);
    var dx = max(-minX, delta.dx), dy = max(-minY, delta.dy);
    if (origins.length == 1) {
      final origin = origins.single;
      dx = dx.clamp(
        -minX,
        max(
          -minX,
          number(p!['room']['width']) -
              number(origin['x']) -
              number(origin['w']),
        ),
      );
      dy = dy.clamp(
        -minY,
        max(
          -minY,
          number(p!['room']['height']) -
              number(origin['y']) -
              number(origin['h']),
        ),
      );
    }
    return Offset(dx, dy);
  }

  void movePlanDrag(Offset delta) {
    if (dragOrigins.isEmpty) return;
    if (dragAnnotationLabel) {
      dragPreview.value = delta;
      return;
    }
    final Offset(:dx, :dy) = boundedPlanDrag(delta);
    final moving = rows(
      p!,
      'items',
    ).where((i) => dragOrigins.containsKey(i['id'])).toList();
    for (final item in moving) {
      item['x'] = number(dragOrigins[item['id']]!['x']) + dx;
      item['y'] = number(dragOrigins[item['id']]!['y']) + dy;
    }
    final snap = snapActive
        ? magneticSnap(p!, dragOrigins.keys.toSet(), threshold: snapThreshold)
        : const MagneticSnap();
    for (final item in moving) {
      item['x'] = max(0.0, number(item['x']) + snap.dx);
      item['y'] = max(0.0, number(item['y']) + snap.dy);
    }
    dragSnap.value = snap;
    dragPreview.value = Offset(dx + snap.dx, dy + snap.dy);
  }

  Iterable<Widget> tableMarkerWidgets(
    Json item,
    PlanGeometry geometry,
    double scale,
    Map<String, Color> colors,
  ) sync* {
    final names = tableMarkers(p!, item['id']);
    const pmr = 'Mobilité / PMR';
    final positions = names.contains(pmr)
        ? pmrMarkerPositions(p!, item, geometry, scale)
        : <int, Point<double>>{};
    if (positions.isNotEmpty) names.remove(pmr);
    final w = number(item['w']) * scale, h = number(item['h']) * scale;
    var x = 9.0, y = h - 8;
    for (final name in names) {
      while (positions.values.any((pt) => pt.distanceTo(Point(x, y)) < 13)) {
        x += 15;
        if (x + 6 > w) {
          x = 9;
          y -= 14;
        }
      }
      yield Positioned(
        left: x - 6,
        top: y - 6,
        child: Tooltip(
          message: name,
          child: PlanMarker(name: name, color: colors[name]!),
        ),
      );
      x += 15;
      if (x + 6 > w) {
        x = 9;
        y -= 14;
      }
    }
    for (final entry in positions.entries) {
      yield Positioned(
        key: ValueKey('pmr-marker-${item['id']}-${entry.key}'),
        left: entry.value.x - 6,
        top: entry.value.y - 6,
        child: Tooltip(
          message: '$pmr · Place ${entry.key + 1}',
          child: PlanMarker(name: pmr, color: colors[pmr]!),
        ),
      );
    }
  }

  Widget planTool(
    String id,
    IconData icon,
    String label,
    VoidCallback? callback, {
    bool active = false,
  }) {
    final enabled =
        callback != null &&
        (!planReadOnly ||
            ['magnet', 'measure', 'center', 'plan-lock'].contains(id)) &&
        !(id == 'plan-lock' && eventReadOnly);
    return _ToolControl(
      key: ValueKey('plan-control-$id'),
      label: toolNamesVisible
          ? (id == 'plan-lock' ? 'Verrouillage' : _toolNames[id])
          : null,
      icon: icon,
      active: active,
      enabled: enabled,
      builder: (face, _) => IconButton(
        key: ValueKey('plan-tool-$id'),
        tooltip: label,
        onPressed: enabled
            ? () {
                closeAdvancedTools();
                callback();
              }
            : null,
        isSelected: active,
        padding: EdgeInsets.zero,
        icon: face,
      ),
    );
  }

  Widget planMenu(
    String id,
    IconData icon,
    String label,
    List<PopupMenuEntry<String>> entries,
    ValueChanged<String> onSelected, {
    bool active = false,
  }) {
    final enabled =
        entries.whereType<PopupMenuItem<String>>().any(
          (entry) => entry.enabled,
        ) &&
        !(planReadOnly &&
            ['rotate', 'joining', 'wall', 'settings', 'layers'].contains(id));
    return _ToolControl(
      key: ValueKey('plan-control-$id'),
      label: toolNamesVisible ? _toolNames[id] : null,
      icon: icon,
      enabled: enabled,
      active: active,
      builder: (face, open) => PopupMenuButton<String>(
        key: ValueKey('plan-tool-$id'),
        tooltip: label,
        enabled: enabled,
        itemBuilder: (_) => entries,
        onOpened: () => open(true),
        onCanceled: () => open(false),
        onSelected: (value) {
          open(false);
          closeAdvancedTools();
          onSelected(value);
        },
        child: face,
      ),
    );
  }

  void rotatePlanSelection(Json? item, {bool all = false}) {
    if (all) {
      change(() => rotateTables(p!));
      return;
    }
    final ids = selectedTables
        .where((id) => tables(p!).any((t) => t['id'] == id))
        .toSet();
    final targets = ids.isNotEmpty
        ? tables(p!).where((t) => ids.contains(t['id'])).toList()
        : item == null
        ? <Json>[]
        : [item];
    if (targets.isEmpty || targets.any((i) => i['fixed'] == true)) return;
    change(() {
      if (ids.length > 1) {
        transformTableSelection(p!, ids, rotate: true);
      } else {
        rotateTable(targets.single, p!);
      }
    });
  }

  Widget planToolbar(Json? item, List<String> markerNames) {
    final doors = rows(p!, 'items').where((t) => t['kind'] == 'door');
    final swings = doors.any(
      (d) => doorOpenings.skip(1).contains(d['opening']),
    );
    final clearances = swings || doors.any((d) => d['doorPmr'] == 'Oui');
    final hasSeatSpace = tables(p!).any(_hasSeatSpace);
    final targets = selectedTables.isNotEmpty
        ? tables(p!).where((t) => selectedTables.contains(t['id'])).toList()
        : item == null
        ? <Json>[]
        : [item];
    final locked =
        targets.isNotEmpty && targets.every((i) => i['fixed'] == true);
    final canRotate =
        targets.isNotEmpty && targets.every((i) => i['fixed'] != true);
    final adaptive =
        item != null && item['kind'] == 'table' && item['capacity'] > 0;
    final outsideTables = tables(p!)
        .where((t) => t['fixed'] != true && tableOutsideRoom(p!, t))
        .map((t) => t['id'] as String)
        .toSet();
    const advancedLabels = <String, String>{
      'plan-control-filter': 'Filtrer',
      'plan-control-layers': 'Ordre d’affichage',
      'plan-control-measure': 'Mesurer',
      'plan-control-adapted': 'Places adaptées',
      'plan-control-fixed': 'Fixer la position',
      'plan-control-remove-outside': 'Retirer hors salle',
      'plan-control-organize': 'Organiser',
      'plan-control-clear-room': 'Vider la salle',
      'plan-control-joining': 'Accolement',
      'plan-control-wall': 'Appui au mur',
    };
    final allTools = <Widget>[
      planTool(
        'plan-lock',
        p!['planLocked'] == true ? Icons.lock : Icons.lock_open,
        p!['planLocked'] == true
            ? 'Déverrouiller le plan'
            : 'Verrouiller le plan',
        togglePlanLock,
        active: p!['planLocked'] == true,
      ),
      planTool(
        'magnet',
        Icons.my_location,
        'Magnétisme — déplacement et redimensionnement · Alt pour désactiver temporairement',
        () => setState(() {
          magnetismEnabled = !magnetismEnabled;
          dragSnap.value = const MagneticSnap();
        }),
        active: magnetismEnabled,
      ),
      planTool(
        'pan',
        Icons.pan_tool_outlined,
        panMode
            ? 'Déplacement de la vue — cliquer pour revenir à la sélection'
            : 'Déplacer la vue — mode main, clic central ou ${widget.store.panShortcut} + glisser',
        toggleNavigationMode,
        active: panMode,
      ),
      planMenu(
        'select',
        selectRectangle
            ? Icons.select_all
            : moveAssembly
            ? Icons.widgets_outlined
            : Icons.ads_click,
        selectRectangle
            ? 'Sélection — rectangle'
            : moveAssembly
            ? 'Sélection — groupée'
            : 'Sélection — multiple',
        [
          CheckedPopupMenuItem(
            value: 'multiple',
            checked: !moveAssembly && !selectRectangle,
            child: const Text(
              'Sélection multiple — Ctrl + clic pour ajouter ou retirer',
            ),
          ),
          CheckedPopupMenuItem(
            value: 'rectangle',
            checked: selectRectangle,
            child: const Text('Sélection par rectangle — Ctrl pour compléter'),
          ),
          CheckedPopupMenuItem(
            value: 'group',
            checked: moveAssembly,
            child: const Text('Sélection groupée — toutes les tables accolées'),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'navigation-shortcut',
            child: Text('Régler la touche de déplacement…'),
          ),
        ],
        (value) {
          if (value == 'navigation-shortcut') {
            navigationSettings();
            return;
          }
          setState(() {
            panMode = false;
            spacePan.value = false;
            moveAssembly = value == 'group';
            selectRectangle = value == 'rectangle';
            multiSelect = false;
          });
        },
        active: !panMode,
      ),
      planMenu(
        'display',
        Icons.visibility_outlined,
        'Affichage',
        [
          if (showsStands || parcoursPaths(p!, allowStale: true).isNotEmpty)
            CheckedPopupMenuItem(
              value: 'route',
              checked: routeVisible,
              child: const Text('Afficher le parcours proposé'),
            ),
          CheckedPopupMenuItem(
            value: 'names',
            checked: showPlaceLabels,
            child: const Text('Afficher les noms sur le mobilier'),
          ),
          if (hasSeatSpace)
            CheckedPopupMenuItem(
              value: 'seat-space',
              checked: showSeatSpace,
              child: const Text('Espace des assises'),
            ),
          if (swings)
            CheckedPopupMenuItem(
              value: 'swings',
              checked: showDoorSwings,
              child: const Text('Sens d’ouverture des portes'),
            ),
          if (clearances)
            CheckedPopupMenuItem(
              value: 'clearance',
              checked: showDoorClearance,
              child: const Text('Dégagements des portes'),
            ),
        ],
        (value) => setState(() {
          if (value == 'route') {
            if (eventReadOnly) {
              routeVisibilityOverride = !routeVisible;
            } else {
              p!['showParcours'] = !routeVisible;
            }
          }
          if (value == 'names') showPlaceLabels = !showPlaceLabels;
          if (value == 'seat-space') showSeatSpace = !showSeatSpace;
          if (value == 'swings') showDoorSwings = !showDoorSwings;
          if (value == 'clearance') showDoorClearance = !showDoorClearance;
          savePlanView();
          persist();
        }),
        active:
            showPlaceLabels ||
            (hasSeatSpace && showSeatSpace) ||
            (clearances && showDoorClearance) ||
            (routeVisible && parcoursPaths(p!, allowStale: true).isNotEmpty),
      ),
      planMenu(
        'filter',
        Icons.filter_alt_outlined,
        'Filtrer',
        availablePlanFilters(p!).entries
            .map(
              (entry) => CheckedPopupMenuItem<String>(
                value: entry.key,
                checked: planFilter == entry.key,
                child: Text(entry.value),
              ),
            )
            .toList(),
        (value) => setState(() => planFilter = value),
        active: planFilter != planFilters.first,
      ),
      planMenu('layers', Icons.layers_outlined, 'Ordre d’affichage', [
        for (final entry in planLayerActions.entries)
          PopupMenuItem(
            value: entry.key,
            enabled:
                selectedPlanIds().isNotEmpty &&
                !planReadOnly &&
                !rows(p!, 'items').any(
                  (i) =>
                      selectedPlanIds().contains(i['id']) && i['fixed'] == true,
                ),
            child: Text(entry.value),
          ),
      ], reorderPlanSelection),
      planMenu('rotate', Icons.rotate_right, 'Pivoter 90°', [
        PopupMenuItem(
          value: 'selection',
          enabled: canRotate,
          child: Text(
            selectedTables.length > 1
                ? 'Pivoter la sélection 90°'
                : 'Pivoter 90°',
          ),
        ),
        PopupMenuItem(
          value: 'all',
          enabled: tables(p!).isNotEmpty,
          child: const Text('Tout le mobilier : 90°'),
        ),
      ], (value) => rotatePlanSelection(item, all: value == 'all')),
      planTool(
        'measure',
        Icons.straighten,
        measuring ? 'Terminer la mesure' : 'Mesurer une distance',
        () => setState(() {
          measuring = !measuring;
          measureStart = measureEnd = null;
        }),
        active: measuring,
      ),
      planTool(
        'adapted',
        Icons.accessible,
        'Places adaptées',
        adaptive ? () => adaptedPlacesEdit(item) : null,
      ),
      planTool(
        'fixed',
        locked ? Icons.lock_outline : Icons.lock_open,
        'Position fixée',
        targets.isEmpty
            ? null
            : () => change(() {
                for (final target in targets) {
                  target['fixed'] = !locked;
                }
              }),
        active: locked,
      ),
      planTool(
        'edit',
        Icons.edit_outlined,
        'Modifier l’objet',
        item == null
            ? null
            : () =>
                  targets.length > 1 ? bulkPropertiesEditor() : itemEdit(item),
      ),
      planTool(
        'remove-outside',
        Icons.delete_sweep_outlined,
        'Retirer mobilier hors salle',
        outsideTables.isEmpty
            ? null
            : () => removePlanSelection(itemIds: outsideTables),
      ),
      planMenu('organize', Icons.more_horiz, 'Outils complémentaires', [
        const PopupMenuItem(
          value: 'search',
          child: Text('Rechercher sur le plan…'),
        ),
        PopupMenuItem(
          value: 'align',
          enabled: !planReadOnly,
          child: const Text('Aligner / répartir…'),
        ),
        PopupMenuItem(
          value: 'duplicate',
          enabled: !planReadOnly,
          child: const Text('Dupliquer la sélection'),
        ),
        PopupMenuItem(
          value: 'properties',
          enabled: !planReadOnly,
          child: const Text('Propriétés de la sélection…'),
        ),
        PopupMenuItem(
          value: 'numbers',
          enabled: !planReadOnly,
          child: const Text('Renuméroter volontairement…'),
        ),
      ], organizerTool),
      addPlanMenu(),
      planTool(
        'clear-room',
        Icons.cleaning_services_outlined,
        'Vider la salle',
        roomClear,
      ),
      planMenu(
        'settings',
        Icons.settings_outlined,
        'Salle et confort',
        [
          const PopupMenuItem(value: 'room', child: Text('Salle')),
          const PopupMenuItem(value: 'comfort', child: Text('Confort')),
        ],
        (value) {
          if (value == 'room') {
            roomEdit();
          } else {
            comfortEdit(p!);
          }
        },
      ),
      planMenu(
        'joining',
        Icons.link,
        'Accolement autorisé dans ce plan',
        joiningModes
            .map(
              (value) => CheckedPopupMenuItem<String>(
                value: value,
                checked: p!['joining'] == value,
                child: Text(value),
              ),
            )
            .toList(),
        (value) => change(() => p!['joining'] = value),
        active: p!['joining'] != 'Aucun',
      ),
      planMenu(
        'wall',
        Icons.border_outer,
        'Appui au mur',
        [
          const PopupMenuItem(
            enabled: false,
            child: Text(
              'Sans appui : maintien du passage. Avec appui : places côté mur retirées.',
            ),
          ),
          ...wallModes.map(
            (value) => CheckedPopupMenuItem<String>(
              value: value,
              checked:
                  (p!['wallSupport'] ?? 'Aucun').toString().replaceAll(
                    ' / allée centrale',
                    '',
                  ) ==
                  value,
              child: Text(value),
            ),
          ),
        ],
        (value) => change(() => p!['wallSupport'] = value),
        active: (p!['wallSupport'] ?? 'Aucun') != 'Aucun',
      ),
      planTool(
        'center',
        Icons.center_focus_strong,
        'Recentrer la vue',
        resetPlanView,
      ),
    ];
    final tools = {
      for (final tool in allTools) (tool.key as ValueKey?)?.value: tool,
    };
    Widget section(String name, List<String> ids) => Semantics(
      container: true,
      label: name,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [for (final id in ids) tools['plan-control-$id']!],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: toolNamesVisible
            ? 194
            : constraints.maxHeight < 680
            ? 96
            : 52,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Scrollbar(
            controller: toolbarScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              key: const ValueKey('plan-toolbar'),
              controller: toolbarScroll,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
              child: Column(
                children: [
                  _ToolControl(
                    label: toolNamesVisible ? 'Réduire' : null,
                    icon: toolNamesVisible
                        ? Icons.chevron_left
                        : Icons.keyboard_double_arrow_right,
                    builder: (face, _) => IconButton(
                      key: const ValueKey('tool-names'),
                      padding: EdgeInsets.zero,
                      tooltip: toolNamesVisible
                          ? 'Masquer les noms des outils'
                          : 'Afficher les noms des outils',
                      icon: face,
                      onPressed: () =>
                          setState(() => toolNamesVisible = !toolNamesVisible),
                    ),
                  ),
                  section('Sélection et déplacement', [
                    'select',
                    'pan',
                    'magnet',
                    'plan-lock',
                  ]),
                  const Divider(height: 8),
                  section('Création et réglages', ['add', 'settings']),
                  const Divider(height: 8),
                  section('Transformation', ['edit', 'rotate']),
                  const Divider(height: 8),
                  section('Affichage', ['display', 'center']),
                  const Divider(height: 8),
                  _ToolControl(
                    label: toolNamesVisible ? 'Autres outils' : null,
                    icon: Icons.more_horiz,
                    builder: (face, open) => PopupMenuButton<void>(
                      key: const ValueKey('plan-more-tools'),
                      onOpened: () {
                        advancedMenuOpen = true;
                        open(true);
                      },
                      onCanceled: () {
                        advancedMenuOpen = false;
                        open(false);
                      },
                      tooltip: 'Autres outils',
                      itemBuilder: (_) => [
                        PopupMenuItem<void>(
                          enabled: false,
                          child: SizedBox(
                            width: 280,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 12,
                              children: [
                                for (final group in const {
                                  'Mesures et contrôles': [
                                    'measure',
                                    'adapted',
                                    'fixed',
                                    'remove-outside',
                                  ],
                                  'Disposition': [
                                    'joining',
                                    'wall',
                                    'organize',
                                    'clear-room',
                                  ],
                                  'Affichage': ['filter', 'layers'],
                                }.entries) ...[
                                  SizedBox(
                                    width: 270,
                                    child: Text(
                                      group.key,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                  ),
                                  for (final tool in group.value.map(
                                    (id) =>
                                        tools['plan-control-$id']!
                                            as _ToolControl,
                                  ))
                                    SizedBox(
                                      width: 120,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          tool,
                                          Text(
                                            advancedLabels[(tool.key
                                                    as ValueKey)
                                                .value]!,
                                            style: TextStyle(
                                              color: tool.enabled
                                                  ? Theme.of(context)
                                                        .colorScheme
                                                        .onSurface
                                                  : Theme.of(context)
                                                        .disabledColor,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                      child: face,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget plan() {
    final presentFurniture = tables(p!).map((t) => t['id']).toSet();
    selectedTables.removeWhere((id) => !presentFurniture.contains(id));
    final review = planReview();
    final geometry = review.geometry;
    final attributionRows = review.assignments;
    final conflicts = review.conflicts;
    final palette = planMarkerColors(p!);
    final markerNames = palette.keys.toList();
    if (!availablePlanFilters(p!).containsKey(planFilter)) {
      planFilter = 'Toutes les tables';
    }
    final markerColors = {
      for (final entry in palette.entries) entry.key: Color(entry.value),
    };
    final counts = Map<String, int>.unmodifiable({
      for (final row in attributionRows)
        row['id'] as String: row['occupied'] as int,
    });
    final counterKey = ValueKey(
      'plan-${p!['id']}-$showPlaceLabels-${jsonEncode(attributionRows.map((r) => [r['id'], r['label'], r['occupied'], r['capacity']]).toList())}',
    );
    final room = p!['room'],
        ts = rows(p!, 'items').where((i) => i['id'] == selected).toList();
    final t = ts.isEmpty ? null : ts.first;
    final showConflict = t != null && conflicts.contains(t['id']);
    final reasons = showConflict
        ? review.findings
              .where(
                (f) =>
                    !f.ignored &&
                    f.itemIds.contains(t['id']) &&
                    (f.important || f.repair == 'move' || unplacedTable(p!, t)),
              )
              .toList()
        : <PreparationFinding>[];
    final pending = tables(p!)
        .where((item) => tableOutsideRoom(p!, item))
        .toList();
    final drawingBounds = [
      for (final item in rows(p!, 'items'))
        furnitureAabb(dragOrigins[item['id']] ?? item),
    ];
    final drawingWidth = drawingBounds.fold<double>(
      number(room['width']),
      (value, bounds) => max(
        value,
        number(bounds['x']) + number(bounds['w']) + (pending.isEmpty ? 0 : 1.0),
      ),
    );
    final drawingHeight = drawingBounds.fold<double>(
      number(room['height']),
      (value, bounds) => max(
        value,
        number(bounds['y']) + number(bounds['h']) + (pending.isEmpty ? 0 : 1.0),
      ),
    );
    final planDoors = rows(
      p!,
      'items',
    ).where((t) => t['kind'] == 'door').toList();
    final swingMargin = showDoorSwings
        ? planDoors
              .where((door) => '${door['opening']}'.startsWith('Extérieur'))
              .fold<double>(
                0,
                (margin, door) => max(
                  margin,
                  doorPlanGeometry(
                        p!,
                        dragOrigins[door['id']] ?? door,
                      )?.swing?.radius ??
                      0,
                ),
              )
        : 0.0;
    return Column(
      children: [
        if (!focusPlan)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 3),
            child: LayoutBuilder(
              builder: (context, space) {
                final colors = Theme.of(context).colorScheme;
                String metres(num value) => value
                    .toString()
                    .replaceFirst(RegExp(r'\.0$'), '')
                    .replaceAll('.', ',');
                final dimensions =
                    '${metres(room['width'])} × ${metres(room['height'])} m';
                final roomInfo = Row(
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: room['name'],
                        child: Text(
                          room['name'],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            dimensions,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
                final label = variantLabel;
                final compact =
                    label != null &&
                    space.maxWidth <
                        590 * MediaQuery.textScalerOf(context).scale(14) / 14;
                final actions = Row(
                  mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (label != null) ...[
                      if (compact)
                        Flexible(child: variantCaption(label))
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: space.maxWidth * .28,
                          ),
                          child: variantCaption(label),
                        ),
                      const SizedBox(width: 8),
                    ],
                    ...planViewActions(),
                  ],
                );
                if (compact) {
                  return Column(
                    key: const ValueKey('room-header'),
                    children: [roomInfo, actions],
                  );
                }
                return Row(
                  key: const ValueKey('room-header'),
                  children: [
                    Expanded(child: roomInfo),
                    const SizedBox(width: 8),
                    actions,
                  ],
                );
              },
            ),
          ),
        if (!focusPlan) selectionSummary(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  margin: focusPlan
                      ? EdgeInsets.zero
                      : const EdgeInsets.fromLTRB(20, 0, 10, 16),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: surfaceFor(const Color(0xffe4ebe7), elevated: true),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!focusPlan || focusTools) planToolbar(t, markerNames),
                      Expanded(
                        child: LayoutBuilder(
                          key: counterKey,
                          builder: (c, constraints) {
                            final scale = max(
                              .1,
                              min(
                                min(
                                  (constraints.maxWidth - 60) / drawingWidth,
                                  (constraints.maxHeight - 60) / drawingHeight,
                                ),
                                min(
                                  (constraints.maxWidth - 8) /
                                      (drawingWidth + 2 * swingMargin),
                                  (constraints.maxHeight - 8) /
                                      (drawingHeight + 2 * swingMargin),
                                ),
                              ),
                            );
                            planScale = scale;
                            planOrigin = Offset(
                              (constraints.maxWidth - drawingWidth * scale) / 2,
                              (constraints.maxHeight - drawingHeight * scale) /
                                  2,
                            );
                            Widget furnitureLayer(
                              Json i,
                            ) => positionedFurniture(
                              p!,
                              i,
                              geometry,
                              scale,
                              Positioned(
                                left: number(i['x']) * scale,
                                top: number(i['y']) * scale,
                                child: GestureDetector(
                                  key: ValueKey('plan-item-${i['id']}'),
                                  behavior: i['kind'] == 'zone'
                                      ? HitTestBehavior.opaque
                                      : HitTestBehavior.deferToChild,
                                  onTap: () => selectPlanItem(
                                    i,
                                    toggleHandles: true,
                                    additive: multiSelect || additiveClick,
                                  ),
                                  onDoubleTap: planReadOnly
                                      ? null
                                      : () => itemEdit(i),
                                  onSecondaryTapDown: (d) =>
                                      planContextMenu(d.globalPosition, i),
                                  dragStartBehavior: DragStartBehavior.down,
                                  onPanStart: (d) =>
                                      startSelectionDrag(i, d.globalPosition),
                                  onPanUpdate: (d) {
                                    if (i['fixed'] == true || dragBlocked) {
                                      return;
                                    }
                                    movePlanDrag(
                                      planDragDelta(d.globalPosition),
                                    );
                                  },
                                  onPanEnd: (_) => finishSelectionDrag(),
                                  onPanCancel: cancelPlanDrag,
                                  child: Opacity(
                                    opacity:
                                        i['kind'] == 'table' &&
                                            !tableMatchesFilter(
                                              p!,
                                              i,
                                              planFilter,
                                              geometry,
                                            ) &&
                                            !conflicts.contains(i['id'])
                                        ? .22
                                        : 1,
                                    child: SizedBox(
                                      width: number(i['w']) * scale,
                                      height: number(i['h']) * scale,
                                      child: CustomPaint(
                                        painter: ItemPainter(
                                          i,
                                          i['id'] == selected ||
                                              selectedObjects.contains(
                                                i['id'],
                                              ) ||
                                              (i['kind'] == 'table' &&
                                                  selectedTables.contains(
                                                    i['id'],
                                                  )),
                                          conflict: conflicts.contains(i['id']),
                                          occupied: counts[i['id']] ?? 0,
                                          capacity: isSeatingFurniture(i)
                                              ? usableSeatCapacity(
                                                  p!,
                                                  i,
                                                  geometry,
                                                )
                                              : 0,
                                        ),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            if (showSeatSpace &&
                                                _hasSeatSpace(i) &&
                                                !unplacedTable(p!, i))
                                              _seatSpace(
                                                i,
                                                geometry,
                                                scale,
                                                Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                              ),
                                            if (furnitureUse(i) ==
                                                furnitureUses[1])
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: CustomPaint(
                                                    painter:
                                                        StandPortionsPainter(
                                                          p!,
                                                          i,
                                                          showNames:
                                                              showPlaceLabels,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            if (i['kind'] == 'bench' ||
                                                i['kind'] == 'pmr')
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: SeatNumbers(p!, i),
                                                ),
                                              ),
                                            if (isSeatingFurniture(i) &&
                                                furnitureUse(i) ==
                                                    furnitureUses.first &&
                                                showPlaceLabels)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: ValueListenableBuilder<Matrix4>(
                                                    valueListenable: transform,
                                                    builder:
                                                        (
                                                          _,
                                                          matrix,
                                                          child,
                                                        ) => CustomPaint(
                                                          painter: PlaceLabelsPainter(
                                                            geometry.view(i),
                                                            tablePlaceLabels(
                                                              p!,
                                                              i,
                                                              geometry,
                                                            ),
                                                            geometry.blocked[i['id']] ??
                                                                {},
                                                            scale,
                                                            scale *
                                                                    matrix
                                                                        .getMaxScaleOnAxis() >=
                                                                85,
                                                          ),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            if (i['kind'] == 'table' &&
                                                adaptedPlaces(i).isNotEmpty)
                                              ...adaptedPlaces(geometry.view(i))
                                                  .where(
                                                    (a) =>
                                                        a['_automatic'] !=
                                                            true &&
                                                        a['slot'] <
                                                            geometry.capacity(
                                                              i,
                                                            ),
                                                  )
                                                  .map((a) {
                                                    final points =
                                                        placeLabelPositions(
                                                          geometry.view(i),
                                                          geometry.capacity(i),
                                                          geometry.blocked[i['id']] ??
                                                              {},
                                                        );
                                                    if (a['slot'] >=
                                                        points.length) {
                                                      return const SizedBox.shrink();
                                                    }
                                                    final point =
                                                        points[a['slot']];
                                                    return Positioned(
                                                      left:
                                                          (point.x * scale - 7)
                                                              .clamp(
                                                                0,
                                                                max(
                                                                  0,
                                                                  number(i['w']) *
                                                                          scale -
                                                                      14,
                                                                ),
                                                              ),
                                                      top: (point.y * scale - 7)
                                                          .clamp(
                                                            0,
                                                            max(
                                                              0,
                                                              number(i['h']) *
                                                                      scale -
                                                                  14,
                                                            ),
                                                          ),
                                                      child: Tooltip(
                                                        message:
                                                            'Place ${a['slot'] + 1} adaptée : ${a['width']} × ${a['depth']} m',
                                                        child: const Icon(
                                                          Icons.accessible,
                                                          color: Color(
                                                            0xff1565c0,
                                                          ),
                                                          size: 14,
                                                        ),
                                                      ),
                                                    );
                                                  }),
                                            if (i['kind'] == 'table')
                                              ...tableMarkerWidgets(
                                                i,
                                                geometry,
                                                scale,
                                                markerColors,
                                              ),
                                            if (conflicts.contains(i['id']))
                                              const Positioned(
                                                top: -12,
                                                right: -8,
                                                child: Tooltip(
                                                  message: 'Sélectionnez le mobilier pour voir la cause du conflit.',
                                                  child: Icon(
                                                    Icons.warning_amber,
                                                    color: Colors.red,
                                                    size: 16,
                                                  ),
                                                ),
                                              ),
                                            if (doorIcon(i) case final sign?)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(2),
                                                    child: ValueListenableBuilder<Matrix4>(
                                                      valueListenable:
                                                          transform,
                                                      builder: (_, matrix, child) {
                                                        final zoom = matrix
                                                            .getMaxScaleOnAxis();
                                                        final wide =
                                                            number(i['w']) *
                                                                    scale *
                                                                    zoom >
                                                                70 &&
                                                            number(i['h']) *
                                                                    scale *
                                                                    zoom >
                                                                24;
                                                        return FittedBox(
                                                          fit: BoxFit.contain,
                                                          child: Row(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              Icon(
                                                                sign,
                                                                key: ValueKey(
                                                                  "door-symbol-${i['id']}",
                                                                ),
                                                                size: 22,
                                                                color:
                                                                    const Color(
                                                                      0xff123c38,
                                                                    ),
                                                                semanticLabel:
                                                                    i['label'],
                                                              ),
                                                              if (wide) ...[
                                                                const SizedBox(
                                                                  width: 4,
                                                                ),
                                                                Text(
                                                                  '${i['label']}',
                                                                  style: const TextStyle(
                                                                    color: Color(
                                                                      0xff123c38,
                                                                    ),
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .bold,
                                                                    fontSize:
                                                                        13,
                                                                  ),
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                ),
                                              )
                                            else
                                              IgnorePointer(
                                                child: Center(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(2),
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        isSeatingFurniture(i)
                                                            ? furnitureUse(i) ==
                                                                          furnitureUses[1] &&
                                                                      standPortions(
                                                                        p!,
                                                                        i['id'],
                                                                      ).isNotEmpty
                                                                  ? ''
                                                                  : furniturePlanLabel(
                                                                      p!,
                                                                      i,
                                                                      geometry,
                                                                    )
                                                            : '${i['label']}',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                          fontSize: max(
                                                            8,
                                                            min(12, scale * .2),
                                                          ),
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color:
                                                              widget.darkMode &&
                                                                  [
                                                                    'Invisible',
                                                                    'Contour seul',
                                                                  ].contains(
                                                                    planFill(i),
                                                                  )
                                                              ? Theme.of(
                                                                      context,
                                                                    )
                                                                    .colorScheme
                                                                    .onSurface
                                                              : const Color(
                                                                  0xff123c38,
                                                                ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                            final staticLayers = orderedPlanWidgets([
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (!HardwareKeyboard
                                        .instance
                                        .isControlPressed) {
                                      clearPlanSelection();
                                    }
                                  },
                                  onSecondaryTapDown: (d) =>
                                      planContextMenu(d.globalPosition),
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: CustomPaint(
                                      size: Size(
                                        number(room['width']) * scale,
                                        number(room['height']) * scale,
                                      ),
                                      painter: GridPainter(
                                        scale,
                                        roomPolygon(room),
                                        dark: widget.darkMode,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              ...annotationPlanWidgets(
                                scale,
                                foreground: false,
                              ),
                              if (routeVisible &&
                                  parcoursPaths(
                                    p!,
                                    allowStale: true,
                                  ).isNotEmpty)
                                Positioned.fill(
                                  key: const ValueKey('plan-visitor-route'),
                                  child: IgnorePointer(
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        painter: ParcoursPainter(
                                          p!,
                                          scale,
                                          dark: widget.darkMode,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (pending.isNotEmpty)
                                Positioned(
                                  left:
                                      (number(room['width']) +
                                          max(.6, number(p!['aisle']))) *
                                      scale,
                                  top: 0,
                                  child: const Text(
                                    'Hors salle : manque de place',
                                    style: TextStyle(
                                      color: Colors.red,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              for (final item in planPaintOrder(p!))
                                if (!isPlanAnnotation(item))
                                  furnitureLayer(item),
                              ...annotationPlanWidgets(scale, foreground: true),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ValueListenableBuilder<MagneticSnap>(
                                    valueListenable: dragSnap,
                                    builder: (context, snap, _) => Stack(
                                      children: [
                                        if (snap.active)
                                          Positioned.fill(
                                            child: CustomPaint(
                                              painter: MagneticGuidePainter(
                                                snap.guides,
                                                scale,
                                              ),
                                            ),
                                          ),
                                        if (snap.active)
                                          Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Material(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                child: Text(
                                                  snap.label!,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (selectRectangle && !measuring)
                                Positioned.fill(
                                  child: Listener(
                                    behavior: HitTestBehavior.opaque,
                                    onPointerDown: (d) {
                                      if (d.buttons != kPrimaryMouseButton) {
                                        return;
                                      }
                                      selectionStart = selectionEnd =
                                          d.localPosition / scale;
                                      final hit = planItemAt(selectionStart!);
                                      final label = hit == null
                                          ? null
                                          : informativeLabelAt(
                                              selectionStart!,
                                              only: hit,
                                            );
                                      rectangleLabelDrag = label != null;
                                      rectangleDragItem =
                                          hit != null &&
                                              (selectedPlanIds().contains(
                                                    hit['id'],
                                                  ) ||
                                                  (!HardwareKeyboard
                                                      .instance
                                                      .isControlPressed))
                                          ? hit
                                          : null;
                                      rectanglePointerOrigin = d.position;

                                      selectionBase =
                                          HardwareKeyboard
                                              .instance
                                              .isControlPressed
                                          ? selectedPlanIds()
                                          : <String>{};
                                      selectionRectangle.value =
                                          Rect.fromPoints(
                                            d.localPosition,
                                            d.localPosition,
                                          );
                                    },
                                    onPointerMove: (d) {
                                      if (rectangleDragItem != null &&
                                          dragOrigins.isNotEmpty) {
                                        if (!dragBlocked) {
                                          movePlanDrag(
                                            planDragDelta(d.position),
                                          );
                                        }
                                        return;
                                      }
                                      if (selectionStart == null) return;
                                      selectionEnd = d.localPosition / scale;
                                      selectionRectangle.value =
                                          Rect.fromPoints(
                                            selectionStart! * scale,
                                            d.localPosition,
                                          );
                                    },
                                    onPointerUp: (_) {
                                      if (rectangleDragItem != null &&
                                          dragOrigins.isNotEmpty) {
                                        finishSelectionDrag();
                                        selectionStart = selectionEnd = null;
                                        selectionRectangle.value = null;
                                      } else {
                                        endRectanglePointer();
                                      }
                                      rectangleDragItem = null;
                                    },
                                    onPointerCancel: (_) {
                                      if (rectangleDragItem != null) {
                                        cancelPlanDrag();
                                      }
                                      rectangleDragItem = null;
                                      selectionStart = selectionEnd = null;
                                      selectionRectangle.value = null;
                                    },
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      dragStartBehavior: DragStartBehavior.down,
                                      onPanStart: (_) {
                                        final item = rectangleDragItem;
                                        if (item == null) return;
                                        startSelectionDrag(
                                          item,
                                          rectanglePointerOrigin,
                                          labelOnly: rectangleLabelDrag,
                                        );
                                        if (dragBlocked) {
                                          selectionStart = selectionEnd = null;
                                          rectangleDragItem = null;
                                        }
                                        selectionRectangle.value = null;
                                      },
                                      onPanUpdate: (d) {
                                        if (rectangleDragItem != null &&
                                            !dragBlocked) {
                                          movePlanDrag(
                                            planDragDelta(d.globalPosition),
                                          );
                                        }
                                      },
                                      onPanEnd: (_) =>
                                          finishRectangleSelection(),
                                      onTap: finishRectangleSelection,
                                      onDoubleTap: rectangleDoubleClick,
                                      onSecondaryTapDown: (d) =>
                                          planContextMenu(
                                            d.globalPosition,
                                            planItemAt(d.localPosition / scale),
                                          ),
                                      child: MouseRegion(
                                        onHover: (event) {
                                          final item = planItemAt(
                                            event.localPosition / scale,
                                          );
                                          rectangleTooltip.value = item == null
                                              ? ''
                                              : furnitureTooltip(
                                                  p!,
                                                  item,
                                                  geometry,
                                                );
                                        },
                                        onExit: (_) =>
                                            rectangleTooltip.value = '',
                                        child: ValueListenableBuilder<String>(
                                          valueListenable: rectangleTooltip,
                                          builder: (_, message, child) =>
                                              Tooltip(
                                                message: message,
                                                waitDuration: const Duration(
                                                  milliseconds: 450,
                                                ),
                                                child: child,
                                              ),
                                          child: RepaintBoundary(
                                            child: CustomPaint(
                                              painter:
                                                  SelectionRectanglePainter(
                                                    selectionRectangle,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (measuring)
                                Positioned.fill(
                                  child: GestureDetector(
                                    key: const ValueKey('distance-overlay'),
                                    behavior: HitTestBehavior.opaque,
                                    onTapDown: (d) => setState(() {
                                      final point = d.localPosition / scale;
                                      if (measureStart == null ||
                                          measureEnd != null) {
                                        measureStart = point;
                                        measureEnd = null;
                                      } else {
                                        measureEnd = point;
                                      }
                                    }),
                                    child: CustomPaint(
                                      painter: DistancePainter(
                                        measureStart,
                                        measureEnd,
                                        scale,
                                      ),
                                    ),
                                  ),
                                ),
                            ]);
                            Widget buildPlanCanvas(
                              BuildContext context,
                              Widget? child,
                            ) {
                              final changedIds = {
                                if (resizeOrigin != null) resizeOrigin!['id'],
                                for (final origin
                                    in rotationDrag?.origins ?? const <Json>[])
                                  origin['id'],
                              };
                              final changedAnnotations =
                                  <String, Map<Key?, Widget>>{};
                              return Stack(
                                key: const ValueKey('plan-canvas'),
                                clipBehavior: Clip.none,
                                children: [
                                  for (final layer in staticLayers)
                                    geometryPreviewLayer(
                                      layer,
                                      changedIds,
                                      changedAnnotations,
                                      scale,
                                      furnitureLayer,
                                    ),
                                  if (planDoors.isNotEmpty &&
                                      (showDoorSwings || showDoorClearance))
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          key: const ValueKey(
                                            'door-plan-overlay',
                                          ),
                                          painter: DoorPlanPainter(
                                            p!,
                                            planDoors,
                                            scale,
                                            swings: showDoorSwings,
                                            clearance: showDoorClearance,
                                            dark: widget.darkMode,
                                            repaint: dragPreview,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (showConflict &&
                                      hiddenConflictId != selected)
                                    for (final region in conflictRegions(
                                      p!,
                                      t,
                                      reasons,
                                    ))
                                      _conflictMark(region, scale),
                                  if (t != null &&
                                      !planReadOnly &&
                                      !rotationModeActive &&
                                      canResizePlanObject(t) &&
                                      !measuring)
                                    ...objectResizeHandles(t, scale),
                                  ...annotationResizeHandles(scale),
                                  ...planRotationControls(scale),
                                ],
                              );
                            }

                            return Listener(
                              key: const ValueKey('plan-view-navigation'),
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: (event) {
                                if (event.buttons == kMiddleMouseButton ||
                                    (spacePan.value &&
                                        event.buttons == kPrimaryMouseButton)) {
                                  viewPanPointer = event.pointer;
                                } else if (event.buttons ==
                                        kPrimaryMouseButton &&
                                    selectRectangle) {
                                  final canvas =
                                      planCanvasSurfaceKey.currentContext!
                                              .findRenderObject()
                                          as RenderBox;
                                  final local = canvas.globalToLocal(
                                    event.position,
                                  );
                                  if (!(Offset.zero & canvas.size).contains(
                                    local,
                                  )) {
                                    exteriorSelectionPointer = event.pointer;
                                    selectionStart = selectionEnd =
                                        local / scale;
                                    selectionBase =
                                        HardwareKeyboard
                                            .instance
                                            .isControlPressed
                                        ? selectedPlanIds()
                                        : <String>{};
                                    selectionRectangle.value = Rect.fromPoints(
                                      local,
                                      local,
                                    );
                                  }
                                }
                              },
                              onPointerMove: (event) {
                                if (exteriorSelectionPointer == event.pointer &&
                                    selectionStart != null) {
                                  selectionEnd = planPointer(
                                    event.position,
                                    scale,
                                  );
                                  selectionRectangle.value = Rect.fromPoints(
                                    selectionStart! * scale,
                                    selectionEnd! * scale,
                                  );
                                  return;
                                }
                                if (viewPanPointer != event.pointer) return;
                                final matrix = transform.value.clone();
                                matrix.storage[12] += event.delta.dx;
                                matrix.storage[13] += event.delta.dy;
                                transform.value = matrix;
                              },
                              onPointerUp: (event) {
                                if (exteriorSelectionPointer == event.pointer) {
                                  exteriorSelectionPointer = null;
                                  finishRectangleSelection();
                                  return;
                                }
                                if (viewPanPointer != event.pointer) return;
                                viewPanPointer = null;
                                savePlanView();
                                persist();
                              },
                              onPointerCancel: (event) {
                                if (exteriorSelectionPointer == event.pointer) {
                                  exteriorSelectionPointer = null;
                                  selectionStart = selectionEnd = null;
                                  selectionRectangle.value = null;
                                }
                                if (viewPanPointer == event.pointer) {
                                  viewPanPointer = null;
                                }
                              },
                              child: ValueListenableBuilder<bool>(
                                valueListenable: spacePan,
                                builder: (_, active, child) => MouseRegion(
                                  cursor: active
                                      ? SystemMouseCursors.grab
                                      : MouseCursor.defer,
                                  child: IgnorePointer(
                                    ignoring: active,
                                    child: child,
                                  ),
                                ),
                                child: InteractiveViewer(
                                  panEnabled: false,
                                  onInteractionEnd: (_) {
                                    setState(() {});
                                    savePlanView();
                                    persist();
                                  },
                                  transformationController: transform,
                                  minScale: .4,
                                  maxScale: 5,
                                  boundaryMargin: const EdgeInsets.all(500),
                                  child: Center(
                                    child: MouseRegion(
                                      onExit: (_) =>
                                          cursorPosition.value = null,
                                      child: Listener(
                                        onPointerDown: (event) {
                                          additiveClick = HardwareKeyboard
                                              .instance
                                              .isControlPressed;
                                        },
                                        onPointerHover: (event) =>
                                            cursorPosition.value =
                                                event.localPosition / scale,
                                        onPointerMove: (event) =>
                                            cursorPosition.value =
                                                event.localPosition / scale,
                                        child: SizedBox(
                                          key: planCanvasSurfaceKey,
                                          width: drawingWidth * scale,
                                          height: drawingHeight * scale,
                                          child: ListenableBuilder(
                                            listenable: geometryPreview,
                                            builder: buildPlanCanvas,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!focusPlan)
                SizedBox(
                  width: showLegend ? 250 : 165,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 20, 16),
                    child: SingleChildScrollView(
                      key: ValueKey(
                        showConflict
                            ? 'plan-sidebar-$selected'
                            : 'plan-sidebar',
                      ),
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonal(
                              key: const ValueKey('plan-arrange-button'),
                              onPressed:
                                  arranging ||
                                      planReadOnly ||
                                      preparingFurniture
                                  ? null
                                  : planningHub,
                              child: arranging
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text('Disposition en cours…'),
                                        ),
                                      ],
                                    )
                                  : const Text('Aménager la salle'),
                            ),
                          ),
                          if (showConflict) conflictHelp(t, reasons),
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => showLegend = !showLegend),
                            icon: Icon(
                              showLegend
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                            ),
                            label: Text(
                              showLegend
                                  ? 'Replier la légende'
                                  : 'Voir la légende',
                            ),
                          ),
                          if (showLegend) ...[
                            if (measuring)
                              Text(
                                measureEnd == null
                                    ? 'Cliquer deux points pour mesurer.'
                                    : 'Distance : ${(measureEnd! - measureStart!).distance.toStringAsFixed(2)} m',
                              ),
                            const Text(
                              'Légende',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (parcoursActive(p!) ||
                                layoutParcoursPaths(
                                  p!,
                                  allowStale: true,
                                ).isNotEmpty) ...[
                              if (!parcoursCurrent(p!) &&
                                  !layoutRoutesCurrent(p!))
                                Text(
                                  parcoursPaths(p!, allowStale: true).isEmpty
                                      ? 'Aucun tracé disponible.'
                                      : 'Dernier tracé en pointillés. Vous pouvez recalculer le parcours ou garder le plan actuel.',
                                ),
                              if (!parcoursCurrent(p!) &&
                                  !layoutRoutesCurrent(p!))
                                TextButton(
                                  onPressed: () => arrangeWithOptions(),
                                  child: const Text('Recalculer… (facultatif)'),
                                ),
                              const Text(
                                'Trait bleu : passage visiteurs. Les espaces entre les rangées sont réservés aux exposants.',
                              ),
                              if (parcoursWarnings(p!).isNotEmpty)
                                Text(
                                  parcoursWarnings(p!).join('\n'),
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              const SizedBox(height: 8),
                            ],
                            ...[
                              (const Color(0xffd7ddda), 'Vide'),
                              (
                                const Color(0xffffd9ad),
                                'Partiellement occupée',
                              ),
                              (const Color(0xffa9d8bf), 'Pleine'),
                            ].map(
                              (state) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 18,
                                      height: 12,
                                      color: state.$1,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(state.$2)),
                                  ],
                                ),
                              ),
                            ),
                            const ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.warning_amber,
                                color: Colors.red,
                              ),
                              title: Text(
                                'Rouge : conflit de place ou de couloir',
                              ),
                            ),
                            for (final id in conflicts)
                              TextButton(
                                onPressed: () => focusPlanItem(
                                  rows(
                                    p!,
                                    'items',
                                  ).firstWhere((i) => i['id'] == id),
                                ),
                                child: Text(
                                  'Conflit : ${rows(p!, 'items').firstWhere((i) => i['id'] == id)['label']}',
                                ),
                              ),
                            ...markerNames.map(
                              (name) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  children: [
                                    PlanMarker(
                                      name: name,
                                      color: markerColors[name]!,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(name)),
                                  ],
                                ),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Repères des groupes attribués. Pour un groupe réparti, vérifier les personnes à chaque table. PMR : accès à vérifier sur place.',
                              ),
                            ),
                            const Divider(),
                            const Text(
                              'Sélection',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (t == null)
                              const Text(
                                'Cliquer un objet. Double-clic pour modifier ses dimensions et sa position.',
                              ),
                            if (t != null) ...[
                              Text(
                                '${t['label']}',
                                style: const TextStyle(fontSize: 22),
                              ),
                              Text(
                                '${t['w']} × ${t['h']} m\nX ${number(t['x']).toStringAsFixed(2)} / Y ${number(t['y']).toStringAsFixed(2)}',
                              ),
                              if (t['kind'] == 'table')
                                Text(
                                  '${t['seating']} • ${t['sides']}\n${geometry.capacity(t)} places utilisables / ${t['capacity']} déclarées\n${(geometry.blocked[t['id']] ?? {}).isEmpty ? '' : 'Faces accolées sans assises : ${(geometry.blocked[t['id']] ?? {}).map((s) => {'left': 'gauche', 'right': 'droite', 'top': 'haut', 'bottom': 'bas'}[s]).join(', ')}'}',
                                ),
                              if (selectedTables.length > 1)
                                Text(
                                  '${selectedTables.length} tables sélectionnées',
                                ),
                              if ((t['note'] ?? '').toString().isNotEmpty)
                                Text('Note : ${t['note']}'),
                              TextButton(
                                onPressed: removePlanSelection,
                                child: const Text('Retirer mobilier'),
                              ),
                            ],
                            const Divider(),
                            const Text(
                              'Molette : zoom. Couleurs des tables : occupation. Couleur des zones et obstacles personnalisable. Accès libellés en clair.\nÉcart entre tables mesuré bord à bord, une seule fois. Assises contrôlées aux limites de salle. Pas de distance imposée avec les autres objets ; chevauchements signalés.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget inventory() {
    final placed = <String, int>{};
    for (final item in rows(p!, 'items')) {
      final id = item['type'];
      if (id is String) placed[id] = (placed[id] ?? 0) + 1;
    }
    return Column(
      children: [
        heading('Mobilier', furnitureGuide(selectedEventType(p!)), [
          FilledButton(
            onPressed: () => typeEdit(),
            child: const Text('Ajouter du mobilier'),
          ),
          if (widget.store.roomLibrary.isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.sync),
              onPressed: planReadOnly ? null : refreshRoomInventory,
              label: const Text('Actualiser depuis la salle'),
            ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: () => addTables(
              rows(p!, 'types').where((t) => t['enabled'] == true).toList(),
              all: true,
            ),
            child: const Text('Ajouter tout le mobilier sélectionné'),
          ),
        ]),
        if (selectedEventType(p!) != 'Concert / spectacle' ||
            tables(p!).any((t) => t['kind'] == 'table') ||
            rows(
              p!,
              'types',
            ).any((t) => ['rectangle', 'cercle', 'carré'].contains(t['shape'])))
          joiningSettings(),
        if (p!['lastFurnitureAdd'] is Map)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Card(
              child: ListTile(
                title: Text(
                  'Dernier ajout : ${p!['lastFurnitureAdd']['placed']} placé(s), ${p!['lastFurnitureAdd']['remaining']} non placé(s).',
                ),
                subtitle: const Text(
                  'Le mobilier non placé reste en stock. Aucun objet ajouté hors salle ou empilé.',
                ),
                trailing: TextButton(
                  onPressed: () => setState(() => page = 0),
                  child: const Text('Voir le plan'),
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final model in rows(p!, 'types'))
                stockCard(model, placed[model['id']] ?? 0),
            ],
          ),
        ),
      ],
    );
  }

  Widget attributions() {
    final assigned = tableAssignments(p!);
    final total = assigned.fold<int>(0, (s, t) => s + (t['occupied'] as int));
    final requested = workspaceStats(p!, assigned)['reserved'] as int;
    return Column(
      children: [
        heading(
          showsSeats && showsStands
              ? 'Attribution des places et des stands'
              : showsStands
              ? 'Attribution des stands'
              : 'Attribution des places',
          [
            if (rows(p!, 'groups').any((g) => !isStandBooking(g)))
              '$total / $requested personnes attribuées • effectifs par groupe, sans noms individuels.',
            if (rows(p!, 'groups').any(isStandBooking)) standSummaryLabel(p!),
          ].join(' · '),
          [
            OutlinedButton(
              onPressed: () => setState(() => page = 0),
              child: const Text('Voir sur le plan'),
            ),
            OutlinedButton(
              onPressed: () => setState(() => page = 2),
              child: const Text('Modifier les groupes'),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              if (assigned.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text(
                      'Ajoutez du mobilier au plan avant de placer les réservations.',
                    ),
                  ),
                ),
              ...assigned.map(
                (t) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t['label']} • ${t['occupied']} / ${t['capacity']} places',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if ((t['groups'] as List).isEmpty)
                          const Text('Aucun groupe attribué'),
                        ...rows(t, 'groups').map(
                          (g) => Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isStandBooking(g)
                                      ? '${g['name']} • ${g['standUnit'] == 'Mètres linéaires' ? '${g['requestedMetres']} m' : '${g['requestedTables'] ?? 1} tables'}'
                                      : '${g['name']} • ${g['count']} personnes',
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  final group = rows(
                                    p!,
                                    'groups',
                                  ).firstWhere((v) => v['id'] == g['id']);
                                  allocationEdit(group);
                                },
                                child: const Text('Modifier le placement'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (requested > total)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(
                      '${requested - total} personnes encore sans attribution. Ouvrir Réservations et Contrôles.',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String search = '';
  Widget reservations(List<String> preferenceChecks) => ListView(
    key: const ValueKey('reservations-list'),
    padding: EdgeInsets.zero,
    children: [
      if (freeSeating(p!))
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Placement libre : capacité vérifiée, sans attribution automatique. Les préférences de proximité sont conservées pour un futur placement attribué. Les places réservées manuellement restent occupées.',
          ),
        ),
      if (rows(p!, 'groups').any(isStandBooking))
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(standSummaryLabel(p!)),
        ),
      heading(
        'Réservations',
        'Une réservation par groupe. Les noms individuels sont facultatifs.',
        [
          if (mealsEnabled(p!))
            TextButton(
              onPressed: () async {
                final v = await ask(
                  'Repas personnalisé',
                  '',
                  label: 'Nom du repas',
                );
                if (v != null && !(p!['meals'] as List).contains(v)) {
                  change(() => (p!['meals'] as List).add(v));
                }
              },
              child: const Text('+ Repas'),
            ),
          FilledButton(
            onPressed: () => groupEdit(),
            child: const Text('+ Groupe'),
          ),
          PopupMenuButton<String>(
            tooltip: 'Autres actions de réservation',
            onSelected: (_) => resetReservations(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'clear',
                enabled: rows(p!, 'groups').isNotEmpty,
                child: const Text('Tout supprimer'),
              ),
            ],
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: csvImport,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Importer les réservations (CSV)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: csvExample,
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('CSV d’exemple'),
                    ),
                    FilledButton.icon(
                      onPressed:
                          eventReadOnly ||
                              rows(p!, 'groups').isEmpty ||
                              (freeSeating(p!) &&
                                  !rows(p!, 'groups').any(isStandBooking))
                          ? null
                          : assignGroups,
                      icon: const Icon(Icons.groups),
                      label: const Text('Attribuer automatiquement'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  rows(p!, 'groups').isNotEmpty &&
                          rows(p!, 'groups').every(isStandBooking)
                      ? '${standSummaryLabel(p!)} Préparer les tables de stand dans Plan de salle ; corriger chaque réservation avec Stand. Les attributions verrouillées restent conservées.'
                      : '${allocationSummary(p!)['assigned']} / ${allocationSummary(p!)['requested']} personnes attribuées. Pour modifier une attribution, ouvrez Placement sur la ligne du groupe. Les attributions verrouillées restent conservées.',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Rechercher un groupe, une personne ou un contact',
          ),
          onChanged: (v) => setState(() => search = v),
        ),
      ),
      reservationFilterBar(),
      const SizedBox(height: 12),
      ...rows(
        p!,
        'groups',
      ).where((g) => reservationMatchesFilter(p!, g, reservationFilter, search)).map((
        g,
      ) {
        final places = isStandBooking(g)
            ? standAllocationText(p!, g)
            : (g['alloc'] as List)
                  .map((a) {
                    final t = tables(p!).where((t) => t['id'] == a['table']);
                    return '${t.isEmpty ? 'Table absente' : t.first['label']} (${a['count']})';
                  })
                  .join(', ');
        return Card(
          margin: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  child: Text(isStandBooking(g) ? 'S' : '${g['count']}'),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g['name'],
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (places.isNotEmpty && !isStandBooking(g)) Text(places),
                      reservationBadges(g),
                      if ((g['childChairs'] as int? ?? 0) > 0)
                        Text('Chaises enfant : ${g['childChairs']}'),
                      if ((g['note'] ?? '').toString().isNotEmpty)
                        Text('Note : ${g['note']}'),
                      Builder(
                        builder: (_) {
                          final assigned = (g['alloc'] as List).fold<int>(
                            0,
                            (sum, a) => sum + (a['count'] as int),
                          );
                          final remaining = max(
                            0,
                            (g['count'] as int) - assigned,
                          );
                          return Text(
                            isStandBooking(g)
                                ? '${g['count']} personnes présentes (information) • ${standAllocationText(p!, g)}'
                                : g['waiting'] == true || freeSeating(p!)
                                ? "${g['count']} personnes"
                                : "${g['count']} personnes réservées • $assigned attribuées • $remaining à placer",
                            style: TextStyle(
                              color:
                                  remaining > 0 &&
                                      !isStandBooking(g) &&
                                      g['waiting'] != true &&
                                      !freeSeating(p!)
                                  ? Colors.deepOrange
                                  : null,
                            ),
                          );
                        },
                      ),
                      Text(
                        [
                          if (mealsEnabled(p!)) g['meal'],
                          reservationSpecialNeeds(g, includeChildren: false),
                          if (mealsEnabled(p!)) g['allergy'],
                        ].where((v) => v != null && v != '').join(' • '),
                      ),
                      if (reservationPreferences(p!, g).isNotEmpty)
                        Text(
                          reservationPreferences(p!, g).entries
                              .map((e) {
                                final other = rows(
                                  p!,
                                  'groups',
                                ).firstWhere((v) => v['id'] == e.key);
                                return '${e.value == 'near' ? 'Proche de' : 'Loin de'} ${other['name']}';
                              })
                              .join(' • '),
                        ),
                      if (g['waiting'] == true)
                        const Text(
                          'Liste d’attente — non attribuée automatiquement',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      if (similarReservations(p!, g).isNotEmpty)
                        Text(
                          'Nom ou contact similaire : ${similarReservations(p!, g).map((v) => v['name']).join(', ')}',
                        ),
                      ...reservationAllocationReasons(p!, g).map(
                        (reason) =>
                            Text(reason, style: const TextStyle(fontSize: 12)),
                      ),
                      if ((g['seats'] as List? ?? []).isNotEmpty)
                        Text(
                          '${(g['seats'] as List).length} places anonymes détaillées ; vérifier la liaison aux tables.',
                        ),
                      ...preferenceChecks
                          .where(
                            (message) =>
                                message.startsWith('${g['name']} / ') ||
                                message.contains(' / ${g['name']} :'),
                          )
                          .map(
                            (message) => Text(
                              message,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: Wrap(
                    children: [
                      TextButton(
                        onPressed: () => groupEdit(g),
                        child: const Text('Modifier'),
                      ),
                      TextButton(
                        onPressed: g['waiting'] == true
                            ? null
                            : () => allocationEdit(g),
                        child: Text(isStandBooking(g) ? 'Stand' : 'Placement'),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Actions de ${g['name']}',
                        onSelected: (action) async {
                          switch (action) {
                            case 'needs':
                              await anonymousSeats(g);
                            case 'near':
                              await proximityEdit(g);
                            case 'wait':
                              await waitingStatusEditor(g);
                            case 'swap':
                              await swapReservationsEditor(g);
                            case 'delete':
                              if (await confirm(
                                'Supprimer ${g['name']} ?',
                                '1 groupe, ${g['count']} personne(s). Besoins, repas et attributions de ce groupe supprimés ; salle et tables conservées.',
                              )) {
                                change(() => removeReservation(p!, g['id']));
                              }
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'needs',
                            child: Text('Préférences'),
                          ),
                          const PopupMenuItem(
                            value: 'near',
                            child: Text('Proximité'),
                          ),
                          PopupMenuItem(
                            value: 'wait',
                            child: Text(
                              g['waiting'] == true
                                  ? 'Confirmer la réservation'
                                  : 'Mettre en attente',
                            ),
                          ),
                          PopupMenuItem(
                            value: 'swap',
                            enabled: g['waiting'] != true,
                            child: const Text('Échanger…'),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Supprimer'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    ],
  );
  void locateFinding(PreparationFinding finding) {
    final project = p!;
    final items = rows(
      project,
      'items',
    ).where((i) => finding.itemIds.contains(i['id'])).toList();
    if (items.isEmpty) return;
    setState(() {
      page = 0;
      planFilter = 'Toutes les tables';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || p != project || page != 0) return;
      focusPlanItem(items.first);
      setState(() {
        selectOnlyPlanItem(items.first);
        for (final item in items.skip(1)) {
          selectedObjects.add(item['id']);
          if (isSeatingFurniture(item)) selectedTables.add(item['id']);
        }
      });
    });
  }

  Widget controls() {
    final findings = preparationFindings(p!);
    final active = [
      for (final advisory in [false, true])
        ...findings.where((f) => !f.ignored && f.canIgnore == advisory),
    ];
    final ignored = findings.where((f) => f.ignored).toList();
    return Column(
      children: [
        heading(
          'Contrôles de préparation',
          'Aide à la décision ; vérifier les conditions réelles et obligations applicables.',
          [],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const ExpansionTile(
                title: Text('Comment vérifier les passages et les accès ?'),
                children: [
                  Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Dans Salle et confort → Confort, réglez la largeur des allées. Double-cliquez sur une porte pour indiquer son sens d’ouverture ou cocher Accès PMR. Une ouverture vers l’intérieur réserve aussi le débattement du battant.\nDans Affichage, activez Dégagements des portes pour voir ces espaces. Vérifiez sur place le trajet complet de l’entrée à la place, les manœuvres et la place de l’accompagnant.',
                    ),
                  ),
                ],
              ),
              if (active.isEmpty)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(
                    ignored.isEmpty
                        ? 'Aucun conflit détecté par les contrôles disponibles. Vérification sur site nécessaire.'
                        : 'Aucun contrôle actif. Les remarques ignorées restent consultables ci-dessous. Vérification sur site nécessaire.',
                  ),
                ),
              ...active.map(
                (finding) => Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.warning_amber,
                      color: finding.canIgnore ? Colors.deepOrange : Colors.red,
                    ),
                    onTap: finding.itemIds.isEmpty
                        ? null
                        : () => locateFinding(finding),
                    title: Text(finding.title),
                    subtitle: finding.canIgnore
                        ? const Text(
                            'Superposition d’objets sans mobilier. Ignorer cette remarque ne change pas la disposition.',
                          )
                        : finding.itemIds.isNotEmpty
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (passageDetail(finding) case final detail?)
                                Text(detail),
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => locateFinding(finding),
                                    icon: const Icon(
                                      Icons.center_focus_strong,
                                      size: 17,
                                    ),
                                    label: const Text('Voir sur le plan'),
                                  ),
                                  if (!planReadOnly &&
                                      finding.repair != null &&
                                      (finding.repair == 'allocation' ||
                                          tables(p!).any(
                                            (t) =>
                                                finding.itemIds.contains(
                                                  t['id'],
                                                ) &&
                                                movableForRepair(p!, t),
                                          )))
                                    TextButton.icon(
                                      onPressed: () => offerRepair(finding),
                                      icon: const Icon(
                                        Icons.auto_fix_high,
                                        size: 17,
                                      ),
                                      label: const Text(
                                        'Proposer une correction',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          )
                        : null,
                    trailing: finding.canIgnore
                        ? TextButton(
                            key: ValueKey('ignore-check-${finding.ignoreKey}'),
                            onPressed: eventReadOnly
                                ? null
                                : () => change(
                                    () => setPreparationIgnored(
                                      p!,
                                      finding.ignoreKey!,
                                      true,
                                    ),
                                  ),
                            child: const Text('Ignorer'),
                          )
                        : null,
                  ),
                ),
              ),
              if (ignored.isNotEmpty)
                ExpansionTile(
                  title: Text('Remarques ignorées (${ignored.length})'),
                  children: [
                    for (final finding in ignored)
                      ListTile(
                        leading: const Icon(Icons.visibility_off_outlined),
                        title: Text(finding.title),
                        trailing: TextButton(
                          onPressed: eventReadOnly
                              ? null
                              : () => change(
                                  () => setPreparationIgnored(
                                    p!,
                                    finding.ignoreKey!,
                                    false,
                                  ),
                                ),
                          child: const Text('Rétablir'),
                        ),
                      ),
                  ],
                ),
              if (preparationNotes(p!).isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Informations de préparation',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
                ...preparationNotes(p!).map(
                  (note) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(note),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String eventDescription(Json event) =>
      eventActivities(event).map(activityLabel).join(' · ');

  Widget events() => Column(
    children: [
      heading(
        'Événements et salles',
        'Enregistrement automatique sur ce PC. Utilisez « Sauvegarder une copie » pour conserver un fichier indépendant.',
        [
          TextButton(
            onPressed: () => fileAction('Exporter projet'),
            child: const Text('Sauvegarder une copie'),
          ),
          FilledButton(
            onPressed: createEvent,
            child: const Text('+ Événement'),
          ),
        ],
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ...projects.map(
              (v) => Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: RoomPreview.event(
                    key: ValueKey('event-preview-${v['id']}'),
                    event: v,
                    activity: eventDescription(v),
                    details: (arrangement) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          selected: v['id'] == p!['id'],
                          leading: Icon(
                            eventIcon(v),
                            semanticLabel: eventIconName(v),
                          ),
                          title: Text(v['name']),
                          subtitle: Text(
                            "${eventDescription(v)} · ${v['room']['name']} · ${rows(v, 'groups').length} groupe${rows(v, 'groups').length == 1 ? '' : 's'}\n$arrangement",
                          ),
                          onTap: () => setState(() {
                            p = v;
                            selected = null;
                            selectedObjects.clear();
                            selectedTables.clear();
                            undo.clear();
                            redo.clear();
                            transform.value = Matrix4.identity();
                          }),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Wrap(
                            children: [
                              TextButton(
                                onPressed:
                                    v['eventLocked'] == true ||
                                        v['planLocked'] == true
                                    ? null
                                    : () => comfortEdit(v),
                                child: const Text('Confort'),
                              ),
                              TextButton(
                                onPressed: v['eventLocked'] == true
                                    ? null
                                    : () => eventProperties(v),
                                child: const Text('Propriétés'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final name = await ask(
                                    'Dupliquer la configuration',
                                    '${v['name']} • copie',
                                  );
                                  if (name == null) return;
                                  final copy = clone(v);
                                  copy['eventLocked'] = false;
                                  copy['id'] = uid();
                                  copy['name'] = name;
                                  copy['groups'] = <Json>[];
                                  copy['history'] = <Json>[];
                                  await saveSnapshot(clone(copy));
                                  setState(() {
                                    projects.add(copy);
                                    p = copy;
                                    selected = null;
                                    undo.clear();
                                    redo.clear();
                                  });
                                },
                                child: const Text(
                                  'Dupliquer sans réservations',
                                ),
                              ),
                              if (v['eventLocked'] == true)
                                TextButton.icon(
                                  key: ValueKey('unlock-event-${v['id']}'),
                                  onPressed: () => toggleEventLock(v),
                                  icon: const Icon(Icons.lock_open),
                                  label: const Text(
                                    'Déverrouiller pour modifier ou supprimer',
                                  ),
                                ),
                              Tooltip(
                                message: v['eventLocked'] == true
                                    ? 'Événement verrouillé : déverrouiller pour le supprimer.'
                                    : 'Supprimer cet événement, même s’il est le dernier.',
                                child: TextButton.icon(
                                  onPressed: v['eventLocked'] == true
                                      ? null
                                      : () async {
                                          if (!await confirm(
                                            'Supprimer ${v['name']} ?',
                                            "${eventDescription(v)} · ${v['room']['name']}\nL’événement et ses variantes locales seront retirés. Une copie de secours du plan actif et des réservations sera conservée dans Fichiers → Récupérer une version précédente.",
                                            preview: RoomPreview.event(
                                              event: v,
                                              activity: eventDescription(v),
                                            ),
                                          )) {
                                            return;
                                          }
                                          await pending;
                                          await widget.store.delete(v['id']);
                                          await load();
                                        },
                                  icon: const Icon(Icons.delete_outline),
                                  label: const Text('Supprimer'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Divider(),
            Text(
              'Salle active : ${p!['room']['name']}',
              style: const TextStyle(fontSize: 18),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: roomEdit,
                  child: const Text('Modifier la salle'),
                ),
                OutlinedButton(
                  onPressed: saveCurrentRoom,
                  child: const Text('Mémoriser cette salle'),
                ),
                OutlinedButton(
                  onPressed: newRoom,
                  child: const Text('+ Salle'),
                ),
              ],
            ),
            ...rows(p!, 'rooms').map(
              (r) => ListTile(
                title: Text('${r['name']} • ${r['width']} × ${r['height']} m'),
                trailing: TextButton(
                  onPressed: () => change(() {
                    final prev = clone(p!['room']);
                    p!['room'] = clone(r);
                    rows(p!, 'rooms').remove(r);
                    rows(p!, 'rooms').add(prev);
                  }),
                  child: const Text('Utiliser les dimensions'),
                ),
              ),
            ),
            const Divider(),
            Text(
              'Historique : ${(p!['history'] as List).length} instantanés avant modification de salle.',
            ),
            ...rows(p!, 'history').reversed
                .take(10)
                .map(
                  (h) => ListTile(
                    title: Text(h['date']),
                    subtitle: Text(h['room']['name']),
                    trailing: TextButton(
                      onPressed: () async {
                        if (await confirm(
                          'Restaurer la configuration ?',
                          'Salle, mobilier et plan restaurés. Les attributions personnes seront effacées pour éviter des liens invalides.',
                        )) {
                          change(() {
                            p!['room'] = clone(h['room']);
                            p!['items'] = (h['items'] as List)
                                .map((i) => clone(i))
                                .toList();
                            p!['types'] = (h['types'] as List)
                                .map((i) => clone(i))
                                .toList();
                            p!['joining'] = h['joining'] ?? 'Aucun';
                            for (final g in rows(p!, 'groups')) {
                              g['alloc'] = <Json>[];
                              g['reserved'] = '';
                            }
                          });
                        }
                      },
                      child: const Text('Restaurer'),
                    ),
                  ),
                ),
            const Divider(),
            SelectableText(
              'Données : ${widget.store.directory}\nLes données des événements restent sur cet ordinateur. La vérification des versions contacte GitHub sans transmettre vos événements. Aucun compte requis. La conservation des exports relève de votre organisation. Définir une durée appropriée selon votre contexte.',
            ),
          ],
        ),
      ),
    ],
  );
}

class GridPainter extends CustomPainter {
  final double scale;
  final List<Point<double>> polygon;
  final bool dark;
  GridPainter(this.scale, this.polygon, {this.dark = false});
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? const Color(0xff1c2623) : Colors.white,
    );
    final line = Paint()
      ..color = dark ? const Color(0xff34493f) : const Color(0xffe5ebe7)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += scale) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y <= size.height; y += scale) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = dark ? const Color(0xff91ad9e) : const Color(0xff536a61)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (polygon.isNotEmpty) {
      final contour = Path()
        ..moveTo(polygon.first.x * scale, polygon.first.y * scale);
      for (final pt in polygon.skip(1)) {
        contour.lineTo(pt.x * scale, pt.y * scale);
      }
      contour.close();
      final outside = Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        contour,
      );
      canvas.drawPath(
        outside,
        Paint()
          ..color = dark ? const Color(0xff101613) : const Color(0xffbdc8c1),
      );
      canvas.drawPath(
        contour,
        Paint()
          ..color = dark ? const Color(0xff91ad9e) : const Color(0xff536a61)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(GridPainter old) =>
      old.scale != scale || old.polygon.toString() != polygon.toString();
}

class MagneticGuidePainter extends CustomPainter {
  final List<SnapGuide> guides;
  final double scale;
  MagneticGuidePainter(this.guides, this.scale);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xff2196f3)
      ..strokeWidth = 2;
    for (final guide in guides) {
      canvas.drawLine(
        Offset(guide.start.x, guide.start.y) * scale,
        Offset(guide.end.x, guide.end.y) * scale,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(MagneticGuidePainter oldDelegate) => true;
}

class DistancePainter extends CustomPainter {
  final Offset? start, end;
  final double scale;
  DistancePainter(this.start, this.end, this.scale);
  @override
  void paint(Canvas canvas, Size size) {
    if (start == null) return;
    final paint = Paint()
      ..color = const Color(0xff1565c0)
      ..strokeWidth = 2;
    canvas.drawCircle(start! * scale, 5, paint);
    if (end == null) return;
    canvas.drawCircle(end! * scale, 5, paint);
    canvas.drawLine(start! * scale, end! * scale, paint);
    final text = TextPainter(
      text: TextSpan(
        text: '${(end! - start!).distance.toStringAsFixed(2)} m',
        style: const TextStyle(
          color: Color(0xff123c38),
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final center = (start! + end!) * scale / 2;
    final rect = Rect.fromCenter(
      center: center,
      width: text.width + 12,
      height: text.height + 8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = Colors.white,
    );
    text.paint(canvas, rect.topLeft + const Offset(6, 4));
  }

  @override
  bool shouldRepaint(DistancePainter oldDelegate) => true;
}

class ItemPainter extends CustomPainter {
  final Json item;
  final bool selected;
  final bool conflict;
  final int occupied, capacity;
  ItemPainter(
    this.item,
    this.selected, {
    this.conflict = false,
    this.occupied = 0,
    this.capacity = 0,
  });
  @override
  void paint(Canvas c, Size s) {
    final style = planFill(item);
    if (style == 'Invisible' && !selected) {
      return;
    }
    final color = item['unplacedByArrangement'] == true && conflict
        ? const Color(0xffffcccc)
        : switch (item['kind']) {
            'table' || 'chair' || 'bench' || 'pmr' =>
              occupied == 0
                  ? const Color(0xffd7ddda)
                  : occupied < capacity
                  ? const Color(0xffffd9ad)
                  : const Color(0xffa9d8bf),
            'zone' || 'obstacle' => Color(planStyleColor(item)),
            'entry' => const Color(0xffd3c3ed),
            'exit' => const Color(0xfff6dc96),
            'door' => const Color(0xfff6c4aa),
            _ => const Color(0xffc6ceca),
          };

    final fill = Paint()
      ..color = ['Contour seul', 'Invisible'].contains(style)
          ? Colors.transparent
          : color;
    final border = Paint()
      ..color = conflict
          ? Colors.red
          : selected
          ? const Color(0xff1565c0)
          : style == 'Contour seul'
          ? Color(planOutlineColor(color.toARGB32()))
          : const Color(0xff527567)
      ..style = PaintingStyle.stroke
      ..strokeWidth = conflict || selected ? 3 : 1.5;
    if (item['shape'] == 'cercle') {
      c.drawOval(Offset.zero & s, fill);
      c.drawOval(Offset.zero & s, border);
    } else if (item['shape'] == 'triangle') {
      final path = Path()
        ..moveTo(s.width / 2, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close();
      c.drawPath(path, fill);
      c.drawPath(path, border);
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(3)),
        fill,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(3)),
        border,
      );
    }
    if (style == 'Hachures' || style == 'Hachures croisées') {
      c.save();
      final path = Path();
      if (item['shape'] == 'cercle') {
        path.addOval(Offset.zero & s);
      } else if (item['shape'] == 'triangle') {
        path.moveTo(s.width / 2, 0);
        path.lineTo(s.width, s.height);
        path.lineTo(0, s.height);
        path.close();
      } else {
        path.addRect(Offset.zero & s);
      }
      c.clipPath(path);
      final hatch = Paint()
        ..color = const Color(0xff527567).withValues(alpha: .6)
        ..strokeWidth = 1;
      for (var x = -s.height; x < s.width + s.height; x += 9) {
        c.drawLine(Offset(x, 0), Offset(x + s.height, s.height), hatch);
        if (style == 'Hachures croisées') {
          c.drawLine(Offset(x, 0), Offset(x - s.height, s.height), hatch);
        }
      }
      c.restore();
    }
    if (selected && conflict) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & s).inflate(4),
          const Radius.circular(6),
        ),
        Paint()
          ..color = const Color(0xff1565c0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(ItemPainter old) => true;
}

class PlaceLabelsPainter extends CustomPainter {
  final Json table;
  final List<String?> labels;
  final Set<String> blocked;
  final double scale;
  final bool visible;
  PlaceLabelsPainter(
    this.table,
    this.labels,
    this.blocked,
    this.scale,
    this.visible,
  );
  @override
  void paint(Canvas canvas, Size size) {
    if (!visible || labels.isEmpty) return;
    final positions = placeLabelPositions(
      table,
      labels.length,
      blocked,
    ).map((point) => Offset(point.x * scale, point.y * scale)).toList();
    for (var i = 0; i < positions.length; i++) {
      final text = TextPainter(
        text: TextSpan(
          text: labels[i] ?? 'Libre',
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: scale * .095,
            color: const Color(0xff123c38),
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: scale * .5);
      final rect = Rect.fromCenter(
        center: positions[i],
        width: scale * .52,
        height: max(scale * .20, text.height + scale * .04),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(scale * .03)),
        Paint()
          ..color = labels[i] == null
              ? const Color(0xfff1f3f2)
              : const Color(0xffe1efe7),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(scale * .03)),
        Paint()
          ..color = const Color(0xff527567)
          ..style = PaintingStyle.stroke
          ..strokeWidth = scale * .008,
      );
      text.paint(
        canvas,
        Offset(
          positions[i].dx - text.width / 2,
          positions[i].dy - text.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(PlaceLabelsPainter old) => true;
}
