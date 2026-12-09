import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';
import '../ui/links.dart';
import 'app_update.dart';

/// A small card under the top bar when a newer AskMedi is out. "Update" opens the APK in the
/// browser, which downloads it; Android then installs it over this one, keeping the sign-in.
class UpdateNotice extends StatelessWidget {
  const UpdateNotice({super.key, required this.updates});
  final UpdateChecker updates;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final offer = updates.offer;
        if (offer == null) return const SizedBox.shrink();
        final text = Theme.of(context).textTheme;
        return Semantics(
          liveRegion: true,
          container: true,
          child: Glass(
            strong: true,
            radius: Radii.control + 4,
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(
              children: [
                const Icon(Icons.system_update_outlined, size: 22, color: Palette.signal),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'AskMedi ${offer.version} is ready',
                        style: text.labelLarge?.copyWith(color: Palette.fg),
                      ),
                      if (offer.notes.isNotEmpty)
                        Text(
                          offer.notes,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall,
                        ),
                    ],
                  ),
                ),
                TextButton(onPressed: () => openWebLink(offer.url), child: const Text('Update')),
                IconButton(
                  tooltip: 'Not now',
                  onPressed: updates.dismiss,
                  icon: const Icon(Icons.close_rounded, size: 20, color: Palette.muted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
