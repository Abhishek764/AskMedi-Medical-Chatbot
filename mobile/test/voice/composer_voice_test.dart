import 'dart:async';

import 'package:askmedi/voice/voice_bar.dart';
import 'package:askmedi/widgets/composer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<void> mount(
  WidgetTester tester, {
  required FakeRecorder recorder,
  required FakeStore store,
  bool busy = false,
  bool big = false,
  bool calm = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: calm),
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(
              busy: busy,
              big: big,
              recorder: recorder,
              store: store,
              onSend: (_) {},
              onStop: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
  });

  for (final big in [false, true]) {
    testWidgets('mic is next to send (${big ? 'big' : 'small'}) and hidden while an answer streams', (tester) async {
      await mount(tester, recorder: FakeRecorder(), store: FakeStore(), big: big);
      expect(find.bySemanticsLabel('Type with your voice'), findsOneWidget);
      expect(find.bySemanticsLabel('Send'), findsOneWidget);

      await mount(tester, recorder: FakeRecorder(), store: FakeStore(), big: big, busy: true);
      expect(find.bySemanticsLabel('Type with your voice'), findsNothing);
    });
  }

  testWidgets('tap mic, speak, tap done: the text is appended to the draft, field focused, nothing sent', (tester) async {
    var sent = 0;
    final recorder = FakeRecorder();
    final store = FakeStore();
    final slow = store.model.hold = Completer<String>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Composer(
            busy: false,
            recorder: recorder,
            store: store,
            onSend: (_) => sent++,
            onStop: () {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Hello doctor');

    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(VoiceBar), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.bySemanticsLabel('Cancel recording'), findsOneWidget);
    expect(find.bySemanticsLabel('Done, write it out'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Done, write it out'));
    await tester.pump();
    expect(find.text('Transcribing…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    slow.complete('I have a headache');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byType(VoiceBar), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Hello doctor I have a headache');
    expect(field.focusNode!.hasFocus, isTrue);
    expect(sent, 0);
  });

  testWidgets('cancel returns the field with the draft untouched', (tester) async {
    await mount(tester, recorder: FakeRecorder(), store: FakeStore());
    await tester.enterText(find.byType(TextField), 'keep me');
    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Cancel recording'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(VoiceBar), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'keep me');
  });

  testWidgets('reduced motion still shows the recording bar', (tester) async {
    final store = FakeStore();
    final slow = store.model.hold = Completer<String>();
    await mount(tester, recorder: FakeRecorder(), store: store, calm: true);
    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(VoiceBar), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Done, write it out'));
    await tester.pump();
    expect(find.text('Transcribing…'), findsOneWidget);
    slow.complete('done');
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('permission denied shows a message that can be dismissed', (tester) async {
    await mount(tester, recorder: FakeRecorder()..granted = false, store: FakeStore());
    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Microphone access is off'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Dismiss'));
    await tester.pump();
    expect(find.textContaining('Microphone access is off'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('no model: the consent sheet asks first, then downloads on Download', (tester) async {
    final recorder = FakeRecorder();
    final store = FakeStore(installed: false);
    await mount(tester, recorder: recorder, store: store);
    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Type with your voice'), findsWidgets);
    expect(find.textContaining('never leaves it'), findsOneWidget);
    expect(find.textContaining('60 MB'), findsOneWidget);
    expect(recorder.starts, 0);

    await tester.tap(find.bySemanticsLabel('Download'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.installed, isTrue);
    expect(find.byType(VoiceBar), findsOneWidget);
  });

  testWidgets('"Not now" closes the sheet and records nothing', (tester) async {
    final recorder = FakeRecorder();
    await mount(tester, recorder: recorder, store: FakeStore(installed: false));
    await tester.tap(find.bySemanticsLabel('Type with your voice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.bySemanticsLabel('Not now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('never leaves it'), findsNothing);
    expect(find.byType(VoiceBar), findsNothing);
    expect(recorder.starts, 0);
  });

  testWidgets('disposing the composer frees the native model', (tester) async {
    final store = FakeStore();
    await mount(tester, recorder: FakeRecorder(), store: store);
    await tester.pumpWidget(const SizedBox());
    expect(store.releases, 1);
  });
}
