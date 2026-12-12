import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'dictation_controller.dart';
import 'dictation_state.dart';

String megabytes(int bytes) => '${(bytes / 1000000).round()} MB';

/// Asks before the one-time model download, then shows its progress. It closes by itself when
/// recording starts or the download fails; "Not now" and a swipe down both decline.
Future<void> showVoiceConsent(BuildContext context, DictationController controller) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Palette.scrim,
    isScrollControlled: true,
    builder: (context) => _ConsentSheet(controller: controller),
  );
  controller.declineDownload();
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({required this.controller});
  final DictationController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        // Recording started or the download failed: this sheet has done its job.
        if (state is! NeedsModel && state is! Downloading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
        }
        final downloading = state is Downloading;
        return PopScope(
          canPop: !downloading,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Glass(
                strong: true,
                radius: 28,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.mic_none_rounded, color: Palette.signal),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              'Type with your voice',
                              style: TextStyle(
                                color: Palette.fg,
                                fontSize: TypeScale.lead,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Speech is turned into text on this phone. Your voice never leaves it. '
                      'This needs a one-time ${megabytes(controller.store.downloadBytes)} download, '
                      'so Wi-Fi is best. You can remove it later in Settings.',
                      style: const TextStyle(color: Palette.muted, fontSize: TypeScale.body, height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    if (state is Downloading) ...[
                      Semantics(
                        liveRegion: true,
                        label: 'Downloading, ${(state.progress * 100).round()} percent',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: state.progress == 0 ? null : state.progress,
                            minHeight: 8,
                            color: Palette.signal,
                            backgroundColor: Palette.glassFillStrong,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Downloading ${(state.progress * 100).round()}%',
                        style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small),
                      ),
                    ] else ...[
                      PrimaryButton(
                        label: 'Download',
                        icon: Icons.download_rounded,
                        onTap: controller.acceptDownload,
                      ),
                      const SizedBox(height: 10),
                      SecondaryButton(label: 'Not now', onTap: () => Navigator.of(context).maybePop()),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
