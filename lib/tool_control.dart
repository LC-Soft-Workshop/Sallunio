part of 'main.dart';

// Hover and menu feedback stay local so moving the pointer never rebuilds the plan.
class _ToolControl extends StatefulWidget {
  const _ToolControl({
    super.key,
    required this.icon,
    required this.builder,
    this.label,
    this.active = false,
    this.enabled = true,
  });
  final IconData icon;
  final String? label;
  final bool active, enabled;
  final Widget Function(Widget face, ValueChanged<bool> menuOpen) builder;
  @override
  State<_ToolControl> createState() => _ToolControlState();
}

class _ToolControlState extends State<_ToolControl> {
  bool hover = false, pressed = false, open = false;
  void menuOpen(bool value) {
    if (mounted && open != value) setState(() => open = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.enabled;
    final selected = enabled && (widget.active || open || pressed);
    final hot = enabled && hover;
    // Use the same soft tint as the tonal buttons in the plan header.
    final bg = selected || hot
        ? Color.lerp(
            colors.surface,
            colors.secondaryContainer,
            selected ? (hot ? 1.0 : .85) : .45,
          )!
        : enabled
        ? colors.surface
        : colors.surfaceContainerLow;
    final fg = selected || hot
        ? colors.onSecondaryContainer
        : enabled
        ? colors.onSurface
        : colors.onSurface.withValues(alpha: .35);
    final face = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          width: selected ? 1.5 : 1,
          color: selected || hot
              ? Color.lerp(
                  colors.outlineVariant,
                  colors.secondary,
                  selected ? (hot ? .56 : .40) : .22,
                )!
              : enabled
              ? colors.outlineVariant
              : colors.outlineVariant.withValues(alpha: .42),
        ),
      ),
      child: Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.label != null) const SizedBox(width: 8),
            Icon(widget.icon, size: 21, color: fg),
            if (widget.label != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label!,
                  style: TextStyle(color: fg, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: SizedBox(
        width: widget.label == null ? 38 : 174,
        height: 38,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => hover = true),
          onExit: (_) => setState(() {
            hover = false;
            pressed = false;
          }),
          child: Listener(
            onPointerDown: enabled
                ? (e) {
                    if (e.buttons == kPrimaryMouseButton) {
                      setState(() => pressed = true);
                    }
                  }
                : null,
            onPointerCancel: (_) {
              if (pressed) setState(() => pressed = false);
            },
            onPointerUp: (_) {
              if (pressed) setState(() => pressed = false);
            },
            child: widget.builder(face, menuOpen),
          ),
        ),
      ),
    );
  }
}
