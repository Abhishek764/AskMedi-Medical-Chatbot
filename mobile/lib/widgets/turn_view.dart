import 'package:material_ui/material_ui.dart';

import '../chat/turns.dart';
import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'answer.dart';
import 'medicine.dart';
import 'safety.dart';

/// One bubble. User turns are solid signal-yellow; assistant turns are glass.
class TurnView extends StatelessWidget {
  const TurnView({
    super.key,
    required this.turn,
    required this.isLast,
    required this.busy,
    required this.onTriage,
    required this.onRate,
  });

  final Turn turn;
  final bool isLast;
  final bool busy;
  final void Function(int step, List<String> choices, List<String> labels) onTriage;
  final void Function(Turn turn, int rating) onRate;

  @override
  Widget build(BuildContext context) {
    if (turn.isUser) return _UserBubble(text: turn.text);

    final t = turn;
    final children = <Widget>[];

    if (t.crisis != null) {
      return CrisisCard(data: t.crisis!);
    }
    if (t.emergency != null) {
      return EmergencyCard(data: t.emergency!);
    }

    if (t.streaming && t.text.isEmpty) {
      children.add(_Stage(label: t.stage ?? 'Thinking'));
    } else if (t.triage != null && t.status == 'triage') {
      children.add(
        TriageCard(
          key: ValueKey('triage-${t.key}-${t.triage!.step}'),
          q: t.triage!,
          active: isLast && !busy,
          answered: !isLast,
          onAnswer: onTriage,
        ),
      );
    } else if (t.text.isNotEmpty && t.medicines == null) {
      children.add(_Body(turn: t));
    }

    if (t.medicines != null) {
      children.add(MedicineCards(data: t.medicines!, citations: t.citations));
    }

    if (t.streaming && t.text.isNotEmpty) {
      children.add(_Stage(label: t.stage ?? 'Writing'));
    }

    for (final b in t.banners) {
      children.add(SafetyBanner(banner: b));
    }

    if (!t.streaming && t.citations.isNotEmpty) {
      children.add(SourceList(citations: t.citations));
    }

    if (t.status == 'aborted') {
      children.add(
        const Text(
          'Stopped.',
          style: TextStyle(color: Palette.faint, fontSize: TypeScale.small),
        ),
      );
    }

    final showFooter = !t.streaming && t.messageId != null && (t.status == 'complete');
    if (showFooter) {
      children.add(_Footer(turn: t, onRate: onRate));
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Glass(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: Palette.signal,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(22),
              bottomLeft: Radius.circular(22),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(
            text,
            style: const TextStyle(color: Palette.onSignal, fontSize: TypeScale.body, height: 1.45),
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.turn});
  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final t = turn;
    if (t.status == 'refused') {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Icon(Icons.info_outline, size: 20, color: Palette.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t.text,
              style: const TextStyle(color: Palette.muted, fontSize: TypeScale.body, height: 1.5),
            ),
          ),
        ],
      );
    }
    if (t.status == 'error') {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Icon(Icons.error_outline, size: 20, color: Palette.danger),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t.text,
              style: const TextStyle(color: Palette.fg, fontSize: TypeScale.body, height: 1.5),
            ),
          ),
        ],
      );
    }
    return CitedText(text: t.text, citations: t.citations);
  }
}

class _Stage extends StatelessWidget {
  const _Stage({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: label,
      child: Row(
        children: [
          const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.turn, required this.onRate});
  final Turn turn;
  final void Function(Turn turn, int rating) onRate;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            turn.disclaimer ?? 'General information, not medical advice.',
            style: const TextStyle(color: Palette.faint, fontSize: TypeScale.caption, height: 1.4),
          ),
        ),
        _Thumb(
          icon: turn.rating == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
          label: 'Helpful',
          on: turn.rating == 1,
          onTap: () => onRate(turn, 1),
        ),
        _Thumb(
          icon: turn.rating == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
          label: 'Not helpful',
          on: turn.rating == -1,
          onTap: () => onRate(turn, -1),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Pressable(
        radius: Radii.pill,
        label: label,
        selected: on,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Icon(icon, size: 18, color: on ? Palette.signal : Palette.faint),
        ),
      ),
    );
  }
}
