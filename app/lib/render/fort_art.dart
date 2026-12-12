/// Рисунок крепости и боя вне кораблей (`js/render.js`): земляной вал, флагшток, пушка игрока с полосой
/// ремонта и траекторией, пушка поддержки, ядра. Толщины линий веб считает в физических px — здесь
/// `max(min, k·scale·dpr) / dpr`.
///
/// [drawFlagpole] и [drawRampart] работают без `Game` — только из `cfg`, камеры и времени
/// (их зовёт и фон меню).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';

import '../battle/camera.dart';
import 'bake/ground_bake.dart' show palOf;
import 'battle_renderer.dart' show RenderClock;
import 'flags.dart';
import 'gun_art.dart';

/// Толщина линии `max(min, k·s)` физических px веба — в логических.
double _lw(double min, double k, double s, double dpr) => math.max(min, k * s * dpr) / dpr;

ui.Paint _fillP(ui.Color c) => ui.Paint()..color = c;
ui.Paint _strokeP(ui.Color c, double w) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..color = c
  ..strokeWidth = w;

final Map<String, ui.Color> _hexCache = {};

ui.Color _hex(String s) => _hexCache.putIfAbsent(s, () {
  final h = s.startsWith('#') ? s.substring(1) : s;
  return ui.Color(0xFF000000 | (int.tryParse(h, radix: 16) ?? 0xFFFFFF));
});

// ---------------------------------------------------------------------------------------------------------
// Вал и флагшток

/// render.js: drawRampart — насыпь с дёрном на гребне; на высшем уровне — фашины по откосу.
void drawRampart(ui.Canvas canvas, BattleCamera cam, GameConfig cfg, Rampart r, {double dpr = 2}) {
  final s = cam.scale;
  final gr = palOf(cfg.shore.kind).grass;
  final grass = ui.Color.fromARGB(255, gr[0].round(), gr[1].round(), gr[2].round());
  final v = r.verts;
  final body = ui.Path();
  for (var i = 0; i < v.length; i++) {
    i > 0 ? body.lineTo(cam.sx(v[i].x), cam.sy(v[i].y)) : body.moveTo(cam.sx(v[i].x), cam.sy(v[i].y));
  }
  body.close();
  canvas.drawPath(body, _fillP(const ui.Color(0xFF7A6848)));
  // Слои утрамбованной земли
  final h = v[2].y - v[0].y;
  final layers = ui.Path();
  for (var k = 0.25; k < 1; k += 0.25) {
    final y = v[0].y + h * k, xr = v[1].x + (v[2].x - v[1].x) * k;
    layers
      ..moveTo(cam.sx(v[0].x), cam.sy(y))
      ..lineTo(cam.sx(xr - 0.05), cam.sy(y));
  }
  canvas.drawPath(layers, _strokeP(const ui.Color.fromRGBO(60, 45, 25, 0.35), 1.5 / dpr));
  // Дёрн на гребне и по откосу
  final turf = ui.Path()
    ..moveTo(cam.sx(v[3].x), cam.sy(v[3].y))
    ..lineTo(cam.sx(v[2].x), cam.sy(v[2].y))
    ..lineTo(cam.sx(v[1].x), cam.sy(v[1].y));
  canvas.drawPath(turf, _strokeP(grass, 0.12 * s));
  if (r.level >= cfg.rampart.fascines) {
    // Фашины — круглые связки хвороста рядами вдоль откоса
    final n = math.max(3, (h / 0.32).round());
    final fill = _fillP(const ui.Color(0xFF6B4A2A));
    final line = _strokeP(const ui.Color(0xFF3E2A16), 1 / dpr);
    for (var i = 0; i < n; i++) {
      final k = (i + 0.5) / n, x = v[1].x + (v[2].x - v[1].x) * k - 0.12, y = v[1].y + h * k;
      canvas.drawCircle(cam.p(x, y), 0.15 * s, fill);
      canvas.drawCircle(cam.p(x, y), 0.08 * s, line);
    }
  }
}

/// render.js: drawFlagpole — флагшток за батареей с крепостным флагом (гюйсом); в `harbour` его нет.
/// [t] — время для волны флага (`game.physics.time`; в меню — любые секунды).
void drawFlagpole(ui.Canvas canvas, BattleCamera cam, GameConfig cfg, double t, {double dpr = 2}) {
  if (cfg.scene == 'harbour') return;
  final s = cam.scale, F = cfg.flagpole;
  canvas.drawLine(
    cam.p(F.x, cfg.shore.topY),
    cam.p(F.x, F.top),
    _strokeP(const ui.Color(0xFF3B2B1D), _lw(2, 0.12, s, dpr)),
  );
  canvas.drawCircle(cam.p(F.x, F.top + 0.1), 0.13 * s, _fillP(const ui.Color(0xFFC8A24A)));
  Flags.draw(canvas, cam, 'jack', F.x + 0.06, F.top - 0.1, 0, F.flagW, F.flagW * 2 / 3, 0, t);
}

// ---------------------------------------------------------------------------------------------------------
// Пушки

/// Полоса хода ремонта (пушка игрока и выбитая пушка корабля).
void _repairBar(ui.Canvas canvas, double x, double y, double bw, double bh, double done, double s, double dpr) {
  final bx = x - bw / 2;
  canvas.drawRect(ui.Rect.fromLTWH(bx, y, bw, bh), _fillP(const ui.Color.fromRGBO(0, 0, 0, 0.55)));
  canvas.drawRect(ui.Rect.fromLTWH(bx, y, bw * done, bh), _fillP(const ui.Color(0xFFF0B040)));
  canvas.drawRect(
    ui.Rect.fromLTWH(bx, y, bw, bh),
    _strokeP(const ui.Color.fromRGBO(255, 255, 255, 0.6), _lw(1, 0.02, s, dpr)),
  );
}

/// render.js: drawPlayerCannon — пушка на крепостном лафете (на корабле — та же рама на палубе),
/// траектория, полоса ремонта.
void drawPlayerCannon(ui.Canvas canvas, BattleCamera cam, Game game, PlayerCannon c, {double dpr = 2}) {
  final host = c.host;
  if (host != null && !host.alive && host.deadTime > 3) return; // корабль на дне
  final cfg = game.cfg, s = cam.scale;
  final a = c.angle * math.pi / 180;
  if (c.hp > 0) _drawTrajectory(canvas, cam, game, c, a, dpr);
  // Разбитая пушка: ствол сбит на лафет и уткнулся вниз, над ней — ход ремонта
  final broken = c.repair > 0;
  GunArt.draw(
    canvas,
    s,
    GunDrawOpts(
      sx: cam.sx(c.pivot.x),
      sy: cam.sy(c.pivot.y),
      frame: host != null ? host.hull.angle : 0,
      face: 1,
      H: host != null ? c.local!.y - host.hh : c.pivot.y - cfg.shore.topY,
      carriage: 'fortress',
      barrel: GunBarrel(prof: 'long', fwd: cfg.playerCannon.barrelLength, back: 0.6, D: 0.38),
      angle: a,
      recoil: c.recoil,
      iron: broken ? GunArt.ironBroken : GunArt.iron,
      wood: GunArt.woodFort,
      broken: broken ? 'tilt' : null,
    ),
    dpr: dpr,
  );
  if (broken) {
    final done = 1 - c.repair / c.repairTotal;
    _repairBar(canvas, cam.sx(c.pivot.x), cam.sy(c.pivot.y + 1.0), 1.4 * s, 0.16 * s, done, s, dpr);
  }
}

/// render.js: drawFortGun — бронзовый единорог на полевом лафете; лафет стоит на теле пушки и падает с ним.
void drawFortGun(ui.Canvas canvas, BattleCamera cam, Game game, FortGun g, {double dpr = 2}) {
  if (!g.alive) return;
  final pv = game.entities.fortGunPivot(g);
  GunArt.draw(
    canvas,
    cam.scale,
    GunDrawOpts(
      sx: cam.sx(pv.x),
      sy: cam.sy(pv.y),
      frame: g.body.angle,
      face: 1,
      H: g.pivotLocal.y + g.hh,
      carriage: 'field',
      barrel: GunBarrel(prof: 'licorne', fwd: game.cfg.fortGuns.barrelLength, back: 0.42, D: 0.3, dolphin: true),
      angle: g.angle,
      recoil: g.recoil,
      iron: GunArt.bronze,
      wood: GunArt.woodFort,
    ),
    dpr: dpr,
  );
}

/// render.js: drawShip (:582-607) — пушки корабля; зовётся из крюка `drawGuns` в `drawShip`.
/// Бомбическая пушка на салазках; выбитая — обломки, ствол лежит на салазках, пока её чинят.
void drawShipGuns(ui.Canvas canvas, BattleCamera cam, Game game, Ship sh, {double dpr = 2}) {
  final s = cam.scale, k = sh.T.scale;
  for (final gun in sh.cannons) {
    final cw = game.entities.cannonWorld(sh, gun);
    // Повреждённая пушка рыжеет от окалины
    final dmg = 1 - gun.hp / gun.maxHp;
    // Каналы зажаты в 0..255, как браузер клампит rgb(): hp может уйти в минус, и dmg > 1
    int ch(double v) => v.toInt().clamp(0, 255);
    final barrelColor = ui.Color.fromARGB(255, ch(36 + dmg * 90), ch(39 + dmg * 30), ch(43 - dmg * 20));
    GunArt.draw(
      canvas,
      s,
      GunDrawOpts(
        sx: cam.sx(cw.x),
        sy: cam.sy(cw.y),
        frame: sh.hull.angle,
        face: sh.facing,
        H: gun.local.y - sh.hh,
        carriage: 'slide',
        stretch: 1.4,
        barrel: GunBarrel(prof: 'shell', fwd: 0.9 * k, back: 0.33 * k, D: 0.29 * k),
        angle: cw.angle,
        recoil: gun.recoil,
        iron: barrelColor,
        wood: GunArt.woodShip,
        broken: gun.alive ? null : 'wreck',
      ),
      dpr: dpr,
    );
    // Ход ремонта выбитой пушки
    if (!gun.alive && sh.alive && gun.repairTotal > 0) {
      final done = 1 - math.max(0.0, gun.repair) / gun.repairTotal;
      _repairBar(canvas, cam.sx(cw.x), cam.sy(cw.y + 0.75), 0.9 * s, 0.12 * s, done, s, dpr);
    }
  }
}

// ---------------------------------------------------------------------------------------------------------
// Траектория

/// render.js: drawTrajectory — предпросмотр той же баллистики, что у настоящего ядра.
/// Длина — `cfg.playerCannon.trajectoryPreview` (доля полёта; 1 — до падения).
void _drawTrajectory(ui.Canvas canvas, BattleCamera cam, Game game, PlayerCannon c, double a, double dpr) {
  final cfg = game.cfg, s = cam.scale;
  final ball = cfg.balls[c.ballType];
  if (ball == null) return;
  final L = cfg.playerCannon.barrelLength;
  final k = game.dragK('player', c.ballType);
  final v = cfg.powderSpeed[c.powder] * ball.speedMul;
  final x = c.pivot.x + math.cos(a) * L, y = c.pivot.y + math.sin(a) * L;
  final pts = <double>[]; // x, y подряд
  double? hitX, hitY;
  game.ballistics.flyArc(x, y, math.cos(a) * v, math.sin(a) * v, k, (px, py, vx, vy, t) {
    if (px > cfg.world.width + 1) return true;
    final floor = math.max(game.terrain.groundY(px), game.physics.waterY(px));
    if (py < floor) {
      hitX = px;
      hitY = floor;
      return true;
    }
    pts
      ..add(px)
      ..add(py);
    return false;
  }, 8);
  final frac = cfg.playerCannon.trajectoryPreview;
  final n = (pts.length / 2 * frac).floor();
  if (frac < 1) hitX = null;
  final ready = c.reload <= 0;
  final dot = _fillP(const ui.Color(0xFFFFFFFF));
  final r = _lw(1.5, 0.07, s, dpr);
  for (var i = 0; i < n; i += 6) {
    final alpha = (ready ? 0.85 : 0.35) * (1 - (i / n) * (frac < 1 ? 1 : 0.5));
    dot.color = ui.Color.fromRGBO(255, 255, 255, alpha);
    canvas.drawCircle(cam.p(pts[2 * i], pts[2 * i + 1]), r, dot);
  }
  if (hitX != null) {
    final cr = 0.3 * s, hx = cam.sx(hitX!), hy = cam.sy(hitY!);
    canvas.drawPath(
      ui.Path()
        ..moveTo(hx - cr, hy)
        ..lineTo(hx + cr, hy)
        ..moveTo(hx, hy - cr)
        ..lineTo(hx, hy + cr),
      _strokeP(ui.Color.fromRGBO(255, 255, 255, ready ? 0.8 : 0.35), _lw(1, 0.05, s, dpr)),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------
// Ядра

/// render.js: drawBall — калёное светится, пока не остыло; осколок — квадрат; у бомбы горит трубка.
void drawBall(ui.Canvas canvas, BattleCamera cam, Game game, Ball b, RenderClock clock, {double dpr = 2}) {
  final s = cam.scale, B = b.B;
  final p = b.body.position, c = cam.p(p.x, p.y);
  final ga = b.fade ?? 1.0; // ядро, которое выбрасывают, бледнеет
  ui.Color al(ui.Color col) => ga == 1 ? col : col.withValues(alpha: col.a * ga);
  var color = _hex(B.color);
  // Калёное ядро светится, пока не остыло, и темнеет до чугунного
  if (B.ignite == true) {
    final k = b.heat;
    color = ui.Color.fromARGB(255, (43 + 207 * k).toInt(), (43 + 77 * k).toInt(), (43 - 13 * k).toInt());
    if (k > 0) {
      final r = B.radius * s * 2.6;
      final g = ui.Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [al(ui.Color.fromRGBO(255, 140, 40, 0.5 * k)), al(const ui.Color.fromRGBO(255, 80, 0, 0))],
          const [0, 1],
        );
      canvas.drawCircle(c, r, g);
    }
  }
  if (B.shard == true) {
    // осколок — повёрнутый квадратик
    final h = B.radius * s;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-b.body.angle);
    canvas.drawRect(ui.Rect.fromLTWH(-h, -h, 2 * h, 2 * h), _fillP(al(color)));
    canvas.restore();
    return;
  }
  final rad = B.radius * s;
  canvas.drawCircle(c, rad, _fillP(al(color)));
  final edge = _strokeP(al(const ui.Color.fromRGBO(255, 255, 255, 0.45)), _lw(1, 0.025, s, dpr));
  // Бомба: горящая трубка (Game.fuseVisible) — искра сверху. В вебе beginPath искры сбрасывает путь ядра,
  // и белая обводка ниже ложится на круг искры, а не на ядро — повторяем.
  if (game.fuseVisible(b)) {
    final f = cam.p(p.x, p.y + B.radius * 1.05);
    final r = _lw(2, 0.06, s, dpr) * (0.8 + clock.rnd.nextDouble() * 0.5);
    canvas.drawCircle(f, r, _fillP(al(const ui.Color.fromRGBO(255, 200, 90, 0.9))));
    canvas.drawCircle(f, r, edge);
  } else {
    canvas.drawCircle(c, rad, edge);
  }
  canvas.drawCircle(
    cam.p(p.x - B.radius * 0.3, p.y + B.radius * 0.3),
    B.radius * 0.35 * s,
    _fillP(al(const ui.Color.fromRGBO(255, 255, 255, 0.25))),
  );
}
