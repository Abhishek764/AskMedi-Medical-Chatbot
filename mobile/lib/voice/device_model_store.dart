import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:whisper_edge/whisper_edge.dart';

import 'dictation_ports.dart';

/// ggml-base.en-q5_1 from the whisper.cpp Hugging Face repo: English only, about 60 MB.
const _model = WhisperModel.baseEnQ5_1;
const _modelBytes = 59721011; // exact size of that file; anything else is a broken download

/// The speech model in the app's private folder. One shared instance, so Settings can free and
/// delete the same model the composer loaded.
class DeviceModelStore implements ModelStore {
  DeviceModelStore();
  static final instance = DeviceModelStore();

  Future<WhisperTranscriber>? _loaded;

  @override
  int get downloadBytes => _modelBytes;

  Future<Directory> _dir() => getApplicationSupportDirectory();

  Future<File> _file() async => File(WhisperModelDownloader.pathFor(_model, await _dir()));

  @override
  Future<bool> isInstalled() async {
    final f = await _file();
    return await f.exists() && await f.length() == _modelBytes;
  }

  @override
  Future<void> download(void Function(double progress) onProgress) async {
    final dir = await _dir();
    // A file of the wrong size is a leftover of a broken download; the downloader would keep it.
    final f = await _file();
    if (await f.exists() && await f.length() != _modelBytes) {
      await WhisperModelDownloader.delete(_model, dir);
    }
    try {
      await WhisperModelDownloader().download(
        _model,
        dir,
        onProgress: (received, total) => onProgress(((received / (total > 0 ? total : _modelBytes))).clamp(0.0, 1.0)),
      );
      if (await f.length() != _modelBytes) throw const FileSystemException('Downloaded model has the wrong size');
    } catch (_) {
      await WhisperModelDownloader.delete(_model, dir);
      rethrow;
    }
  }

  @override
  Future<SpeechModel> load() async {
    final pending = _loaded ??= _open();
    try {
      return _Whisper(await pending);
    } catch (_) {
      _loaded = null;
      rethrow;
    }
  }

  Future<WhisperTranscriber> _open() async => WhisperTranscriber.load((await _file()).path);

  @override
  void release() {
    final pending = _loaded;
    _loaded = null;
    pending?.then((t) => t.dispose(), onError: (_) {});
  }

  @override
  Future<void> remove() async {
    final pending = _loaded;
    _loaded = null;
    try {
      (await pending)?.dispose();
    } catch (_) {}
    await WhisperModelDownloader.delete(_model, await _dir());
  }
}

class _Whisper implements SpeechModel {
  _Whisper(this._t);
  final WhisperTranscriber _t;

  @override
  Future<String> transcribe(Float32List samples) async =>
      (await _t.transcribe(samples, language: 'en', suppressNonSpeech: true)).text;
}
