import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show ValueListenable, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_controller.dart';
import '../battle/camera.dart';
import '../render/bake/noise.dart' show seedOf;
import '../render/fort_art.dart';
import '../render/ground_art.dart';
import '../render/scene_art.dart';
import '../render/sky_art.dart';
import '../render/water_art.dart';

const _sky = Color(0xFF9CC3DD);
const _ground = Color(0xFFB59A6A);
const _waterFill = Color(0xAA2F6D8C);
const _waterLine = Color(0xFFD8EEF7);
const _abyss = Color(0xFF0D1620);

/// Фон экранов: те же небо, облака, дальний берег, земля, флагшток и вода, что и в бою (без боя);
/// в меню — сцена `menu` по базовой конфигурации, на брифинге — берег батареи этого боя.
/// Пока заготовки не готовы (и без [controller]) рисует прежнюю простую картинку.
/// Пока идёт бой, не рисуется (бой сам рисует сцену).
class ScreenBackdrop extends StatefulWidget {
  const ScreenBackdrop({super.key, this.controller, this.fixedTime});

  final AppController? controller;

  /// Время волн для снимков; задано — часы не идут.
  final double? fixedTime;

  /// Идущие подготовки заготовок (для тестов снимков: дождаться готовности фона).
  @visibleForTesting
  static final Set<Future<void>> pending = {};

  @override
  State<ScreenBackdrop> createState() => _ScreenBackdropState();
}

class _ScreenBackdropState extends State<ScreenBackdrop> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);

  /// Заготовки фона — свой экземпляр, не тот, что у боя.
  final SceneArt _art = SceneArt();
  final SkyArt _skyArt = SkyArt();
  final WaterArt _water = WaterArt();
  final _artTick = ValueNotifier<int>(0);
  bool _disposed = false;
  String? _artKey;

  String? _cfgKey;
  GameConfig? _cfg;
  String _levelId = 'menu';
  List<Vec>? _terrain;
  _Scene? _scene;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    final fixed = widget.fixedTime;
    if (fixed != null) _time.value = fixed;
    widget.controller?.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(ScreenBackdrop old) {
    super.didUpdateWidget(old);
    final fixed = widget.fixedTime;
    if (fixed != null) _time.value = fixed;
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_sync);
      widget.controller?.addListener(_sync);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_sync);
    _disposed = true;
    _ticker.dispose();
    _time.dispose();
    _artTick.dispose();
    _releaseArt();
    super.dispose();
  }

  void _releaseArt() {
    for (final l in _art.skyLayers) {
      l.img.dispose();
    }
    _art.skyLayers = const [];
    _art.ground?.dispose();
    _art.ground = null;
  }

  bool get _visible => widget.controller?.game == null;

  /// Часы идут только пока фон виден.
  void _sync() {
    final run = _visible && widget.fixedTime == null;
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  /// Конфигурация берега: пересобирается только при смене боя брифинга.
  void _config(AppController c) {
    final briefing = c.screen == AppScreen.briefing ? c.briefingLevel : null;
    final key = briefing?.id ?? 'menu';
    if (key == _cfgKey) return;
    _cfgKey = key;
    // Как в вебе: меню — база без уровня (CFG = BASE_CFG), брифинг — берег батареи боя
    final cfg = briefing != null
        ? buildConfig(c.data, briefing, c.profile.data)
        : _baseConfig(c.data);
    _cfg = cfg;
    _levelId = key;
    final terrain = Terrain(cfg);
    _terrain = briefing != null ? terrain.points : null;
    final physics = Physics(physicsConfigOf(cfg));
    _scene = _Scene(cfg, key, physics, terrain, Particles(cfg: cfg, physics: physics, fx: math.Random(seedOf(key)), enabled: false));
    _artKey = null;
  }

  /// База без уровня: в ней нет эскадры и условия победы — они не нужны рисунку фона.
  static GameConfig _baseConfig(GameData data) {
    final m = jsonClone(data.baseConfig)! as Map<String, Object?>;
    m['fleet'] = <Object?>[];
    m['win'] = data.levels.list.first.win.toJson();
    return GameConfig.fromJson(m);
  }

  /// Готовит заготовки под размер и плотность пикселей; ошибка не теряется и экран не роняет.
  void _prepare(Size size, double dpr) {
    final cfg = _cfg;
    if (cfg == null || size.isEmpty) return;
    final cam = BattleCamera.forGame(size, cfg);
    final key = SceneArt.keyFor(cfg: cfg, levelId: _levelId, cam: cam, dpr: dpr);
    if (key == _artKey) return;
    _artKey = key;
    late final Future<void> f;
    f = _art
        .prepare(cfg: cfg, levelId: _levelId, cam: cam, dpr: dpr)
        .then((_) => SharedArt.load())
        .then<void>((_) {
          // Подготовка закончилась после dispose — её картинки больше некому освободить
          if (_disposed) {
            _releaseArt();
          } else {
            _artTick.value++;
          }
        })
        .catchError((Object e, StackTrace st) {
          FlutterError.reportError(FlutterErrorDetails(exception: e, stack: st, library: 'petropavlovsk'));
        })
        .whenComplete(() => ScreenBackdrop.pending.remove(f));
    ScreenBackdrop.pending.add(f);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c == null) {
      return CustomPaint(
        size: Size.infinite,
        painter: _BackdropPainter(null, null, null, _time),
      );
    }
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (!_visible) return const SizedBox.expand(child: ColoredBox(color: _abyss));
        _config(c);
        final dpr = MediaQuery.devicePixelRatioOf(context);
        return LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            if (size.isFinite) _prepare(size, dpr);
            return CustomPaint(
              size: Size.infinite,
              painter: _BackdropPainter(
                _cfg,
                _terrain,
                _scene == null
                    ? null
                    : _Full(_scene!, _art, _skyArt, _water, dpr),
                _time,
                _artTick,
              ),
            );
          },
        );
      },
    );
  }
}

/// Данные сцены фона без боя: вода читает волны из `Physics`, рельеф — из `Terrain`.
class _Scene {
  _Scene(this.cfg, this.levelId, this.physics, this.terrain, this.particles);

  final GameConfig cfg;
  final String levelId;
  final Physics physics;
  final Terrain terrain;
  final Particles particles;
}

/// Всё для рисования полным рендерером.
class _Full {
  _Full(this.scene, this.art, this.sky, this.water, this.dpr);

  final _Scene scene;
  final SceneArt art;
  final SkyArt sky;
  final WaterArt water;
  final double dpr;
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.cfg, this.ground, this.full, this.time, [Listenable? tick])
      : super(repaint: tick == null ? time : Listenable.merge([time, tick]));

  final GameConfig? cfg;
  final List<Vec>? ground;
  final _Full? full;
  final ValueListenable<double> time;

  double _waterY(double x, double t) {
    final w = cfg?.water;
    if (w == null) return 0.2 * _sin(x, 16, 2, t) + 0.12 * _sin(x, 7, 1.4, t);
    var y = w.level;
    for (final v in w.waves) {
      y += v.amp * _sin(x, v.length, v.speed, t);
    }
    return y;
  }

  static double _sin(double x, double len, double speed, double t) {
    final k = 6.283185307179586 / len;
    return math.sin(k * x - k * speed * t);
  }

  /// Слои боя в том же порядке, что в `BattleRenderer` (render.js: draw при game = null).
  bool _paintFull(Canvas canvas, Size size) {
    final f = full;
    if (f == null) return false;
    final sc = f.scene, cfg = sc.cfg, art = f.art;
    final cam = BattleCamera.forGame(size, cfg);
    if (!art.matches(cfg: cfg, levelId: sc.levelId, cam: cam, dpr: f.dpr)) return false;
    final t = time.value;
    sc.physics.time = t;
    f.sky.drawBackground(canvas, size, cfg, cam);
    f.sky.drawClouds(canvas, cfg, cam, art, t);
    drawFarShore(canvas, cam, cfg, seedOf(sc.levelId), cfg.weather.fog);
    final ground = art.ground;
    if (ground != null) drawGround(canvas, cam, ground);
    drawFlagpole(canvas, cam, cfg, t, dpr: art.dpr);
    final clip = groundClipPath(cam, art);
    canvas.save();
    if (clip != null) canvas.clipPath(clip);
    f.water.dpr = art.dpr;
    f.water.drawWaterBackdrop(canvas, cam, cfg, sc.physics, sc.terrain, sc.particles, sc.levelId, SharedArt.current);
    canvas.restore();
    f.sky.drawFog(canvas, size, cfg, cam);
    return true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_paintFull(canvas, size)) return;
    final cam = cfg != null ? BattleCamera.forGame(size, cfg!) : BattleCamera(size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _sky);

    final pts = ground;
    if (pts != null && pts.isNotEmpty) {
      final bottomY = cam.minY - 1;
      final right = math.max(cam.maxX + 1, pts.last.x);
      final path = Path()
        ..moveTo(cam.sx(cam.minX - 1), cam.sy(bottomY))
        ..lineTo(cam.sx(cam.minX - 1), cam.sy(pts.first.y));
      for (final v in pts) {
        path.lineTo(cam.sx(v.x), cam.sy(v.y));
      }
      path
        ..lineTo(cam.sx(right), cam.sy(pts.last.y))
        ..lineTo(cam.sx(right), cam.sy(bottomY))
        ..close();
      canvas.drawPath(path, Paint()..color = _ground);
    }

    final t = time.value;
    final sea = Path();
    final line = Path();
    final step = math.max(0.25, 4 / cam.scale);
    var first = true;
    for (var x = cam.minX - 1; x <= cam.maxX + 1 + step; x += step) {
      final p = cam.p(x, _waterY(x, t));
      if (first) {
        sea.moveTo(p.dx, p.dy);
        line.moveTo(p.dx, p.dy);
        first = false;
      } else {
        sea.lineTo(p.dx, p.dy);
        line.lineTo(p.dx, p.dy);
      }
    }
    sea
      ..lineTo(size.width + 4 * step * cam.scale, size.height + 2)
      ..lineTo(-4 * step * cam.scale, size.height + 2)
      ..close();
    canvas.drawPath(sea, Paint()..color = _waterFill);
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _waterLine,
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter o) => o.cfg != cfg || o.ground != ground || o.full?.scene != full?.scene;
}
