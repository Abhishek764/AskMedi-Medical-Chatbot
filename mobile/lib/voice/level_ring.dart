/// The last [size] loudness readings, oldest first. A fixed ring, so a two minute recording
/// never grows it. Not a ChangeNotifier on purpose: the painter repaints on a ticker.
class LevelRing {
  LevelRing(this.size) : _v = List.filled(size, 0);

  final int size;
  final List<double> _v;
  int _head = 0; // next slot to write
  int _count = 0;
  double last = 0;
  final _sinceLast = Stopwatch()..start();

  /// How far into the gap between two readings we are, 0 to 1, so bars can glide.
  double phase(Duration step) =>
      (_sinceLast.elapsedMicroseconds / step.inMicroseconds).clamp(0, 1).toDouble();

  void push(double level) {
    last = level.clamp(0, 1).toDouble();
    _sinceLast.reset();
    _v[_head] = last;
    _head = (_head + 1) % size;
    if (_count < size) _count++;
  }

  void clear() {
    _head = 0;
    _count = 0;
    last = 0;
  }

  /// Reading [i] counted from the newest: 0 is the newest, [size] - 1 the oldest. 0 when not yet filled.
  double fromNewest(int i) {
    if (i >= _count) return 0;
    return _v[(_head - 1 - i + size * 2) % size];
  }
}
