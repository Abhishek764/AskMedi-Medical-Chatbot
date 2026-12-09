import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../chat/turns.dart' as t;
import '../theme/tokens.dart';
import '../ui/glass.dart';
import '../ui/links.dart';

/// Shown instead of an answer when someone may be at risk. Copy is fixed server-side.
class CrisisCard extends StatelessWidget {
  const CrisisCard({super.key, required this.data});
  final CrisisPayload data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Palette.signal, borderRadius: BorderRadius.circular(Radii.panel)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'You don’t have to go through this alone',
              style: TextStyle(
                fontFamily: Faces.display,
                fontWeight: FontWeight.w700,
                fontSize: TypeScale.lead,
                color: Palette.onSignal,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              data.message,
              style: const TextStyle(color: Palette.onSignal, fontSize: TypeScale.small, height: 1.5),
            ),
            const SizedBox(height: 12),
            for (final h in data.helplines) ...[
              _CallButton(phone: h.phone, dark: true),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
                child: Text(
                  h.note.isEmpty ? h.name : '${h.name}. ${h.note}',
                  style: const TextStyle(color: Palette.onSignal, fontSize: TypeScale.small),
                ),
              ),
            ],
            if (isWebLink(data.directory))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: Palette.onSignal, padding: EdgeInsets.zero),
                  onPressed: () => openWebLink(data.directory),
                  child: const Text('Find a helpline in another country'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class EmergencyCard extends StatelessWidget {
  const EmergencyCard({super.key, required this.data});
  final EmergencyPayload data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Palette.danger, borderRadius: BorderRadius.circular(Radii.panel)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'This may be a medical emergency',
              style: TextStyle(
                fontFamily: Faces.display,
                fontWeight: FontWeight.w700,
                fontSize: TypeScale.lead,
                color: Palette.onDanger,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              data.message,
              style: const TextStyle(color: Palette.onDanger, fontSize: TypeScale.small, height: 1.5),
            ),
            const SizedBox(height: 14),
            _CallButton(phone: data.number, dark: true, onDanger: true),
          ],
        ),
      ),
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({required this.phone, this.dark = false, this.onDanger = false});
  final String phone;
  final bool dark;
  final bool onDanger;

  @override
  Widget build(BuildContext context) {
    final bg = onDanger ? Palette.onDanger : Palette.onSignal;
    final fg = onDanger ? Palette.danger : Palette.signal;
    return Pressable(
      radius: Radii.pill,
      label: 'Call $phone',
      onTap: () => dial(phone),
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call, size: 18, color: fg),
            const SizedBox(width: 8),
            Text(
              'Call $phone',
              style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: TypeScale.body),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small reminder attached to an ordinary answer on a sensitive topic.
class SafetyBanner extends StatelessWidget {
  const SafetyBanner({super.key, required this.banner});
  final t.Banner banner;

  @override
  Widget build(BuildContext context) {
    final crisis = banner.kind == 'crisis';
    final phone = banner.phone;
    return Pressable(
      radius: Radii.chip,
      label: phone == null ? null : 'Call $phone',
      onTap: phone == null ? null : () => dial(phone),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Palette.glassFillStrong,
          borderRadius: BorderRadius.circular(Radii.chip),
        ),
        child: Row(
          children: [
            Icon(crisis ? Icons.favorite_border : Icons.emergency_outlined, size: 18, color: Palette.signal),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                crisis
                    ? 'If you are struggling, free, confidential help is available.'
                    : 'If symptoms are sudden or severe, call emergency services.',
                style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small),
              ),
            ),
            if (phone != null) ...[
              const SizedBox(width: 8),
              Text(
                phone,
                style: const TextStyle(
                  color: Palette.signal,
                  fontWeight: FontWeight.w700,
                  fontSize: TypeScale.small,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
