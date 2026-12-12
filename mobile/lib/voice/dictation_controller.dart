import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'dictation_ports.dart';
import 'dictation_state.dart';
import 'level_ring.dart';
import 'transcript.dart';

/// Owns the voice typing state machine. Every method ignores a call that does not fit the
/// current state, so a double tap or a late callback can never corrupt it.
class DictationController extends ChangeNotifier {
  DictationController({
    required this.recorder,
    required this.store,
    required this.onTranscript,
    this.maxRecording = const Duration(seconds: maxSeconds),
  });

  final Recorder recorder;
  final ModelStore store;

  /// Called with the cleaned text when a dictation finishes. The caller decides where it goes.
  final void Function(String text) onTranscript;
  final Duration maxRecording;

  /// Recent loudness for the waveform. Kept out of [state] so a sample never rebuilds the tree.
  final levels = LevelRing(64);

  Dictation _state = const Idle();
  Dictation get state => _state;

  Future<SpeechModel>? _model;
  Timer? _cap;
  bool _disposed = false;
  bool _starting = false; // a start() is waiting on the disk or the permission dialog

  void _set(Dictation next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  /// The mic button.
  Future<void> start() async {
    if (_starting || (_state is! Idle && _state is! DictationError)) return;
    _starting = true;
    try {
      final installed = await _guard(store.isInstalled, false);
      if (_disposed) return;
      if (!installed) {
        _set(NeedsModel(store.downloadBytes));
        return;
      }
      await _record();
    } finally {
      _starting = false;
    }
  }

  /// "Download" in the consent sheet.
  Future<void> acceptDownload() async {
    if (_state is! NeedsModel) return;
    _set(const Downloading(0));
    try {
      await store.download((p) {
        if (_state is Downloading) _set(Downloading(p.clamp(0, 1).toDouble()));
      });
    } catch (_) {
      _set(const DictationError(DictationFailure.model));
      return;
    }
    if (_disposed || _state is! Downloading) return;
    await _record();
  }

  /// "Not now" in the consent sheet.
  void declineDownload() {
    if (_state is NeedsModel) _set(const Idle());
  }

  Future<void> _record() async {
    bool granted;
    try {
      granted = await recorder.requestPermission();
    } catch (_) {
      granted = false;
    }
    if (_disposed) return;
    if (!granted) {
      _set(const DictationError(DictationFailure.denied));
      return;
    }
    levels.clear();
    try {
      await recorder.start(levels.push);
    } catch (_) {
      _set(const DictationError(DictationFailure.model));
      return;
    }
    if (_disposed) return;
    // Load while the user speaks, so the text is ready the moment they stop.
    _model = store.load();
    unawaited(_model!.then((_) {}, onError: (_) {}));
    _cap = Timer(maxRecording, finish);
    _set(Recording(DateTime.now()));
  }

  /// The check button, or the time limit.
  Future<void> finish() async {
    if (_state is! Recording) return;
    _cap?.cancel();
    _set(const Transcribing());
    Float32List samples;
    try {
      samples = await recorder.stop();
    } catch (_) {
      _set(const DictationError(DictationFailure.model));
      return;
    }
    if (!hasSpeech(samples)) {
      _model = null;
      _set(const DictationError(DictationFailure.noSpeech));
      return;
    }
    try {
      final model = await _model!;
      final text = cleanTranscript(await model.transcribe(samples));
      _model = null;
      if (_disposed) return;
      if (text.isEmpty) {
        _set(const DictationError(DictationFailure.noSpeech));
        return;
      }
      onTranscript(text);
      _set(const Idle());
    } catch (_) {
      _model = null;
      _set(const DictationError(DictationFailure.model));
    }
  }

  /// The X button: throws the audio away.
  Future<void> cancel() async {
    if (_state is! Recording) return;
    _cap?.cancel();
    _model = null;
    _set(const Idle());
    await recorder.cancel();
  }

  /// Hides an error message.
  void dismissError() {
    if (_state is DictationError) _set(const Idle());
  }

  Future<T> _guard<T>(Future<T> Function() run, T fallback) async {
    try {
      return await run();
    } catch (_) {
      return fallback;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cap?.cancel();
    if (_state is Recording) unawaited(recorder.cancel());
    unawaited(recorder.dispose());
    store.release();
    super.dispose();
  }
}
