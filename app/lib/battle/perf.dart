/// Счётчик скорости для оверлея FPS: средние и p95 за окно 0,5 с.
library;

class PerfMeter {
  static const double window = 0.5;

  final List<double> _stepMs = [], _paintMs = [];
  double _elapsed = 0;
  int _frames = 0;
  int _fps = 0;
  String _stat = '';
  bool _ready = false;

  void frame(double dtSeconds) {
    _frames++;
    _elapsed += dtSeconds;
    if (_elapsed >= window) {
      _fps = (_frames / _elapsed).round();
      _stat = _fmt(_stepMs);
      _paintStat = _fmt(_paintMs);
      _stepMs.clear();
      _paintMs.clear();
      _frames = 0;
      _elapsed = 0;
      _ready = true;
    }
  }

  String _paintStat = '';

  void stepTime(Duration d) => _stepMs.add(d.inMicroseconds / 1000);

  void paintTime(Duration d) => _paintMs.add(d.inMicroseconds / 1000);

  /// Окно закрыто и строка обновилась; сбрасывается чтением [summary].
  bool get ready => _ready;

  String summary(int bodies) {
    _ready = false;
    return 'FPS $_fps  step $_stat ms  paint $_paintStat ms  bodies $bodies';
  }

  static String _fmt(List<double> v) {
    if (v.isEmpty) return '0.0/0.0';
    final s = [...v]..sort();
    final avg = s.reduce((a, b) => a + b) / s.length;
    final p95 = s[((s.length - 1) * 0.95).ceil()];
    return '${avg.toStringAsFixed(1)}/${p95.toStringAsFixed(1)}';
  }
}
