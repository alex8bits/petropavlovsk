/// Звук приложения: запуск движка, загрузка записей, прибой, настройки, сворачивание.
library;

import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import 'ambient.dart';
import 'audio_backend.dart';
import 'game_sound.dart';
import 'sound_manifest.dart';
import 'soloud_backend.dart';
import '../ui/iron/ui_sound.dart';

class AudioService {
  AudioService({AudioBackend? backend}) : _backend = backend ?? SoLoudBackend() {
    sound = GameSound(_backend);
  }

  final AudioBackend _backend;
  late final GameSound sound;
  final Ambient _ambient = Ambient();
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _started = false;
  bool _failed = false;
  bool _disposed = false;
  double _phase = 0;
  Settings? _settings;

  /// Контроллер, из которого берётся идущий бой (для прибоя).
  Game? Function() currentGame = () => null;

  /// Базовые волны вне боя.
  List<WaveCfg> _baseWaves = const [];

  /// Запуск в фоне: ошибка — в лог, игра идёт без звука.
  void start({required GameData data, required Settings settings, required Game? Function() game}) {
    if (_started) return;
    _started = true;
    currentGame = game;
    _settings = settings;
    try {
      final water = data.baseConfig['water'];
      final waves = water is Map ? water['waves'] : null;
      if (waves is List) {
        _baseWaves = [for (var i = 0; i < waves.length; i++) WaveCfg.fromJson(waves[i])];
      }
    } catch (e) {
      debugPrint('Волны базового конфига: $e');
    }
    _lifecycle = AppLifecycleListener(
      onHide: () => _pauseAll(true),
      onPause: () => _pauseAll(true),
      onInactive: () => _pauseAll(true),
      onShow: () => _pauseAll(false),
      onResume: () => _pauseAll(false),
    );
    UiSound.onClick = () {
      try {
        sound.play('click');
      } catch (e) {
        debugPrint('Щелчок: $e');
      }
    };
    unawaited(_boot());
  }

  Future<void> _boot() async {
    try {
      await _backend.init();
      if (_disposed) return;
      final m = await SoundManifest.load(rootBundle);
      await sound.load(m, 'assets/sounds/');
      if (_disposed) return;
      final s = _settings;
      if (s != null) applySettings(s);
      _ambient.stop();
      await _ambient.start(sound);
      if (_disposed) {
        _ambient.stop();
        return;
      }
      _timer = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
    } catch (e) {
      _failed = true;
      debugPrint('Звук не запустился: $e');
    }
  }

  void applySettings(Settings s) {
    _settings = s;
    if (_failed || _disposed || !sound.ready) return;
    try {
      sound.applySettings(sound: s.sound, volume: s.volume);
    } catch (e) {
      debugPrint('Настройки звука: $e');
    }
  }

  void _pauseAll(bool paused) {
    if (_failed || !sound.ready) return;
    try {
      _backend.setPauseAll(paused);
    } catch (e) {
      debugPrint('Пауза звука: $e');
    }
  }

  void _tick() {
    final def = sound.manifest?.ambient;
    if (def == null) return;
    final g = currentGame();
    final running = g != null && g.active && !g.paused;
    final waves = g != null && g.active ? g.cfg.water.waves : _baseWaves;
    if (g != null && g.active) {
      _phase = g.physics.time;
    } else {
      _phase += 0.05; // как в вебе: вне боя время волн идёт
    }
    try {
      _ambient.update(phase: _phase, level: Ambient.levelFor(waves, running, def));
    } catch (e) {
      debugPrint('Прибой: $e');
    }
  }

  BattleSounds newBattleEvents() => BattleSounds(sound);

  Future<void> dispose() async {
    _disposed = true;
    UiSound.onClick = null;
    _timer?.cancel();
    _lifecycle?.dispose();
    _ambient.stop();
    await _backend.dispose();
  }
}
