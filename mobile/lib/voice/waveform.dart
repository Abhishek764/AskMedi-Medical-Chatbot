import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'level_ring.dart';

/// How often the recorder reports a level. One bar per report.
const levelStep = Duration(milliseconds: 50);

const _barWidth = 3.0;
const _gap = 3.0;
const _minBar = 3.0;

/// Live scrolling bars of the voice, newest on the right. A ticker repaints the painter, so
/// 20 readings a second never rebuild a widget. With [flat] the bars ease down to a quiet line.
/// Reduced motion gets a plain level meter instead of moving bars.
class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.levels, this.flat = false});
  final LevelRing levels;
  final bool flat;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with TickerProviderStateMixin {
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  late final AnimationController _ease;

  @override
  void initState() {
    super.initState();
    _ease = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    _ticker = createTicker((_) => _frame.value++)..start();
  }

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    if (widget.flat == old.flat) return;
    if (calm(context)) {
      _ease.value = widget.flat ? 1 : 0;
    } else {
      widget.flat ? _ease.forward() : _ease.reverse();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ease.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meter = calm(context);
    return Semantics(
      label: widget.flat ? null : 'Recording, your voice level',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size.fromHeight(40),
            painter: meter
                ? _MeterPainter(widget.levels, widget.flat, Listenable.merge([_frame, _ease]))
                : _BarsPainter(widget.levels, _ease, Listenable.merge([_frame, _ease])),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.levels, this.ease, Listenable repaint) : super(repaint: repaint);
  final LevelRing levels;
  final Animation<double> ease;

  @override
  void paint(Canvas canvas, Size size) {
    const slot = _barWidth + _gap;
    final shift = (1 - levels.phase(levelStep)) * slot;
    final count = (size.width / slot).ceil() + 1;
    final flat = ease.value;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final right = size.width - i * slot + shift;
      final left = right - _barWidth;
      if (right < 0 || left > size.width) continue;
      final h = lerpDouble(_minBar + levels.fromNewest(i) * (size.height - _minBar), _minBar, flat)!;
      final fade = (1 - i / count).clamp(0.25, 1.0);
      paint.color = Palette.signal.withValues(alpha: fade * (1 - 0.7 * flat));
      canvas.drawRRect(
        RRect.fromLTRBR(left, (size.height - h) / 2, right, (size.height + h) / 2, const Radius.circular(_barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.levels != levels;
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.levels, this.flat, Listenable repaint) : super(repaint: repaint);
  final LevelRing levels;
  final bool flat;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final track = RRect.fromLTRBR(0, y - 4, size.width, y + 4, const Radius.circular(4));
    canvas.drawRRect(track, Paint()..color = Palette.glassFillStrong);
    final w = flat ? 0.0 : size.width * levels.last;
    if (w > 0) {
      canvas.drawRRect(
        RRect.fromLTRBR(0, y - 4, w < 8 ? 8 : w, y + 4, const Radius.circular(4)),
        Paint()..color = Palette.signal,
      );
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.levels != levels || old.flat != flat;
}
