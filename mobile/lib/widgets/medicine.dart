import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'answer.dart';

/// One medicine-check question. Single-choice options send on tap; multi-choice uses Continue.
class TriageCard extends StatefulWidget {
  const TriageCard({
    super.key,
    required this.q,
    required this.active,
    required this.onAnswer,
    this.answered = false,
  });

  final TriageQuestion q;
  final bool active;
  /// A later turn exists: the choice is already shown in the user's bubble, so the options hide.
  final bool answered;
  final void Function(int step, List<String> choices, List<String> labels) onAnswer;

  @override
  State<TriageCard> createState() => _TriageCardState();
}

class _TriageCardState extends State<TriageCard> {
  final _picked = <String>[];

  String _label(String id) =>
      widget.q.options.firstWhere((o) => o.id == id, orElse: () => TriageOption(id, id)).label;

  void _tap(String id) {
    final q = widget.q;
    if (!q.multi) {
      widget.onAnswer(q.step, [id], [_label(id)]);
      return;
    }
    setState(() {
      if (id == 'none') {
        final had = _picked.contains('none');
        _picked.clear();
        if (!had) _picked.add('none');
      } else {
        _picked.remove('none');
        _picked.contains(id) ? _picked.remove(id) : _picked.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (q.intro != null) ...[
          Text(q.intro!, style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small, height: 1.45)),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Text(
              'Question ${q.step} of ${q.total}',
              style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Container(
                  height: 4,
                  color: Palette.glassFillStrong,
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: q.step / q.total),
                    duration: motion(context, const Duration(milliseconds: 500)),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => Transform.scale(
                      scaleX: v,
                      alignment: Alignment.centerLeft,
                      child: Container(color: Palette.signal),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          q.question,
          style: const TextStyle(color: Palette.fg, fontSize: TypeScale.lead, fontWeight: FontWeight.w600, height: 1.35),
        ),
        if (q.error != null) ...[
          const SizedBox(height: 8),
          Text(q.error!, style: const TextStyle(color: Palette.danger, fontSize: TypeScale.small)),
        ],
        if (!widget.answered) const SizedBox(height: 12),
        for (final o in widget.answered ? const <TriageOption>[] : q.options) ...[
          _Option(
            label: o.label,
            multi: q.multi,
            on: _picked.contains(o.id),
            onTap: widget.active ? () => _tap(o.id) : null,
          ),
          const SizedBox(height: 8),
        ],
        if (q.multi && widget.active) ...[
          const SizedBox(height: 4),
          PrimaryButton(
            label: 'Continue',
            onTap: _picked.isEmpty
                ? null
                : () => widget.onAnswer(q.step, List.of(_picked), _picked.map(_label).toList()),
          ),
        ],
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.label, required this.multi, required this.on, required this.onTap});
  final String label;
  final bool multi;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      label: label,
      selected: multi ? on : null,
      child: AnimatedContainer(
        duration: motion(context, Motion.micro),
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: on ? Palette.signal.withValues(alpha: 0.12) : Palette.glassFill,
          borderRadius: BorderRadius.circular(Radii.control),
          border: Border.all(color: on ? Palette.signal.withValues(alpha: 0.6) : Palette.line),
        ),
        child: Row(
          children: [
            if (multi) ...[
              Icon(
                on ? Icons.check_box : Icons.check_box_outline_blank,
                size: 20,
                color: on ? Palette.signal : Palette.faint,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(label, style: const TextStyle(color: Palette.fg, fontSize: TypeScale.body)),
            ),
            if (!multi) const Icon(Icons.chevron_right, size: 20, color: Palette.faint),
          ],
        ),
      ),
    );
  }
}

const _fieldTitles = {
  'uses': 'Uses',
  'do_not_use': 'Do not use',
  'ask_doctor': 'Ask a doctor before use',
  'ask_pharmacist': 'Ask a doctor or pharmacist before use',
  'stop_use': 'Stop use and ask a doctor',
  'pregnancy': 'Pregnancy or breast-feeding',
};

/// Non-prescription options for the symptom, each copied from its FDA Drug Facts label.
class MedicineCards extends StatelessWidget {
  const MedicineCards({super.key, required this.data, required this.citations});
  final MedicinesPayload data;
  final List<Citation> citations;

  @override
  Widget build(BuildContext context) {
    final byNumber = {for (final c in citations) c.position: c};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Non-prescription options for ${data.symptom}',
          style: const TextStyle(color: Palette.fg, fontSize: TypeScale.lead, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        for (final m in data.items) ...[
          _MedicineCard(m: m, citation: byNumber[m.citation]),
          const SizedBox(height: 10),
        ],
        if (data.excluded.isNotEmpty) ...[
          for (final (name, reason) in data.excluded)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                TextSpan(
                  style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small, height: 1.45),
                  children: [
                    TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(text: ' is not shown because $reason.'),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
        ],
        if (data.checkInteractions) ...[
          const _Note(
            icon: Icons.medication_outlined,
            text:
                'You take other regular medicines: ask a pharmacist to check for interactions before taking any of these.',
          ),
          const SizedBox(height: 10),
        ],
        if (data.seeDoctorIf.isNotEmpty)
          Text.rich(
            TextSpan(
              style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small, height: 1.5),
              children: [
                const TextSpan(text: 'See a doctor if: ', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: data.seeDoctorIf),
              ],
            ),
          ),
      ],
    );
  }
}

class _MedicineCard extends StatefulWidget {
  const _MedicineCard({required this.m, this.citation});
  final MedicineCard m;
  final Citation? citation;

  @override
  State<_MedicineCard> createState() => _MedicineCardState();
}

class _MedicineCardState extends State<_MedicineCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final warnings = [
      for (final e in _fieldTitles.entries)
        if (m.fields[e.key] != null) (e.value, m.fields[e.key]!),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Palette.glassFill,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: Palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  m.name,
                  style: const TextStyle(color: Palette.signal, fontSize: TypeScale.body, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 6),
              CitationChip(number: m.citation, citation: widget.citation),
            ],
          ),
          if (m.fields['active_ingredient'] != null)
            Text(
              m.fields['active_ingredient']!,
              style: const TextStyle(color: Palette.faint, fontSize: TypeScale.caption),
            ),
          if (m.fields['directions'] != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Palette.signal.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(Radii.chip),
                border: Border.all(color: Palette.signal.withValues(alpha: 0.22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Directions from the label',
                    style: TextStyle(color: Palette.muted, fontSize: TypeScale.small, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    m.fields['directions']!,
                    style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 4),
            Pressable(
              radius: Radii.chip,
              label: _open ? 'Hide warnings and uses' : 'Show warnings and uses',
              onTap: () => setState(() => _open = !_open),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const Text(
                      'Warnings and uses',
                      style: TextStyle(color: Palette.signal, fontSize: TypeScale.small, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: motion(context, Motion.short),
                      child: const Icon(Icons.expand_more, size: 20, color: Palette.signal),
                    ),
                  ],
                ),
              ),
            ),
            if (_open)
              for (final (title, body) in warnings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(color: Palette.muted, fontSize: TypeScale.caption, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(body, style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small, height: 1.5)),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Palette.glassFillStrong,
        borderRadius: BorderRadius.circular(Radii.chip),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Palette.signal),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small, height: 1.45))),
        ],
      ),
    );
  }
}
