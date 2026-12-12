import 'dart:async';
import 'dart:typed_data';

import 'package:askmedi/voice/dictation_ports.dart';

/// Speech-like samples: a 220 Hz tone, [seconds] long.
Float32List speech(double seconds) {
  final out = Float32List((16000 * seconds).round());
  for (var i = 0; i < out.length; i++) {
    out[i] = 0.3 * ((i ~/ 36) % 2 == 0 ? 1 : -1);
  }
  return out;
}

class FakeRecorder implements Recorder {
  bool granted = true;
  Float32List captured = speech(2);
  int starts = 0;
  int cancels = 0;
  void Function(double)? onLevel;

  @override
  Future<bool> requestPermission() async => granted;

  @override
  Future<void> start(void Function(double level) onLevel) async {
    starts++;
    this.onLevel = onLevel;
  }

  @override
  Future<Float32List> stop() async => captured;

  @override
  Future<void> cancel() async => cancels++;

  @override
  Future<void> dispose() async {}
}

class FakeModel implements SpeechModel {
  FakeModel(this.reply);
  String reply;
  Completer<String>? hold;
  int calls = 0;

  @override
  Future<String> transcribe(Float32List samples) {
    calls++;
    return hold?.future ?? Future.value(reply);
  }
}

class FakeStore implements ModelStore {
  FakeStore({this.installed = true});
  bool installed;
  bool failDownload = false;
  bool failLoad = false;
  FakeModel model = FakeModel('I have a headache');
  int loads = 0;
  int releases = 0;
  final List<double> progress = [0.25, 1];

  @override
  int get downloadBytes => 59721011;

  @override
  Future<bool> isInstalled() async => installed;

  @override
  Future<void> download(void Function(double) onProgress) async {
    for (final p in progress) {
      onProgress(p);
    }
    if (failDownload) throw Exception('network');
    installed = true;
  }

  @override
  Future<SpeechModel> load() async {
    loads++;
    if (failLoad) throw Exception('bad model');
    return model;
  }

  @override
  void release() => releases++;

  @override
  Future<void> remove() async => installed = false;
}
