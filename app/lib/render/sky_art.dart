/// Небо боя: фон, солнце, облака, туман (`js/render.js:100-104, 1042-1063, 1147-1157`).
library;

import 'dart:ui' as ui;

import 'package:core/core.dart';

import '../battle/camera.dart';
import 'bake/sky_bake.dart';
import 'render_debug.dart';
import 'scene_art.dart';

/// Рисунок неба. Один экземпляр на рендерер: `Paint` и градиенты живут между кадрами,
/// пересоздаются при смене камеры.
class SkyArt {
  final ui.Paint _sky = ui.Paint();
  final ui.Paint _halo = ui.Paint();
  final ui.Paint _disc = ui.Paint()..color = const ui.Color.fromRGBO(255, 244, 200, 0.9);
  final ui.Paint _band = ui.Paint()..filterQuality = ui.FilterQuality.high;
  final ui.Paint _fog = ui.Paint();

  List<double>? _skyKey, _haloKey, _fogKey;

  /// `Render.draw`: градиент от верха холста до уровня моря.
  void drawBackground(ui.Canvas canvas, ui.Size size, GameConfig cfg, BattleCamera cam) {
    final yw = cam.sy(cfg.water.level);
    final key = [yw];
    if (_skyKey == null || _skyKey![0] != yw) {
      _sky.shader = ui.Gradient.linear(
        ui.Offset.zero,
        ui.Offset(0, yw),
        const [ui.Color(0xFF5B8FC7), ui.Color(0xFFCFE3F0)],
      );
      _skyKey = key;
    }
    if (RenderDebug.name == 'flatsky') {
      canvas.drawColor(const ui.Color(0xFF8FB8DC), ui.BlendMode.src);
      return;
    }
    canvas.drawRect(ui.Offset.zero & size, _sky);
  }

  /// `Render.drawClouds`: солнце с ореолом, затем ленты по ветру.
  void drawClouds(ui.Canvas canvas, GameConfig cfg, BattleCamera cam, SceneArt art, double time) {
    final fog = cfg.weather.fog;
    final s = cam.scale;
    final sx = cam.sx(sun.x), sy = cam.sy(sun.y);
    final hk = [sx, sy, s, fog];
    if (_haloKey == null || !_listEq(_haloKey!, hk)) {
      _halo.shader = ui.Gradient.radial(
        ui.Offset(sx, sy),
        7 * s,
        [
          ui.Color.fromRGBO(255, 246, 215, 0.5 * (1 - fog)),
          const ui.Color.fromRGBO(255, 246, 215, 0),
        ],
      );
      _haloKey = hk;
    }
    canvas.drawRect(ui.Rect.fromLTWH(sx - 7 * s, sy - 7 * s, 14 * s, 14 * s), _halo);
    canvas.drawCircle(ui.Offset(sx, sy), 1.4 * s, _disc);

    final wind = cfg.weather.wind;
    final dir = wind > 0 ? 1.0 : -1.0;
    const L = skyLen;
    // порядок веба: перистые, затем кучевые; в SceneArt — [кучевые, перистые]
    if (art.skyLayers.length < 2) return;
    final order = [(art.skyLayers[1], 0.08), (art.skyLayers[0], 0.22)];
    for (final (layer, sp) in order) {
      final off = (((-dir * time * sp) % L) + L) % L;
      final k0 = ((cam.minX + off) / L).floor();
      final k1 = ((cam.maxX + off) / L).floor();
      for (int k = k0; k <= k1; k++) {
        final dst = ui.Rect.fromLTWH(
          cam.sx(-off + k * L),
          cam.sy(layer.y1),
          L * s,
          (layer.y1 - layer.y0) * s,
        );
        final src = ui.Rect.fromLTWH(0, 0, layer.img.width.toDouble(), layer.img.height.toDouble());
        _band.filterQuality = RenderDebug.fq(ui.FilterQuality.high);
        canvas.drawImageRect(layer.img, src, dst, _band);
      }
    }
  }

  /// `Render.drawFog`: у берега ясно, к горизонту плотнее.
  void drawFog(ui.Canvas canvas, ui.Size size, GameConfig cfg, BattleCamera cam) {
    final f = cfg.weather.fog;
    if (f == 0) return;
    final x0 = cam.sx(13), x1 = cam.sx(cfg.world.width);
    final fk = [x0, x1, f];
    if (_fogKey == null || !_listEq(_fogKey!, fk)) {
      _fog.shader = ui.Gradient.linear(
        ui.Offset(x0, 0),
        ui.Offset(x1, 0),
        [
          const ui.Color.fromRGBO(215, 222, 226, 0),
          ui.Color.fromRGBO(215, 222, 226, 0.45 * f),
          ui.Color.fromRGBO(215, 222, 226, 0.92 * f),
        ],
        const [0, 0.35, 1],
      );
      _fogKey = fk;
    }
    canvas.drawRect(ui.Offset.zero & size, _fog);
  }

  static bool _listEq(List<double> a, List<double> b) {
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
