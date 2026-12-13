// Runs on a real Android device or emulator: loads the real Whisper model through the app's
// own DeviceModelStore and transcribes a spoken WAV.
//
//   install the app once, copy speech.wav into its files folder (adb push + run-as cp), then
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/transcribe_test.dart -d <device>
// Use flutter drive, not flutter test: flutter test uninstalls the app afterwards, which deletes
// the WAV and the downloaded model.
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:askmedi/voice/device_model_store.dart';
import 'package:askmedi/voice/transcript.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_edge/whisper_edge.dart' show decodeWavFileToWhisperPcm;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real model turns a spoken sentence into text', (tester) async {
    final store = DeviceModelStore();
    if (!await store.isInstalled()) {
      var last = -1;
      await store.download((p) {
        final pct = (p * 10).floor();
        if (pct != last) {
          last = pct;
          debugPrint('download ${pct * 10}%');
        }
      });
    }
    expect(await store.isInstalled(), isTrue);

    final dir = await getApplicationSupportDirectory();
    final wav = File('${dir.path}/speech.wav');
    expect(await wav.exists(), isTrue, reason: 'push speech.wav first');
    final samples = await decodeWavFileToWhisperPcm(wav.path);
    expect(hasSpeech(samples), isTrue);

    final model = await store.load();
    final watch = Stopwatch()..start();
    final text = cleanTranscript(await model.transcribe(samples));
    debugPrint('TRANSCRIPT: "$text" in ${watch.elapsedMilliseconds} ms');
    expect(text.toLowerCase(), contains('headache'));
    store.release();
  });
}
