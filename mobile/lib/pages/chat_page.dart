import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../chat/chat_controller.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import '../ui/mark.dart';
import '../widgets/composer.dart';
import '../widgets/turn_view.dart';
import 'history_page.dart';
import 'transitions.dart';

/// Home: the open conversation, under a glass top bar and above a floating glass composer.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.session, required this.chat});
  final Session session;
  final ChatController chat;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _composer = GlobalKey<ComposerState>();
  // Kept for the page's life: a new key on every chat update would repaint the whole page.
  final _backdropKey = BackdropKey();

  ChatController get chat => widget.chat;

  Future<void> _openHistory() async {
    final picked = await Navigator.of(context).push<String>(
      slideFromLeft(HistoryPage(session: widget.session, chat: chat)),
    );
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
            const composerSpace = 96.0;
            // One snapshot of the backdrop, shared by the top bar and composer. Scoped to this
            // page so sheets opened over it still blur the chrome beneath them.
            return BackdropGroup(
              backdropKey: _backdropKey,
              child: Stack(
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
                  // The same fade at the bottom, so text never shows below the composer. Both fades come
                  // before the glass: the shared backdrop snapshot is taken at the first pane.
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
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12 + pad.bottom,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Composer(
                          key: _composer,
                          busy: chat.busy,
                          onSend: chat.send,
                          onStop: chat.stop,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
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
              child: const SizedBox.square(
                dimension: 44,
                child: Icon(Icons.menu_rounded, color: Palette.fg),
              ),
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
      return _Problem(
        message: chat.loadError!,
        onRetry: () => chat.open(failedId),
        onNew: chat.newChat,
      );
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
  ('Condition', Icons.monitor_heart_outlined, 'What are the symptoms of dengue?'),
  ('Medicine check', Icons.medication_outlined, 'What can I take for a headache?'),
  ('Side effects', Icons.science_outlined, 'What are the common side effects of metformin?'),
  ('Evidence', Icons.menu_book_outlined, 'Is there evidence that vitamin D supplements help?'),
];

class _Empty extends StatelessWidget {
  const _Empty({required this.top, required this.bottom, required this.onAsk});
  final double top;
  final double bottom;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, top + 24, 20, bottom + 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Mark(size: 52),
              const SizedBox(height: 24),
              Text('What would you like to know?', style: text.headlineMedium),
              const SizedBox(height: 10),
              Text(
                'Ask about a condition, a symptom or a medicine. Every answer cites its sources.',
                style: text.bodyLarge?.copyWith(color: Palette.muted),
              ),
              const SizedBox(height: 28),
              for (final (kind, icon, q) in _starters) ...[
                Pressable(
                  radius: Radii.control + 4,
                  label: q,
                  onTap: () => onAsk(q),
                  child: Glass(
                    blur: false,
                    radius: Radii.control + 4,
                    padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                    child: Row(
                      children: [
                        Icon(icon, size: 22, color: Palette.signal),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(kind, style: text.labelSmall),
                              const SizedBox(height: 2),
                              Text(q, style: text.bodyLarge),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_rounded, size: 20, color: Palette.faint),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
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
          // Not grouped: it sits over the soft backdrop only, so blur would add nothing.
          blur: false,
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
