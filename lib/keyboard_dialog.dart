import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The dialog constrains this viewport to the available height on small screens.
/// Keep scrolling inside the content and the navigation actions outside.
const wizardPageHeight = 510.0;
const eventWizardWidth = 580.0;

/// Keep the action row visible and make long forms discoverable on desktop.
class WizardScroll extends StatefulWidget {
  const WizardScroll({super.key, required this.child});
  final Widget child;

  @override
  State<WizardScroll> createState() => _WizardScrollState();
}

class _WizardScrollState extends State<WizardScroll> {
  final controller = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: controller,
    thumbVisibility: true,
    child: SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.only(right: 14),
      child: widget.child,
    ),
  );
}

// Keep both dialogs the same size even when the heading wraps.
Widget eventWizardTitle(String label) => SizedBox(
  width: eventWizardWidth,
  child: Stack(
    alignment: Alignment.centerLeft,
    children: [
      const ExcludeSemantics(
        child: Opacity(
          opacity: 0,
          child: Text('Créer un événement — étape 0 sur 0'),
        ),
      ),
      Text(label),
    ],
  ),
);
ButtonStyle wizardNextStyle(BuildContext context) {
  final measure = TextPainter(
    text: TextSpan(
      text: 'Définir la salle',
      style: Theme.of(context).textTheme.labelLarge,
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = (measure.width.ceilToDouble() + 32).clamp(152.0, 270.0);
  measure.dispose();
  return FilledButton.styleFrom(
    minimumSize: Size(width, 40),
    padding: const EdgeInsets.symmetric(horizontal: 14),
  );
}

/// Dialog keyboard actions use the same callbacks and validation as its buttons.
class KeyboardDialog extends StatelessWidget {
  const KeyboardDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.contentPadding,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 40,
      vertical: 24,
    ),
    this.scrollable = false,
    this.actionsAlignment,
  });
  final Widget? title, content;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? contentPadding;
  final EdgeInsets? insetPadding;
  final bool scrollable;
  final MainAxisAlignment? actionsAlignment;
  AlertDialog get dialog => AlertDialog(
    title: title,
    content: content,
    actions: actions,
    contentPadding: contentPadding,
    insetPadding: insetPadding,
    scrollable: scrollable,
    actionsAlignment: actionsAlignment,
  );

  @override
  Widget build(BuildContext context) {
    VoidCallback? submit;
    for (final action in actions ?? <Widget>[]) {
      if (action is FilledButton) submit = action.onPressed;
      if (action is ElevatedButton) submit = action.onPressed;
    }
    if (submit == null && actions?.length == 1) {
      final action = actions!.single;
      if (action is TextButton) submit = action.onPressed;
    }
    return FocusTraversalGroup(
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent ||
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isAltPressed ||
              HardwareKeyboard.instance.isMetaPressed ||
              HardwareKeyboard.instance.isShiftPressed) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.escape &&
              actions?.isNotEmpty == true) {
            Navigator.of(context).maybePop();
            return KeyEventResult.handled;
          }
          if (submit != null &&
              [
                LogicalKeyboardKey.enter,
                LogicalKeyboardKey.numpadEnter,
              ].contains(event.logicalKey)) {
            var interactive = false;
            FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
              element,
            ) {
              if (element.widget is ButtonStyleButton ||
                  element.widget is DropdownButton) {
                interactive = true;
              }
              return !interactive;
            });
            if (interactive) return KeyEventResult.ignored;
            submit();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: dialog,
      ),
    );
  }
}
