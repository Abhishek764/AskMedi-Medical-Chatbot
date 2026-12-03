import 'package:material_ui/material_ui.dart';

import 'auth/session.dart';
import 'chat/chat_controller.dart';
import 'pages/auth_page.dart';
import 'pages/chat_page.dart';
import 'pages/consent_page.dart';
import 'theme/theme.dart';
import 'ui/backdrop.dart';
import 'ui/mark.dart';

class AskMediApp extends StatelessWidget {
  const AskMediApp({super.key, required this.session, required this.chat});

  final Session session;
  final ChatController chat;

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
            SessionState.signedOut => AuthPage(session: session),
            SessionState.signedIn when session.user?.consentRequired ?? false =>
              ConsentPage(session: session),
            SessionState.signedIn => ChatPage(session: session, chat: chat),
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
