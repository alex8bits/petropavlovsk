/// Рисунок боя в порядке слоёв веба (`js/render.js:94-127`). 
/// Ничего не меняет в игре.
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/rendering.dart';

import '../battle/camera.dart';
import 'bake/noise.dart' show seedOf;
import 'fort_art.dart';
import 'ground_art.dart';
import 'particle_art.dart';
import 'render_debug.dart';
import 'scene_art.dart';
import 'ship_art.dart';
import 'sky_art.dart';
import 'water_art.dart';

/// Время и случайность рисунка: [t] — секунды `Ticker` (мигание капель вместо `performance.now()`),
/// [rnd] — вместо `Math.random` в `js/render.js:564, 680`.
class RenderClock {
  RenderClock({this.t = 0, math.Random? rnd}) : rnd = rnd ?? math.Random();

  double t;
  math.Random rnd;
}

final _ground = Paint()..color = const Color(0xFFB59A6A);

/// Рисует идущий бой. Один экземпляр на экран боя: кэши `Paint` живут между кадрами.
class BattleRenderer {
  final SkyArt _skyArt = SkyArt();
  final ParticleArt _particleArt = ParticleArt();

  /// render.js: draw — слои по порядку.
  void paint(
    Canvas canvas,
    Size size,
    Game game,
    BattleCamera cam,
    SceneArt art,
    RenderClock clock,
  ) {
    const d = RenderDebug.off;
    const tm = RenderDebug.time;
    if (!d('sky')) tm('sky', () => _drawSky(canvas, size, game, cam));
    if (!d('clouds')) tm('clouds', () => _drawClouds(canvas, game, cam, art));
    if (!d('far')) tm('far', () => _drawFarShore(canvas, game, cam));
    if (!d('ground')) tm('ground', () => _drawGround(canvas, game, cam, art));
    if (!d('fort')) {
      tm('fort', () {
        _drawFlagpole(canvas, game, cam, art);
        _drawBricks(canvas, game, cam, art);
        _drawRampart(canvas, game, cam, art);
        _drawPlayerCannon(canvas, game, cam, art);
        _drawFortGuns(canvas, game, cam, art);
      });
    }
    if (!d('ships')) tm('ships', () => _drawShips(canvas, game, cam, art, clock));
    tm('balls', () => _drawBalls(canvas, game, cam, art, clock));
    if (!d('particles')) {
      tm('glow', () => _drawFireGlow(canvas, game, cam));
      tm('partB', () => _drawParticles(canvas, game, cam, art, front: false));
    }
    if (!d('water')) tm('water', () => _drawWaterMasked(canvas, size, game, cam, art));
    if (!d('particles')) tm('partF', () => _drawParticles(canvas, game, cam, art, front: true));
    tm('fog', () => _drawFog(canvas, size, game, cam));
  }

  // render.js: drawSky
  void _drawSky(Canvas canvas, Size size, Game game, BattleCamera cam) {
    _skyArt.drawBackground(canvas, size, game.cfg, cam);
  }

  // render.js: drawClouds
  void _drawClouds(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    _skyArt.drawClouds(canvas, game.cfg, cam, art, game.physics.time);
  }

  // render.js: drawFarShore (ground.js: drawFarShore)
  void _drawFarShore(Canvas canvas, Game game, BattleCamera cam) {
    final cfg = game.cfg;
    drawFarShore(canvas, cam, cfg, seedOf(game.level?.id ?? 'menu'), cfg.weather.fog);
  }

  // render.js: drawGround (ground.js: draw)
  void _drawGround(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    final cfg = game.cfg;
    if (cfg.scene.isEmpty) return;
    final ground = art.ground;
    if (ground != null) {
      drawGround(canvas, cam, ground);
      return;
    }
    // Земля ещё не готова — плоская заливка, чтобы не было дыры.
    final pts = game.entities.groundPoints();
    if (pts.isEmpty) return;
    final bottomY = cam.minY - 1;
    final path = Path()..moveTo(cam.sx(cam.minX - 1), cam.sy(bottomY));
    path.lineTo(cam.sx(cam.minX - 1), cam.sy(pts.first.y));
    for (final v in pts) {
      path.lineTo(cam.sx(v.x), cam.sy(v.y));
    }
    path
      ..lineTo(cam.sx(math.max(cam.maxX + 1, pts.last.x)), cam.sy(pts.last.y))
      ..lineTo(cam.sx(math.max(cam.maxX + 1, pts.last.x)), cam.sy(bottomY))
      ..close();
    canvas.drawPath(path, _ground);
  }

  // render.js: drawFlagpole
  void _drawFlagpole(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    drawFlagpole(canvas, cam, game.cfg, game.physics.time, dpr: art.dpr);
  }

  // render.js: draw — for (const b of game.fortress) if (b.alive) drawBrick(b)
  void _drawBricks(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    for (final b in game.fortress) {
      if (b.alive) drawBrick(canvas, cam, game, b, dpr: art.dpr);
    }
  }

  // render.js: drawRampart
  void _drawRampart(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    final r = game.rampart;
    if (r != null) drawRampart(canvas, cam, game.cfg, r, dpr: art.dpr);
  }

  // render.js: drawPlayerCannon
  void _drawPlayerCannon(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    final c = game.cannon;
    if (c != null) drawPlayerCannon(canvas, cam, game, c, dpr: art.dpr);
  }

  // render.js: drawFortGuns — только живые
  void _drawFortGuns(Canvas canvas, Game game, BattleCamera cam, SceneArt art) {
    for (final g in game.fortGuns) {
      drawFortGun(canvas, cam, game, g, dpr: art.dpr);
    }
  }

  // render.js: drawShip (пушки корабля — через крюк в drawShip, как в вебе)
  void _drawShips(Canvas canvas, Game game, BattleCamera cam, SceneArt art, RenderClock clock) {
    for (final ship in game.ships) {
      drawShip(
        canvas,
        cam,
        game,
        ship,
        clock,
        dpr: art.dpr,
        drawGuns: () => drawShipGuns(canvas, cam, game, ship, dpr: art.dpr),
      );
    }
  }

  // render.js: drawBalls
  void _drawBalls(Canvas canvas, Game game, BattleCamera cam, SceneArt art, RenderClock clock) {
    for (final b in game.balls) {
      if (b.alive) drawBall(canvas, cam, game, b, clock, dpr: art.dpr);
    }
  }

  // render.js: drawFireGlow
  void _drawFireGlow(Canvas canvas, Game game, BattleCamera cam) {
    _particleArt.drawFireGlow(canvas, cam, game);
  }

  // render.js: drawParticles (задние — до воды, передние — после)
  void _drawParticles(
    Canvas canvas,
    Game game,
    BattleCamera cam,
    SceneArt art, {
    required bool front,
  }) {
    _particleArt.drawParticles(canvas, cam, game, SharedArt.current, water, art.dpr, front: front);
  }

  /// Вода и её возмущения: [WaterArt.waterRipple] нужен частицам воды (пена, капли).
  final WaterArt water = WaterArt();

  // render.js: drawWaterMasked — вода под маской земли (ground.js: clipOutsideGround)
  void _drawWaterMasked(
    Canvas canvas,
    Size size,
    Game game,
    BattleCamera cam,
    SceneArt art,
  ) {
    final clip = groundClipPath(cam, art);
    canvas.save();
    if (clip != null && !RenderDebug.off('wclip')) canvas.clipPath(clip);
    water.dpr = art.dpr;
    water.drawWater(canvas, cam, game, SharedArt.current);
    canvas.restore();
  }

  // render.js: drawFog
  void _drawFog(Canvas canvas, Size size, Game game, BattleCamera cam) {
    _skyArt.drawFog(canvas, size, game.cfg, cam);
  }

}
