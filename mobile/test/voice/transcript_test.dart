import 'dart:typed_data';

import 'package:askmedi/voice/transcript.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  group('cleanTranscript', () {
    test('strips bracketed and parenthesised non-speech and collapses spaces', () {
      expect(cleanTranscript(' [BLANK_AUDIO] '), '');
      expect(cleanTranscript('(music)'), '');
      expect(cleanTranscript('I have  a [MUSIC] headache (coughs)  and fever.'), 'I have a headache and fever.');
    });

    test('keeps ordinary text untouched', () {
      expect(cleanTranscript('My head hurts, 2 days.'), 'My head hurts, 2 days.');
    });
  });

  group('hasSpeech', () {
    test('rejects audio shorter than 0.6 seconds', () {
      expect(hasSpeech(speech(0.5)), isFalse);
    });

    test('rejects near silence however long', () {
      expect(hasSpeech(Float32List(16000 * 3)), isFalse);
      final hiss = Float32List(16000 * 3)..fillRange(0, 16000 * 3, 0.001);
      expect(hasSpeech(hiss), isFalse);
    });

    test('accepts speech-level audio', () {
      expect(hasSpeech(speech(1)), isTrue);
    });
  });

  group('appendTranscript', () {
    test('joins with one space, and just the text when the draft is empty', () {
      expect(appendTranscript('', 'a fever', 100), 'a fever');
      expect(appendTranscript('I have a headache  ', 'and a fever', 100), 'I have a headache and a fever');
    });

    test('never goes past the limit', () {
      expect(appendTranscript('abcdefghij', 'klmnop', 12), 'abcdefghij k');
    });
  });
}
