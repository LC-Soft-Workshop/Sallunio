part of 'main.dart';

// Each worker owns a disposable copy. No database or widget crosses this boundary.
void _placementWorker((SendPort, String, Json, Json) args) {
  final (port, task, p, argsMap) = args;
  final clock = Stopwatch()..start();
  placementProgress = (label, n, total) {
    if (n == 0 || clock.elapsedMilliseconds >= 75) {
      clock.reset();
      port.send((label, n, total));
    }
  };
  try {
    final Json result;
    switch (task) {
      case 'compare':
        result = compareFurnitureDrafts(p, argsMap);
      case 'repair':
        result =
            proposeCorrection(
              p,
              (argsMap['ids'] as List).cast<String>(),
              argsMap['repair'],
            ) ??
            <String, dynamic>{};
      case 'allocate':
        allocate(p);
        result = p;
      case 'add':
        final counts = addFurniture(
          p,
          rows(argsMap, 'types'),
          all: argsMap['all'],
          requestedCount: argsMap['count'],
          layoutDestination: argsMap['destination'],
          preferredCenter: argsMap['preferredCenter'] as Point<double>?,
        );
        result = {
          'items': rows(p, 'items').skip(argsMap['initial'] as int).toList(),
          'placed': counts.placed,
          'remaining': counts.remaining,
        };
      case 'goals':
        result = planGoals(p, rows(argsMap, 'requests'));
      case 'trial':
        result = simulateTables(
          p,
          argsMap['length'],
          argsMap['width'],
          argsMap['seats'],
          argsMap['goal'],
          available: argsMap['stock'],
        );
      case 'proposal':
        final draft = buildFurnitureDraft(
          p,
          Map<String, int>.from(argsMap['counts']),
        );
        result = draft['preparationSkipArrangement'] == true
            ? draft
            : arrangeProject(draft);
      case 'arrange':
        result = arrangeProject(p);
      default:
        throw StateError('Opération inconnue');
    }
    Isolate.exit(port, result);
  } catch (e) {
    port.send(e is FormatException ? e.message : e.toString());
  }
}

Future<Json?> _placementDialog(
  BuildContext context,
  String title,
  String task,
  Json project, {
  Json? args,
  Future<Json> Function(Json)? runner,
}) async {
  final port = ReceivePort();
  final done = Completer<Json?>();
  Isolate? worker;
  void cancel() {
    if (!done.isCompleted) done.complete(null);
    worker?.kill(priority: Isolate.immediate);
  }

  final status = ValueNotifier<(String, int, int)>(('', 0, 0));
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: KeyboardDialog(
        title: Text(title),
        content: SizedBox(
          width: 360,
          child: ValueListenableBuilder<(String, int, int)>(
            valueListenable: status,
            builder: (_, state, child) {
              final (label, n, total) = state;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (total == 0) const CircularProgressIndicator(),
                  if (total > 0) Text('$label · $n / $total'),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: total > 0
                        ? (n / total).clamp(0, 1).toDouble()
                        : null,
                  ),
                ],
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: cancel, child: const Text('Annuler'))],
      ),
    ),
  );
  unawaited(
    Navigator.of(context).push(route).then((_) {
      if (!done.isCompleted) cancel();
    }),
  );
  void fail(Object e) {
    if (!done.isCompleted) done.completeError(e);
  }

  port.listen((event) {
    if (done.isCompleted) return;
    if (event is (String, int, int)) {
      status.value = event;
    } else if (event is Json) {
      done.complete(event);
    } else {
      fail(FormatException(event is String ? event : 'Calcul interrompu.'));
    }
  });
  if (runner != null) {
    Future.sync(() => runner(project)).then((value) {
      if (!done.isCompleted) done.complete(value);
    }, onError: fail);
  } else {
    Isolate.spawn(
      _placementWorker,
      (port.sendPort, task, project, args ?? <String, dynamic>{}),
      onError: port.sendPort,
      onExit: port.sendPort,
    ).then((isolate) {
      worker = isolate;
      if (done.isCompleted) isolate.kill(priority: Isolate.immediate);
    }, onError: fail);
  }
  try {
    return await done.future;
  } finally {
    port.close();
    if (route.isActive) route.navigator?.removeRoute(route);
    unawaited(route.completed.then((_) => status.dispose()));
  }
}
