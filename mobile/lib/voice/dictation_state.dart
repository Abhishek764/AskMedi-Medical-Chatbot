/// Where voice typing is right now. One value, so the screen can never show a recording bar
/// and a download sheet at once.
sealed class Dictation {
  const Dictation();
}

final class Idle extends Dictation {
  const Idle();
}

/// The speech model is not on the phone yet. The user is asked before anything is downloaded.
final class NeedsModel extends Dictation {
  const NeedsModel(this.bytes);
  final int bytes;
}

final class Downloading extends Dictation {
  const Downloading(this.progress);

  /// 0 to 1.
  final double progress;
}

final class Recording extends Dictation {
  const Recording(this.startedAt);
  final DateTime startedAt;
}

final class Transcribing extends Dictation {
  const Transcribing();
}

enum DictationFailure { denied, noSpeech, model }

final class DictationError extends Dictation {
  const DictationError(this.reason);
  final DictationFailure reason;
}
