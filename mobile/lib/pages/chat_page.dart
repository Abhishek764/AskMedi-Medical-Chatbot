import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../chat/chat_controller.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import '../ui/mark.dart';
import '../update/app_update.dart';
import '../update/update_notice.dart';
import '../widgets/composer.dart';
import '../widgets/turn_view.dart';
import 'history_page.dart';
import 'transitions.dart';

/// Home: the open conversation, under a floating top bar and above a floating composer.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.session, required this.chat, this.updates});
  final Session session;
  final ChatController chat;
  final UpdateChecker? updates;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _composer = GlobalKey<ComposerState>();

  ChatController get chat => widget.chat;

  Future<void> _openHistory() async {
    final picked = await Navigator.of(context)
        .push<String>(slideFromLeft(HistoryPage(session: widget.session, chat: chat)));
    if (picked != null && picked != chat.conversationId) await chat.open(picked);
  }

  void _newChat() {
    chat.newChat();
    _composer.currentState?.focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: LiquidBackdrop(
        child: ListenableBuilder(
          listenable: chat,
          builder: (context, _) {
            const topBar = 64.0;
            // The empty screen's composer is taller: it carries the "Cited answers" row.
            final composerSpace = chat.isEmpty ? 140.0 : 96.0;
            return Stack(
              children: [
                Positioned.fill(
                  child: _Body(
                    chat: chat,
                    top: pad.top + topBar + 8,
                    bottom: composerSpace + pad.bottom,
                    onAsk: (q) => chat.send(q),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: pad.top + topBar * 0.6,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Palette.night, Palette.night, Palette.nightClear],
                          stops: [0, 0.55, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                // The same fade at the bottom, so text never shows below the composer.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: pad.bottom + 48,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Palette.night, Palette.night, Palette.nightClear],
                          stops: [0, 0.5, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: pad.top + 8,
                  child: _TopBar(
                    title: chat.isEmpty ? 'AskMedi' : chat.title,
                    onHistory: _openHistory,
                    onNew: chat.isEmpty ? null : _newChat,
                  ),
                ),
                if (widget.updates case final updates?)
                  Positioned(
                    left: 12,
                    right: 12,
                    top: pad.top + 72,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: UpdateNotice(updates: updates),
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12 + pad.bottom,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Composer(
                        key: _composer,
                        big: chat.isEmpty,
                        busy: chat.busy,
                        onSend: chat.send,
                        onStop: chat.stop,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onHistory, required this.onNew});
  final String title;
  final VoidCallback onHistory;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    return Glass(
      strong: true,
      radius: Radii.pill,
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          Tooltip(
            message: 'Your chats',
            child: Pressable(
              radius: Radii.pill,
              label: 'Your chats',
              onTap: onHistory,
              child: const SizedBox.square(dimension: 44, child: Icon(Icons.menu_rounded, color: Palette.fg)),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Palette.fg,
                  fontSize: TypeScale.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: 'New chat',
            child: Pressable(
              radius: Radii.pill,
              label: 'New chat',
              onTap: onNew,
              child: const SizedBox.square(
                dimension: 44,
                child: Icon(Icons.edit_square, size: 20, color: Palette.fg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.chat, required this.top, required this.bottom, required this.onAsk});
  final ChatController chat;
  final double top;
  final double bottom;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    if (chat.loading) {
      return _Loading(top: top);
    }
    final failedId = chat.conversationId;
    if (chat.loadError != null && failedId != null) {
      return _Problem(message: chat.loadError!, onRetry: () => chat.open(failedId), onNew: chat.newChat);
    }
    if (chat.turns.isEmpty) {
      return _Empty(top: top, bottom: bottom, onAsk: onAsk);
    }
    final turns = chat.turns;
    // Reversed list: newest at the bottom, and the view stays pinned there as answers stream.
    return ListView.separated(
      reverse: true,
      // Padding is visual even when reversed: room for the top bar above, the composer below.
      padding: EdgeInsets.fromLTRB(14, top, 14, bottom + 8),
      itemCount: turns.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, i) {
        final turn = turns[turns.length - 1 - i];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: TurnView(
              key: ValueKey(turn.key),
              turn: turn,
              isLast: i == 0,
              busy: chat.busy,
              onTriage: chat.answerTriage,
              onRate: chat.rate,
            ),
          ),
        );
      },
    );
  }
}

const _starters = [
  ('Dengue symptoms', Icons.monitor_heart_outlined, 'What are the symptoms of dengue?'),
  ('Headache medicine', Icons.medication_outlined, 'What can I take for a headache?'),
  ('Metformin side effects', Icons.science_outlined, 'What are the common side effects of metformin?'),
  ('Vitamin D evidence', Icons.menu_book_outlined, 'Is there evidence that vitamin D supplements help?'),
];

/// The first screen, laid out like the web: the mark, one centred greeting, a line on what
/// AskMedi does, and example questions as pills. The big composer waits at the bottom.
class _Empty extends StatelessWidget {
  const _Empty({required this.top, required this.bottom, required this.onAsk});
  final double top;
  final double bottom;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, top, 20, bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: (box.maxHeight - top - bottom).clamp(0, double.infinity)),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Mark(size: 48),
                  const SizedBox(height: 20),
                  Text(
                    'How can I help with your health today?',
                    textAlign: TextAlign.center,
                    style: text.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Ask about a condition, a symptom or a medicine. Every answer cites its sources.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(color: Palette.muted),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (label, icon, q) in _starters)
                        Pressable(
                          radius: Radii.pill,
                          label: q,
                          onTap: () => onAsk(q),
                          child: Glass(
                            radius: Radii.pill,
                            padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon, size: 18, color: Palette.signal),
                                const SizedBox(width: 8),
                                Text(label, style: text.labelMedium?.copyWith(color: Palette.fg)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.top});
  final double top;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading conversation',
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, top + 12, 14, 0),
        child: const Column(
          children: [
            Align(alignment: Alignment.centerRight, child: Skeleton(width: 180, height: 44, radius: 22)),
            SizedBox(height: 14),
            Align(alignment: Alignment.centerLeft, child: Skeleton(width: 300, height: 120, radius: 22)),
            SizedBox(height: 14),
            Align(alignment: Alignment.centerRight, child: Skeleton(width: 140, height: 44, radius: 22)),
          ],
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.message, required this.onRetry, required this.onNew});
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Glass(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('This chat did not open', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(message, style: const TextStyle(color: Palette.muted)),
              const SizedBox(height: 18),
              PrimaryButton(label: 'Try again', onTap: onRetry),
              TextButton(onPressed: onNew, child: const Text('Start a new chat')),
            ],
          ),
        ),
      ),
    );
  }
}
