import 'dart:convert';
import 'dart:io';

import 'package:askmedi/update/app_update.dart';
import 'package:askmedi/update/update_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _dl = 'https://github.com/Abhishek764/AskMedi-Medical-Chatbot/releases/download/mobile-v9.0.0';

Map<String, Object> _feed({int build = 9}) => {
  'version': '9.0.0',
  'build': build,
  'notes': 'A lighter look.',
  'apk': {'universal': '$_dl/askmedi-9.0.0.apk', 'arm64-v8a': '$_dl/askmedi-9.0.0-arm64-v8a.apk'},
};

UpdateChecker _checker(Object body, {int status = 200, String abi = 'arm64-v8a'}) => UpdateChecker(
  feed: 'https://site.test/android/latest.json',
  current: 4,
  abi: abi,
  client: MockClient((_) async => http.Response(body is String ? body : jsonEncode(body), status)),
);

void main() {
  test('the version constants match pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.trim(), 'version: $appVersion+$appBuild');
  });

  test('picks the APK for this CPU, else the universal one', () {
    expect(parseRelease(_feed(), abi: 'arm64-v8a')!.url, endsWith('arm64-v8a.apk'));
    expect(parseRelease(_feed(), abi: 'x86_64')!.url, endsWith('askmedi-9.0.0.apk'));
  });

  test('refuses links outside this repository and malformed feeds', () {
    final foreign = _feed()..['apk'] = {'universal': 'https://evil.test/askmedi.apk'};
    expect(parseRelease(foreign, abi: 'universal'), isNull);
    final notApk = _feed()..['apk'] = {'universal': '$_dl/notes.html'};
    expect(parseRelease(notApk, abi: 'universal'), isNull);
    expect(parseRelease(['not', 'a', 'map'], abi: 'universal'), isNull);
    expect(parseRelease({'version': '1', 'build': '4', 'apk': {}}, abi: 'universal'), isNull);
  });

  test('offers a newer build, and "not now" hides it', () async {
    final updates = _checker(_feed());
    await updates.check();
    expect(updates.offer?.version, '9.0.0');
    updates.dismiss();
    expect(updates.offer, isNull);
  });

  test('stays quiet when this build is the newest, or the feed fails', () async {
    for (final u in [_checker(_feed(build: 4)), _checker('oops', status: 500), _checker('{not json')]) {
      await u.check();
      expect(u.offer, isNull);
    }
    final off = UpdateChecker(feed: '', client: MockClient((_) async => throw StateError('no call')));
    await off.check();
    expect(off.offer, isNull);
  });

  testWidgets('the notice shows the version and closes on "not now"', (tester) async {
    final updates = _checker(_feed());
    await tester.runAsync(updates.check);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UpdateNotice(updates: updates)),
      ),
    );
    expect(find.text('AskMedi 9.0.0 is ready'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    await tester.tap(find.byTooltip('Not now'));
    await tester.pump();
    expect(find.text('AskMedi 9.0.0 is ready'), findsNothing);
  });
}
