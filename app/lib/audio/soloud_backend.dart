/// Настоящий движок звука: flutter_soloud 5.5.2 за интерфейсом [AudioBackend].
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'audio_backend.dart';

class SoLoudBackend implements AudioBackend {
  SoLoud get _s => SoLoud.instance;

  /// id звука = индекс в списке.
  final List<AudioSource> _sources = [];

  /// id голоса (число из [SoundHandle]) -> id звука; нужен для среза высоких.
  final Map<int, int> _voiceSource = {};

  /// Звуки с фильтром среза (активирован при загрузке).
  final Set<int> _lowpassSources = {};

  /// Верхний предел частоты у biquad-фильтра SoLoud.
  static const double _maxHz = 8000;

  @override
  Future<void> init() async {
    await _s.init();
    _s.setMaxActiveVoiceCount(32);
    try {
      final c = _s.filters.compressorFilter;
      c.activate();
      c.threshold.value = -14;
      c.ratio.value = 4;
    } catch (_) {
      // Нет компрессора — ставим лимитер; нет и его — звук идёт без обработки на выходе.
      try {
        final l = _s.filters.limiterFilter;
        l.activate();
        l.threshold.value = -3;
        l.outputCeiling.value = -1;
      } catch (_) {}
    }
  }

  @override
  Future<int> load(String assetPath, {bool voiceLowpass = false}) async {
    final src = await _s.loadAsset(assetPath);
    _sources.add(src);
    final id = _sources.length - 1;
    if (voiceLowpass) {
      try {
        src.filters.biquadResonantFilter.activate();
        _lowpassSources.add(id);
      } catch (e) {
        debugPrint('Срез высоких для $assetPath: $e');
      }
    }
    return id;
  }

  @override
  int play(
    int sound, {
    double volume = 1,
    double pan = 0,
    double speed = 1,
    bool loop = false,
    bool paused = false,
  }) {
    final h = _s.play(_sources[sound], volume: volume, pan: pan, looping: loop, paused: true);
    try {
      if (speed != 1) _s.setRelativePlaySpeed(h, speed);
      // Фильтр источника по умолчанию «мокрый» (wet 1, 1000 Гц): без среза голос пускаем сухим.
      if (_lowpassSources.contains(sound)) {
        _sources[sound].filters.biquadResonantFilter.wet(soundHandle: h).value = 0;
      }
      if (!paused) _s.setPause(h, false);
    } catch (e) {
      _stopQuietly(h);
      rethrow;
    }
    // Реестр голосов не растёт без конца: забываем те, что уже отыграли.
    if (_voiceSource.length > 256) {
      _voiceSource.removeWhere((v, snd) => !_sources[snd].handles.contains(SoundHandle(v)));
    }
    _voiceSource[h.id] = sound;
    return h.id;
  }

  @override
  void setPaused(int voice, bool paused) => _s.setPause(SoundHandle(voice), paused);

  @override
  void fadeVolume(int voice, double to, double seconds) {
    _s.fadeVolume(SoundHandle(voice), to, Duration(microseconds: (seconds * 1e6).round()));
  }

  @override
  void stop(int voice) {
    _voiceSource.remove(voice);
    _stopQuietly(SoundHandle(voice));
  }

  void _stopQuietly(SoundHandle h) {
    try {
      unawaited(_s.stop(h).catchError((Object e) => debugPrint('Остановка голоса: $e')));
    } catch (e) {
      debugPrint('Остановка голоса: $e');
    }
  }

  @override
  bool get supportsVoiceLowpass => true;

  @override
  void setVoiceLowpass(int voice, double hz) {
    final snd = _voiceSource[voice];
    if (snd == null) return;
    if (!_lowpassSources.contains(snd)) return;
    final lp = _sources[snd].filters.biquadResonantFilter;
    final h = SoundHandle(voice);
    lp.type(soundHandle: h).value = 0;
    if (hz >= _maxHz) {
      lp.wet(soundHandle: h).value = 0;
    } else {
      lp.frequency(soundHandle: h).value = hz < 10 ? 10 : hz;
      lp.wet(soundHandle: h).value = 1;
    }
  }

  @override
  void setGlobalVolume(double v, {double fade = 0.05}) {
    if (fade > 0) {
      _s.fadeGlobalVolume(v, Duration(microseconds: (fade * 1e6).round()));
    } else {
      _s.setGlobalVolume(v);
    }
  }

  @override
  void setPauseAll(bool paused) {
    for (final src in _sources) {
      for (final h in src.handles.toList()) {
        try {
          _s.setPause(h, paused);
        } catch (e) {
          debugPrint('Пауза голоса: $e');
        }
      }
    }
  }

  @override
  Future<void> dispose() async {
    _voiceSource.clear();
    _sources.clear();
    _lowpassSources.clear();
    _s.deinit();
  }
}
