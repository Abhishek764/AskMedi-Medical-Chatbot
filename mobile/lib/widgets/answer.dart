import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../chat/turns.dart';
import '../theme/tokens.dart';
import '../ui/glass.dart';
import '../ui/links.dart';

/// The signature: answer text where every citation is a small tappable chip that opens its source.
class CitedText extends StatelessWidget {
  const CitedText({super.key, required this.text, required this.citations, this.style});

  final String text;
  final List<Citation> citations;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? const TextStyle(fontSize: TypeScale.body, color: Palette.fg, height: 1.55);
    final byNumber = {for (final c in citations) c.position: c};
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final part in splitCitations(tidyLists(text)))
            if (part is int)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: CitationChip(number: part, citation: byNumber[part]),
                ),
              )
            else
              TextSpan(text: part as String),
        ],
      ),
    );
  }
}

class CitationChip extends StatelessWidget {
  const CitationChip({super.key, required this.number, this.citation});
  final int number;
  final Citation? citation;

  @override
  Widget build(BuildContext context) {
    final c = citation;
    return Pressable(
      radius: 7,
      label: c == null ? 'Source $number' : 'Source $number: ${c.title}',
      onTap: c == null ? null : () => showSource(context, c),
      child: Container(
        // Inline chips stay compact so lines keep their rhythm; the source list below the
        // answer carries the full 44px targets.
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Container(
          constraints: const BoxConstraints(minWidth: 22),
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: Palette.signal.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: Palette.signal.withValues(alpha: 0.35)),
          ),
          child: Text(
            '$number',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Palette.signal,
              fontSize: TypeScale.caption,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
              height: 1.25,
            ),
          ),
        ),
      ),
    );
  }
}

String sourceName(String source) => switch (source) {
  'medlineplus' => 'MedlinePlus',
  'openfda' || 'openfda-otc' => 'US FDA drug label',
  'pmc' => 'PubMed Central review',
  _ => source.isEmpty ? 'Source' : source,
};

/// A glass sheet with one source: what it is, where in it, and a link to read it.
Future<void> showSource(BuildContext context, Citation c) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Palette.scrim,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Glass(
          strong: true,
          dense: true,
          radius: 28,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Palette.glassEdge,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  CitationChip(number: c.position),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      sourceName(c.source),
                      style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(c.title, style: Theme.of(context).textTheme.titleLarge),
              if (c.section != null && c.section!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Section: ${c.section}',
                  style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small),
                ),
              ],
              const SizedBox(height: 22),
              if (isWebLink(c.url))
                PrimaryButton(
                  label: 'Read the source',
                  icon: Icons.open_in_new,
                  onTap: () => openWebLink(c.url),
                )
              else
                const Text(
                  'This source has no public link.',
                  style: TextStyle(color: Palette.faint, fontSize: TypeScale.small),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The numbered list of sources under a finished answer.
class SourceList extends StatelessWidget {
  const SourceList({super.key, required this.citations});
  final List<Citation> citations;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          citations.length == 1 ? '1 source' : '${citations.length} sources',
          style: const TextStyle(
            color: Palette.muted,
            fontSize: TypeScale.small,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        for (final c in citations)
          Pressable(
            radius: Radii.chip,
            label: 'Source ${c.position}: ${c.title}',
            onTap: () => showSource(context, c),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    ExcludeSemantics(child: CitationChip(number: c.position, citation: c)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      sourceName(c.source),
                      style: const TextStyle(color: Palette.faint, fontSize: TypeScale.caption),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
