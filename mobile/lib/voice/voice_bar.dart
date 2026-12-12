import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'dictation_controller.dart';
import 'dictation_state.dart';
import 'waveform.dart';

/// What the composer shows instead of its text field while you speak and while the words are
/// being written: cancel, the live waveform, a timer, done. Buttons are 48 dp.
class VoiceBar extends StatelessWidget {
  const VoiceBar({super.key, required this.controller});
  final DictationController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final recording = state is Recording;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          recording
              ? _VoiceButton(
                  icon: Icons.close_rounded,
                  label: 'Cancel recording',
                  onTap: controller.cancel,
                )
              : const SizedBox(width: 48),
          const SizedBox(width: 10),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Waveform(levels: controller.levels, flat: !recording),
                if (!recording) const _Transcribing(),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            child: recording ? _Elapsed(since: state.startedAt) : null,
          ),
          recording
              ? _VoiceButton(
                  icon: Icons.check_rounded,
                  label: 'Done, write it out',
                  filled: true,
                  onTap: controller.finish,
                )
              : const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _VoiceButton extends StatelessWidget {
  const _VoiceButton({required this.icon, required this.label, required this.onTap, this.filled = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Pressable(
        radius: Radii.pill,
        label: label,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? Palette.signal : Palette.glassFillStrong,
          ),
          child: Icon(icon, size: 22, color: filled ? Palette.onSignal : Palette.fg),
        ),
      ),
    );
  }
}

/// mm:ss since the recording began.
class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.since});
  final DateTime since;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = DateTime.now().difference(widget.since).inSeconds;
    final text = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    return ExcludeSemantics(
      child: Text(
        text,
        textAlign: TextAlign.end,
        style: const TextStyle(
          color: Palette.muted,
          fontSize: TypeScale.small,
          fontWeight: FontWeight.w500,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// "Transcribing…" with a light sweep across it. Reduced motion: plain text.
class _Transcribing extends StatefulWidget {
  const _Transcribing();

  @override
  State<_Transcribing> createState() => _TranscribingState();
}

class _TranscribingState extends State<_Transcribing> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (calm(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: TypeScale.body, fontWeight: FontWeight.w600, color: Palette.fg);
    return Semantics(
      liveRegion: true,
      label: 'Transcribing',
      child: ExcludeSemantics(
        child: calm(context)
            ? const Text('Transcribing…', style: style)
            : AnimatedBuilder(
                animation: _sweep,
                builder: (context, child) => ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (rect) => LinearGradient(
                    colors: const [Palette.faint, Palette.fg, Palette.faint],
                    stops: [
                      (_sweep.value - 0.25).clamp(0.0, 1.0),
                      _sweep.value,
                      (_sweep.value + 0.25).clamp(0.0, 1.0),
                    ],
                  ).createShader(rect),
                  child: child,
                ),
                child: const Text('Transcribing…', style: style),
              ),
      ),
    );
  }
}
