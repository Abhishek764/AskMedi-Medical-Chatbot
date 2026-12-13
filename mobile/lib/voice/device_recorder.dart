import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';
import 'package:whisper_edge/whisper_edge.dart' show pcm16ToFloat32;

import 'dictation_ports.dart';
import 'transcript.dart';

const _window = sampleRate ~/ 20; // 50 ms of samples per level reading

/// Loudness from -50 dB (silence) to 0 dB (full scale), mapped to 0..1.
double levelOf(Float32List chunk) {
  if (chunk.isEmpty) return 0;
  var sum = 0.0;
  for (final s in chunk) {
    sum += s * s;
  }
  final db = 20 * math.log(math.sqrt(sum / chunk.length) + 1e-6) / math.ln10;
  return ((db + 50) / 50).clamp(0.0, 1.0);
}

/// Microphone through the `record` plugin: 16 kHz mono PCM, kept in memory (two minutes is
/// under 4 MB) and never written to disk.
class DeviceRecorder implements Recorder {
  AudioRecorder? _plugin; // made on first use, so building a composer touches no plugin
  AudioRecorder get _mic => _plugin ??= AudioRecorder();
  final _bytes = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _sub;
  final _pending = <int>[];

  @override
  Future<bool> requestPermission() => _mic.hasPermission();

  @override
  Future<void> start(void Function(double level) onLevel) async {
    _bytes.clear();
    _pending.clear();
    final stream = await _mic.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: sampleRate, numChannels: 1),
    );
    _sub = stream.listen((chunk) {
      _bytes.add(chunk);
      _pending.addAll(chunk);
      final whole = _window * 2;
      while (_pending.length >= whole) {
        final slice = Uint8List.fromList(_pending.sublist(0, whole));
        _pending.removeRange(0, whole);
        onLevel(levelOf(pcm16ToFloat32(slice)));
      }
    });
  }

  @override
  Future<Float32List> stop() async {
    await _mic.stop();
    await _sub?.cancel();
    _sub = null;
    final all = _bytes.takeBytes();
    return pcm16ToFloat32(Uint8List.sublistView(all, 0, all.length - all.length % 2));
  }

  @override
  Future<void> cancel() async {
    await _sub?.cancel();
    _sub = null;
    _bytes.clear();
    await _mic.cancel();
  }

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    await _plugin?.dispose();
  }
}
