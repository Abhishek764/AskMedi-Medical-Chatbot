import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// True when the user asked the OS for less motion. Every animation checks this.
bool calm(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Duration motion(BuildContext context, Duration d) => calm(context) ? Duration.zero : d;

/// Saturation boost applied to what is behind the glass, so colours stay vivid through the blur
/// instead of turning grey. That is most of what makes glass read as "liquid".
const _saturate = ui.ColorFilter.matrix(<double>[
  1.45, -0.35, -0.1, 0, 0, //
  -0.15, 1.25, -0.1, 0, 0, //
  -0.15, -0.35, 1.5, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// A pane of liquid glass: blurred, saturated backdrop, a tinted fill, a bright rim on the
/// lit edge, a specular sheen across the top and a darker lip along the bottom.
///
/// [blur] is for chrome that content scrolls under (bars, composer, sheets). Panels inside a
/// scrolling list pass `blur: false`: the backdrop behind them is a soft gradient anyway,
/// and skipping the filter keeps long chats smooth.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = Radii.panel,
    this.padding = EdgeInsets.zero,
    this.blur = true,
    this.strong = false,
    this.dense = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final bool strong;

  /// For panels that float over busy content (side panels, sheets): a night underlay keeps
  /// bright colours behind from smearing through the blur.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    Widget body = CustomPaint(
      painter: GlassPainter(radius: radius, strong: strong),
      child: Padding(padding: padding, child: child),
    );
    if (dense) {
      body = DecoratedBox(
        decoration: BoxDecoration(color: Palette.nightRaised.withValues(alpha: 0.72)),
        child: body,
      );
    }
    if (blur) {
      // Grouped: under a BackdropGroup (the chat screen) every pane reuses one snapshot of
      // what is behind; elsewhere it is an ordinary backdrop filter.
      body = BackdropFilter.grouped(
        filter: ui.ImageFilter.compose(
          outer: _saturate,
          inner: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24, tileMode: TileMode.mirror),
        ),
        child: body,
      );
    }
    return ClipRRect(borderRadius: shape, child: body);
  }
}

class GlassPainter extends CustomPainter {
  const GlassPainter({required this.radius, this.strong = false});

  final double radius;
  final bool strong;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    // Body tint, brighter toward the lit top-left corner.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: strong
              ? const [Palette.glassFillStrong, Palette.glassFill]
              : [Palette.glassFill, Palette.glassFill.withValues(alpha: 0.03)],
        ).createShader(rect),
    );

    // Specular sheen across the upper half.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Palette.glassSpecular.withValues(alpha: strong ? 0.16 : 0.10), Colors.transparent],
        ).createShader(rect),
    );

    // Darker lip along the bottom: glass is thicker where light leaves it.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment(0, 0.35),
          colors: [Palette.glassShade, Colors.transparent],
        ).createShader(rect),
    );

    // Rim: bright on the lit edge, fading round to a faint cream on the far edge.
    canvas.drawRRect(
      rrect.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Palette.glassSpecular,
            Palette.glassEdge.withValues(alpha: 0.06),
            Palette.glassEdge,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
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
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call()),
        },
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

/// The one primary button style: a solid signal-yellow pill.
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
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(Radii.pill),
          boxShadow: [BoxShadow(color: bg.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: busy
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontSize: TypeScale.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The quieter button: glass with cream text, for actions that are not the screen's main one.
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
          blur: false,
          strong: true,
          radius: Radii.pill,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 20, color: Palette.fg), const SizedBox(width: 8)],
                Text(
                  label,
                  style: const TextStyle(color: Palette.fg, fontSize: TypeScale.body, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round glass button for chrome actions (new chat, back, close).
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
