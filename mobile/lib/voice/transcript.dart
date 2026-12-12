import 'dart:math' as math;
import 'dart:typed_data';

const sampleRate = 16000;
const minSeconds = 0.6;
const maxSeconds = 120;

/// Whisper invents sentences on silence, so audio that is too short or too quiet never reaches it.
bool hasSpeech(Float32List samples) {
  if (samples.length < sampleRate * minSeconds) return false;
  var peak = 0.0;
  var sum = 0.0;
  for (final s in samples) {
    final a = s.abs();
    if (a > peak) peak = a;
    sum += s * s;
  }
  final rms = math.sqrt(sum / samples.length);
  return peak >= 0.02 && rms >= 0.003;
}

final _tags = RegExp(r'\[[^\]]*\]|\([^)]*\)|\*[^*]*\*');

/// Drops the non-speech tags Whisper writes ("[BLANK_AUDIO]", "(music)") and tidies spaces.
String cleanTranscript(String raw) =>
    raw.replaceAll(_tags, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Adds [spoken] after what is already typed, joined by one space, within [limit] characters.
String appendTranscript(String draft, String spoken, int limit) {
  final head = draft.trimRight();
  final joined = head.isEmpty ? spoken : '$head $spoken';
  return joined.length <= limit ? joined : joined.substring(0, limit).trimRight();
}
