import 'package:material_ui/material_ui.dart';

import 'auth/session.dart';
import 'chat/chat_controller.dart';
import 'pages/auth_page.dart';
import 'pages/chat_page.dart';
import 'pages/consent_page.dart';
import 'theme/theme.dart';
import 'ui/backdrop.dart';
import 'ui/mark.dart';
import 'update/app_update.dart';

class AskMediApp extends StatelessWidget {
  const AskMediApp({super.key, required this.session, required this.chat, this.updates});

  final Session session;
  final ChatController chat;

  /// Offers a newer release on the chat screen. Null in tests and F-Droid builds.
  final UpdateChecker? updates;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AskMedi',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final Widget screen = switch (session.state) {
            SessionState.booting => const _Boot(),
            SessionState.unreachable => _Waking(onRetry: session.boot),
            SessionState.signedOut => AuthPage(session: session),
            SessionState.signedIn when session.user?.consentRequired ?? false => ConsentPage(
              session: session,
            ),
            SessionState.signedIn => ChatPage(session: session, chat: chat, updates: updates),
          };
          // Cross-fade between signed-out and signed-in so the switch never jumps.
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: KeyedSubtree(key: ValueKey(screen.runtimeType), child: screen),
          );
        },
      ),
    );
  }
}

class _Boot extends StatelessWidget {
  const _Boot();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidBackdrop(
        child: Center(
          child: Semantics(label: 'AskMedi is starting', child: const Mark(size: 64)),
        ),
      ),
    );
  }
}

/// The server is asleep or the phone is offline. The user stays signed in; this just waits.
class _Waking extends StatelessWidget {
  const _Waking({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: LiquidBackdrop(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Mark(size: 64),
                const SizedBox(height: 24),
                Text('Waking the server up', style: text.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  "AskMedi runs on a free server that sleeps when idle. It can take up to a minute. "
                  "You're still signed in.",
                  style: text.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(onPressed: onRetry, child: const Text('Try again')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
