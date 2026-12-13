import 'package:askmedi/api/client.dart';
import 'package:askmedi/auth/session.dart';
import 'package:askmedi/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  Session session() => Session(
    ApiClient(
      base: 'https://api.test',
      store: MemoryTokenStore(),
      httpClient: MockClient((_) async => http.Response('{}', 401)),
    ),
  );

  testWidgets('Settings shows the voice model with its size and removes it', (tester) async {
    final store = FakeStore(installed: true);
    await tester.pumpWidget(MaterialApp(home: SettingsPage(session: session(), voiceModel: store)));
    await tester.pump();
    expect(find.text('Voice typing model'), findsOneWidget);
    expect(find.textContaining('60 MB'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Remove (60 MB)'));
    await tester.pump();
    await tester.pump();
    expect(store.installed, isFalse);
    expect(find.textContaining('Not downloaded'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove (60 MB)'), findsNothing);
  });
}
