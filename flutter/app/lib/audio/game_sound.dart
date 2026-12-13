/// Звук боя: `Sound.play` / `Sound.event` веба (`js/audio.js`) над [AudioBackend].
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import 'audio_backend.dart';
import 'sound_manifest.dart';

class GameSound {
  GameSound(this.backend, {math.Random? random, double Function()? clock})
      : _random = random ?? math.Random(),
        _clock = clock ?? _stopwatchClock();

  static double Function() _stopwatchClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsedMicroseconds / 1e6;
  }

  final AudioBackend backend;

  /// Своя случайность звука: бой и бот от неё не зависят.
  final math.Random _random;
  final double Function() _clock;

  SoundManifest? manifest;

  /// Папка ассетов, из которой загружены файлы.
  String dir = '';

  /// Файлы -> id звука в движке (только загруженные).
  final Map<String, int> _ids = {};
  final Map<String, double> _last = {};
  final Map<String, int> _lastVariant = {};

  bool ready = false;

  /// Звук выключен в настройках.
  bool muted = false;

  /// id загруженного файла или null.
  int? soundId(String file) => _ids[file];

  Future<void> load(SoundManifest m, String dir) async {
    manifest = m;
    this.dir = dir;
    final files = <String>{};
    final dryFiles = <String>{};
    for (final e in m.events.values) {
      for (final v in e.variants) {
        files.add(v.dry);
        dryFiles.add(v.dry);
        if (v.wet != null) files.add(v.wet!);
      }
    }
    for (final f in files) {
      try {
        _ids[f] = await backend.load('$dir$f', voiceLowpass: backend.supportsVoiceLowpass && dryFiles.contains(f));
      } catch (e) {
        debugPrint('Звук $f не загрузился: $e');
      }
    }
    ready = true;
  }

  void applySettings({required bool sound, required double volume}) {
    muted = !sound;
    backend.setGlobalVolume(sound ? volume : 0);
  }

  void play(String name, {double? x, double power = 1, double worldWidth = 48}) {
    final m = manifest;
    if (!ready || m == null || muted) return;
    final def = m.events[name];
    if (def == null) return;
    final ok = [for (var i = 0; i < def.variants.length; i++) if (_ids.containsKey(def.variants[i].dry)) i];
    if (ok.isEmpty) return;
    final now = _clock();
    if (def.gap > 0 && now - (_last[name] ?? double.negativeInfinity) < def.gap) return;
    _last[name] = now;
    final u = x == null ? 0.0 : (x / worldWidth * 2 - 1).clamp(-1.0, 1.0);
    final off = u.abs();
    final p = power.clamp(0.05, 1.0);
    final g = def.gainA + def.gainB * p;
    var pick = ok[_random.nextInt(ok.length)];
    if (ok.length > 1 && pick == _lastVariant[name]) pick = ok[(ok.indexOf(pick) + 1) % ok.length];
    _lastVariant[name] = pick;
    final v = def.variants[pick];
    final speed = 1 + (_random.nextDouble() * 2 - 1) * m.variationRate;
    final vol = g * (1 + (_random.nextDouble() * 2 - 1) * m.variationGain);
    int? dry;
    int? tail;
    try {
      dry = backend.play(_ids[v.dry]!, volume: vol, pan: m.pan * u, speed: speed, paused: true);
      if (backend.supportsVoiceLowpass && off > 0) {
        backend.setVoiceLowpass(dry, 20000 * math.pow(m.edgeCutoff / 20000, off).toDouble());
      }
      final wetId = v.wet == null ? null : _ids[v.wet];
      if (wetId != null && def.wet > 0) {
        tail = backend.play(wetId, volume: vol * def.wet * (1 + m.edgeWet * off), pan: 0, speed: speed, paused: true);
      }
      backend.setPaused(dry, false);
      if (tail != null) backend.setPaused(tail, false);
    } catch (e) {
      debugPrint('Звук $name: $e');
      // Не оставляем голос на паузе навсегда.
      for (final id in [dry, tail]) {
        if (id == null) continue;
        try {
          backend.stop(id);
        } catch (_) {}
      }
    }
  }
}

/// События боя -> звук (`Sound.event`: при паузе и вне боя молчит).
class BattleSounds extends GameEvents {
  BattleSounds(this.gameSound);

  final GameSound gameSound;

  /// Ставится после создания `Game`.
  Game? game;

  @override
  void sound(String name, {double? x, double power = 1}) {
    final g = game;
    if (g == null || !g.active || g.paused) return;
    try {
      gameSound.play(name, x: x, power: power, worldWidth: g.cfg.world.width);
    } catch (e) {
      debugPrint('Звук боя $name: $e');
    }
  }
}
