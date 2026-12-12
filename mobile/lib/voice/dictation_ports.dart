import 'dart:typed_data';

/// Microphone capture. The real one wraps the `record` plugin; tests use a fake.
abstract interface class Recorder {
  /// Asks for the microphone permission when needed. False when the user said no.
  Future<bool> requestPermission();

  /// Starts capturing 16 kHz mono audio. [onLevel] gets a 0 to 1 loudness about every 50 ms.
  Future<void> start(void Function(double level) onLevel);

  /// Stops and returns everything captured as samples between -1 and 1.
  Future<Float32List> stop();

  /// Stops and throws the audio away.
  Future<void> cancel();

  Future<void> dispose();
}

/// A loaded speech model.
abstract interface class SpeechModel {
  Future<String> transcribe(Float32List samples);
}

/// The speech model on disk: download, load, remove. Loading is cached; [release] frees it.
abstract interface class ModelStore {
  /// Size of the download in bytes.
  int get downloadBytes;

  Future<bool> isInstalled();

  /// Downloads and checks the model. Leaves nothing behind when it fails.
  Future<void> download(void Function(double progress) onProgress);

  Future<SpeechModel> load();

  /// Frees the native model from memory, keeps the file.
  void release();

  /// Frees the model and deletes the file.
  Future<void> remove();
}
