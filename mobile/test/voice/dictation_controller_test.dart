import 'dart:async';

import 'package:askmedi/voice/dictation_controller.dart';
import 'package:askmedi/voice/dictation_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeRecorder recorder;
  late FakeStore store;
  late List<String> said;
  late DictationController c;

  setUp(() {
    recorder = FakeRecorder();
    store = FakeStore();
    said = [];
    c = DictationController(recorder: recorder, store: store, onTranscript: said.add);
  });

  tearDown(() => c.dispose());

  test('model installed: mic goes straight to recording, done delivers the text', () async {
    await c.start();
    expect(c.state, isA<Recording>());
    expect(recorder.starts, 1);
    expect(store.loads, 1, reason: 'the model loads while the user speaks');

    await c.finish();
    expect(said, ['I have a headache']);
    expect(c.state, isA<Idle>());
  });

  test('no model: asks first, nothing downloads until the user agrees', () async {
    store.installed = false;
    await c.start();
    expect(c.state, isA<NeedsModel>());
    expect((c.state as NeedsModel).bytes, 59721011);
    expect(recorder.starts, 0);

    final seen = <Dictation>[];
    c.addListener(() => seen.add(c.state));
    await c.acceptDownload();
    expect(seen.whereType<Downloading>().map((d) => d.progress), containsAllInOrder([0, 0.25, 1]));
    expect(c.state, isA<Recording>());
  });

  test('"Not now" goes back to idle and records nothing', () async {
    store.installed = false;
    await c.start();
    c.declineDownload();
    expect(c.state, isA<Idle>());
    expect(recorder.starts, 0);
  });

  test('a failed download ends in a model error, not a recording', () async {
    store.installed = false;
    store.failDownload = true;
    await c.start();
    await c.acceptDownload();
    expect(c.state, isA<DictationError>());
    expect((c.state as DictationError).reason, DictationFailure.model);
    expect(recorder.starts, 0);
  });

  test('cancel throws the audio away and delivers nothing', () async {
    await c.start();
    await c.cancel();
    expect(c.state, isA<Idle>());
    expect(recorder.cancels, 1);
    expect(said, isEmpty);
  });

  test('microphone denied', () async {
    recorder.granted = false;
    await c.start();
    expect((c.state as DictationError).reason, DictationFailure.denied);
    expect(recorder.starts, 0);
  });

  test('silence or a blip never reaches Whisper', () async {
    recorder.captured = speech(0.3);
    await c.start();
    await c.finish();
    expect((c.state as DictationError).reason, DictationFailure.noSpeech);
    expect(store.model.calls, 0);
  });

  test('a transcript that is only a non-speech tag is noSpeech', () async {
    store.model = FakeModel('[BLANK_AUDIO]');
    await c.start();
    await c.finish();
    expect((c.state as DictationError).reason, DictationFailure.noSpeech);
    expect(said, isEmpty);
  });

  test('a model that fails to load or run is a model error', () async {
    store.failLoad = true;
    await c.start();
    await c.finish();
    expect((c.state as DictationError).reason, DictationFailure.model);
  });

  test('an error clears on dismiss, and the mic works again from an error', () async {
    recorder.granted = false;
    await c.start();
    c.dismissError();
    expect(c.state, isA<Idle>());

    recorder.granted = true;
    await c.start(); // denied -> try again without dismissing
    expect(c.state, isA<Recording>());
  });

  test('calls that do not fit the state are ignored', () async {
    await c.finish();
    await c.cancel();
    c.declineDownload();
    await c.acceptDownload();
    c.dismissError();
    expect(c.state, isA<Idle>());

    await c.start();
    await c.start(); // second tap while recording
    expect(recorder.starts, 1);

    final slow = Completer<String>();
    store.model.hold = slow;
    final done = c.finish();
    expect(c.state, isA<Transcribing>());
    await c.finish(); // a second tap on done
    await c.cancel(); // cancel while transcribing
    expect(c.state, isA<Transcribing>());
    slow.complete('hello');
    await done;
    expect(said, ['hello']);
    expect(store.model.calls, 1);
  });

  test('two quick taps start one recording', () async {
    final a = c.start();
    final b = c.start();
    await Future.wait([a, b]);
    expect(recorder.starts, 1);
  });

  test('the two minute limit finishes the recording by itself', () async {
    final short = DictationController(
      recorder: recorder,
      store: store,
      onTranscript: said.add,
      maxRecording: const Duration(milliseconds: 20),
    );
    await short.start();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(said, ['I have a headache']);
    expect(short.state, isA<Idle>());
    short.dispose();
  });

  test('levels from the recorder land in the ring, not in the state', () async {
    await c.start();
    var notified = 0;
    c.addListener(() => notified++);
    recorder.onLevel!(0.5);
    recorder.onLevel!(0.9);
    expect(notified, 0);
    expect(c.levels.fromNewest(0), 0.9);
    expect(c.levels.fromNewest(1), 0.5);
  });

  test('dispose frees the native model and stops a live recording', () async {
    await c.start();
    c.dispose();
    expect(store.releases, 1);
    expect(recorder.cancels, 1);
    // tearDown disposes again; a second dispose must not throw.
    c = DictationController(recorder: recorder, store: store, onTranscript: said.add);
  });
}
