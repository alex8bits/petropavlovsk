/// Прибой: две петли, громкость от волн (`Sound.updateAmbient`, `js/audio.js:363-370`).
library;

import 'dart:math' as math;

import 'package:core/core.dart';

import 'game_sound.dart';
import 'sound_manifest.dart';

class Ambient {
  GameSound? _sound;
  int? _low, _hiss;

  /// Запустить две петли с нулевой громкостью; без манифеста или файлов — тихо.
  Future<void> start(GameSound s) async {
    final a = s.manifest?.ambient;
    if (a == null) return;
    _sound = s;
    final b = s.backend;
    final low = s.soundId(a.low) ?? await _tryLoad(s, a.low);
    final hiss = s.soundId(a.hiss) ?? await _tryLoad(s, a.hiss);
    if (low != null) _low = b.play(low, volume: 0, loop: true);
    if (hiss != null) _hiss = b.play(hiss, volume: 0, loop: true);
  }

  Future<int?> _tryLoad(GameSound s, String file) async {
    try {
      return await s.backend.load('${s.dir}$file');
    } catch (_) {
      return null;
    }
  }

  void stop() {
    final b = _sound?.backend;
    if (b == null) return;
    if (_low != null) b.stop(_low!);
    if (_hiss != null) b.stop(_hiss!);
    _low = _hiss = null;
  }

  /// Уровень прибоя от волн: `Σ amp / waveNorm`, на паузе — × `pauseFactor`.
  static double levelFor(List<WaveCfg> waves, bool running, AmbientDef a) {
    var sum = 0.0;
    for (final w in waves) {
      sum += w.amp;
    }
    return sum / a.waveNorm * (running ? 1 : a.pauseFactor);
  }

  void update({required double phase, required double level}) {
    final s = _sound;
    final a = s?.manifest?.ambient;
    if (s == null || a == null) return;
    final swell = 0.55 + 0.45 * math.sin(0.9 * phase) * math.sin(0.37 * phase + 1);
    final k = math.min(a.maxLevel, level);
    if (_low != null) s.backend.fadeVolume(_low!, a.lowGain * k * (0.6 + 0.4 * swell), a.smooth);
    if (_hiss != null) s.backend.fadeVolume(_hiss!, a.hissGain * k * swell * swell, a.smooth);
  }
}
