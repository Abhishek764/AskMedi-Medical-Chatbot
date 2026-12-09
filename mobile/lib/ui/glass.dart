import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// True when the user asked the OS for less motion. Every animation checks this.
bool calm(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Duration motion(BuildContext context, Duration d) => calm(context) ? Duration.zero : d;

/// A panel: white on the grey ground, a hairline edge, and for floating chrome ([strong]) one
/// soft shadow. Flat on purpose: no backdrop blur, which re-renders what is behind on every
/// frame, so long chats scroll smoothly on low-end phones and use little GPU memory.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = Radii.panel,
    this.padding = EdgeInsets.zero,
    this.strong = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Floating chrome (top bar, composer, sheets): lifted with a soft shadow.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.glassFill,
        borderRadius: shape,
        border: Border.all(color: Palette.glassEdge),
        boxShadow: strong
            ? const [BoxShadow(color: Palette.shadow, blurRadius: 16, offset: Offset(0, 4))]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The same flat panel as a painter, for places that draw it under other content (the
/// sliding thumb of a segmented control).
class GlassPainter extends CustomPainter {
  const GlassPainter({required this.radius, this.strong = false});

  final double radius;
  final bool strong;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = Palette.glassFill);
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Palette.glassEdge,
    );
  }

  @override
  bool shouldRepaint(GlassPainter old) => old.radius != radius || old.strong != strong;
}

/// Base for every tappable thing: press scale, hover tint, an instant focus ring for keyboards
/// and switch access, and button semantics for screen readers.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = Radii.control,
    this.label,
    this.selected,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final String? label;
  final bool? selected;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final ring = _focused
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: Palette.signal, width: 2),
          )
        : null;
    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.label,
      container: true, // each control is its own node, never merged into the card around it
      // With a label, the visible text inside would be read a second time.
      excludeSemantics: widget.label != null,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          child: AnimatedScale(
            scale: _pressed ? 0.97 : 1,
            duration: motion(context, Motion.micro),
            curve: Curves.easeOut,
            child: AnimatedOpacity(
              opacity: _enabled ? 1 : 0.45,
              duration: motion(context, Motion.micro),
              child: Container(foregroundDecoration: ring, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one primary button style: a solid green pill.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
    this.icon,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final IconData? icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final bg = danger ? Palette.danger : Palette.signal;
    final fg = danger ? Palette.onDanger : Palette.onSignal;
    return Pressable(
      onTap: busy ? null : onTap,
      radius: Radii.pill,
      label: label,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
        child: busy
            ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
                  Text(
                    label,
                    style: TextStyle(color: fg, fontSize: TypeScale.body, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The quieter button: a white panel with ink text, for actions that are not the screen's main one.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      radius: Radii.pill,
      label: label,
      child: SizedBox(
        height: 52,
        child: Glass(
          radius: Radii.pill,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 20, color: Palette.fg), const SizedBox(width: 8)],
                Text(
                  label,
                  style: const TextStyle(
                    color: Palette.fg,
                    fontSize: TypeScale.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round panel button for chrome actions (new chat, back, close).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Pressable(
        onTap: onTap,
        radius: Radii.pill,
        label: label,
        child: SizedBox.square(
          dimension: size,
          child: Glass(
            radius: Radii.pill,
            child: Center(child: Icon(icon, size: 20, color: Palette.fg)),
          ),
        ),
      ),
    );
  }
}

/// A gently pulsing placeholder in the shape of what is loading.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8});
  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _c.stop();
      _c.value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Palette.glassFillStrong,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}
