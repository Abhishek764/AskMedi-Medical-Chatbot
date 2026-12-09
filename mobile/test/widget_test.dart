import 'package:askmedi/api/client.dart';
import 'package:askmedi/app.dart';
import 'package:askmedi/auth/session.dart';
import 'package:askmedi/chat/chat_controller.dart';
import 'package:askmedi/pages/history_page.dart';
import 'package:askmedi/ui/glass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

/// App wired to a fake server that knows no one: every request fails as signed out.
Widget _app(Session session) => AskMediApp(session: session, chat: ChatController(session.api));

ApiClient _offlineApi() => ApiClient(
  base: 'https://api.test',
  store: MemoryTokenStore(),
  httpClient: MockClient((_) async => http.Response('{}', 401)),
);

void main() {
  testWidgets('signed out: shows sign in, validates, switches to create account', (tester) async {
    final session = Session(_offlineApi());
    await session.boot();
    await tester.pumpWidget(_app(session));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Sign in'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Enter your email address.'), findsOneWidget);

    await tester.tap(find.text('Create account').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('I am 18 or older.'), findsOneWidget);
  });

  testWidgets('server asleep at launch: waits with a retry, never shows the sign-in form', (tester) async {
    var up = false;
    final store = MemoryTokenStore()..value = 'R1';
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async {
        if (!up) return http.Response('waking', 503);
        if (req.url.path == '/v1/auth/refresh') {
          return http.Response(
            '{"access_token":"A","refresh_token":"R2","token_type":"bearer","expires_in":900}',
            200,
          );
        }
        if (req.url.path == '/v1/users/me') {
          return http.Response(
            '{"id":"u1","email":"a@b.co","role":"public","email_verified":true,"consent_required":false,"created_at":"2026-12-03T00:00:00Z"}',
            200,
          );
        }
        return http.Response('[]', 200);
      }),
    );
    final session = Session(api);
    await session.boot();
    await tester.pumpWidget(AskMediApp(session: session, chat: ChatController(api)));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Waking the server up'), findsOneWidget);
    expect(store.value, 'R1');

    up = true;
    await tester.tap(find.text('Try again'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('How can I help with your health today?'), findsOneWidget);
  });

  testWidgets('signed in: empty chat shows the starters', (tester) async {
    final store = MemoryTokenStore()..value = 'R1';
    final api = ApiClient(
      base: 'https://api.test',
      store: store,
      httpClient: MockClient((req) async {
        if (req.url.path == '/v1/auth/refresh') {
          return http.Response(
            '{"access_token":"A","refresh_token":"R2","token_type":"bearer","expires_in":900}',
            200,
          );
        }
        if (req.url.path == '/v1/users/me') {
          return http.Response(
            '{"id":"u1","email":"a@b.co","role":"public","email_verified":true,"consent_required":false,"created_at":"2026-12-03T00:00:00Z"}',
            200,
          );
        }
        return http.Response('[]', 200);
      }),
    );
    final session = Session(api);
    await session.boot();
    final chat = ChatController(api);
    await tester.pumpWidget(AskMediApp(session: session, chat: chat));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('How can I help with your health today?'), findsOneWidget);
    expect(find.text('Headache medicine'), findsOneWidget);
    expect(find.text('Cited answers'), findsOneWidget);
    expect(find.bySemanticsLabel('Your chats'), findsWidgets);

    // Nothing on the home screen re-renders what is behind it: no backdrop blur anywhere.
    expect(find.byType(BackdropFilter), findsNothing);

    // A chat update (every streamed chunk) keeps the page's chrome, it is not rebuilt anew.
    final bar = tester.element(find.bySemanticsLabel('Your chats').first);
    chat.newChat();
    await tester.pump();
    expect(tester.element(find.bySemanticsLabel('Your chats').first), same(bar));
  });

  test('history dates read like a person would say them', () {
    final now = DateTime(2026, 12, 3, 15);
    expect(whenLabel(DateTime(2026, 12, 3, 9), now), 'Today');
    expect(whenLabel(DateTime(2026, 12, 2, 23), now), 'Yesterday');
    expect(whenLabel(DateTime(2026, 11, 30), now), 'Monday');
    expect(whenLabel(DateTime(2026, 10, 1), now), '1 Oct');
    expect(whenLabel(DateTime(2025, 10, 1), now), '1 Oct 2025');
  });
}
