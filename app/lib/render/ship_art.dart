/// Рисунок кораблей и кирпичей (`js/render.js:130-253, 343-651`): силуэт с седловатостью, трюм разрезом,
/// порты, бак и ют, руль, пробоины, вода в трюме, мачты с реями, шлюпка, бушприт, труба и колесо парохода,
/// отсвет очагов, флаг, полосы воды/HP/команды и подпись «отходит».
///
/// Локальные координаты — метры × `cam.scale`, ось Y вниз (в вебе `−y·s`). Толщины линий веб считает
/// в физических px, здесь — в логических: `max(1, k·scale·dpr) / dpr`, `dpr` — как у `SceneArt.dpr`.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/painting.dart' show FontStyle, TextDirection, TextPainter, TextSpan, TextStyle;
import 'package:forge2d/forge2d.dart' show Vector2;

import '../battle/camera.dart';
import 'battle_renderer.dart' show RenderClock;
import 'flags.dart';

// render.js: shipColors — окраска корпусов до сверки с источниками прежняя
const _cHull = ui.Color(0xFF6E4526);
const _cHullDead = ui.Color(0xFF4B3220);
const _cTrim = ui.Color(0xFFC8A24A);
const _cPort = ui.Color(0xFF1D120A);
const _cWindow = ui.Color(0xFFE8D9A0);

final ui.Paint _fill = ui.Paint();
final ui.Paint _line = ui.Paint()..style = ui.PaintingStyle.stroke;

ui.Paint _f(ui.Color c, [double ga = 1]) => _fill..color = ga == 1 ? c : c.withValues(alpha: c.a * ga);

ui.Paint _s(ui.Color c, double w, [double ga = 1]) => _line
  ..color = ga == 1 ? c : c.withValues(alpha: c.a * ga)
  ..strokeWidth = w;

/// Толщина линии `max(1, k·s)` физических px веба — в логических.
double _lw(double k, double s, double dpr) => math.max(1.0, k * s * dpr) / dpr;

/// render.js: rgb
ui.Color _rgb(List<double> c, double k, [double a = 1]) => ui.Color.fromRGBO(
  math.min(255, c[0] * k).toInt(),
  math.min(255, c[1] * k).toInt(),
  math.min(255, c[2] * k).toInt(),
  a,
);

// ---------------------------------------------------------------------------------------------------------
// Пути, зависящие только от типа корабля и масштаба

class _HullPaths {
  final ui.Path hull = ui.Path();
  final ui.Path planks = ui.Path();
  final ui.Path hold = ui.Path();
  final ui.Path frames = ui.Path();
  final List<ui.Rect> planshir = [];
  ui.Rect portBand = ui.Rect.zero;
  final ui.Path ports = ui.Path();
  final ui.Path railFillL = ui.Path(), railFillR = ui.Path();
  final ui.Path railLineL = ui.Path(), railLineR = ui.Path();
  final ui.Path windows = ui.Path();
  final ui.Path rudder = ui.Path();
}

final Map<String, _HullPaths> _hullCache = {};
double _hullCacheScale = double.nan;

/// Геометрия корпуса зависит только от типа (`verts`, `wall`, `halfWidthAt` — из `T` и `T.scale`) и масштаба камеры;
/// при смене масштаба (другой экран, поворот) старые пути не нужны — кэш сбрасывается.
_HullPaths _hullPaths(Ship sh, double s) {
  if (s != _hullCacheScale) {
    _hullCache.clear();
    _hullCacheScale = s;
  }
  return _hullCache.putIfAbsent('${sh.type}|${sh.T.scale}', () => _buildHull(sh, s));
}

_HullPaths _buildHull(Ship sh, double s) {
  final h = _HullPaths();
  final K = sh.T.scale;
  final hh = sh.verts[2].y, hw = sh.verts[2].x, bw = sh.verts[1].x;
  final W = sh.halfWidthAt;
  // Силуэт: киль, транец, борт с седловатостью (ют и бак приподняты), скруглённый форштевень
  h.hull
    ..moveTo(-bw * s, hh * s)
    ..lineTo(bw * s, hh * s)
    ..lineTo(hw * s, -(hh + 0.15 * K) * s)
    ..quadraticBezierTo(0, -(hh - 0.08 * K) * s, -hw * s, -(hh + 0.12 * K) * s)
    ..quadraticBezierTo((-hw - 0.1 * K) * s, hh * 0.2 * s, -bw * s, hh * s)
    ..close();
  // Доски обшивки
  for (var k = 1; k < 4; k++) {
    final y = -hh + (2 * hh) * k / 4;
    final t = (y + hh) / (2 * hh);
    final half = sh.verts[1].x + (sh.verts[2].x - sh.verts[1].x) * t;
    h.planks
      ..moveTo(-half * s, -y * s)
      ..lineTo(half * s, -y * s);
  }
  // Трюм (корпус открыт сверху): разрезом
  final t = sh.wall, y1 = -hh + t;
  h.hold
    ..moveTo((-W(y1) + t) * s, -y1 * s)
    ..lineTo((W(y1) - t) * s, -y1 * s)
    ..lineTo((W(hh) - t) * s, -hh * s)
    ..lineTo((-W(hh) + t) * s, -hh * s)
    ..close();
  // Шпангоуты внутри
  for (var k = 1; k < 6; k++) {
    final x = -W(hh) + t + (2 * (W(hh) - t)) * k / 6;
    h.frames
      ..moveTo(x * s, -hh * s)
      ..lineTo(x * 0.85 * s, -y1 * s);
  }
  // Планширь — только по верху бортов
  h.planshir
    ..add(ui.Rect.fromLTWH(-W(hh) * s, -hh * s, t * s, 0.1 * s))
    ..add(ui.Rect.fromLTWH((W(hh) - t) * s, -hh * s, t * s, 0.1 * s));
  if (sh.T.shieldCols != null) return h; // плот-мишень — только контур корпуса

  // Полоса портов с квадратными портами
  final py0 = hh - 0.38 * K, py1 = hh - 0.22 * K, pHalf = W((py0 + py1) / 2) - 0.1 * K;
  h.portBand = ui.Rect.fromLTWH(-pHalf * s, -py1 * s, 2 * pHalf * s, (py1 - py0) * s);
  final pw = 0.12 * K, pStep = 0.5 * K, pCount = math.max(1, (2 * pHalf / pStep).floor());
  for (var i = 0; i < pCount; i++) {
    final cx = (i - (pCount - 1) / 2) * pStep, cy = (py0 + py1) / 2;
    h.ports.addRect(ui.Rect.fromLTWH((cx - pw / 2) * s, -(cy + pw / 2) * s, pw * s, pw * s));
  }
  // Бак и ют: фальшборт по линии седловатости
  double sheer(double x) {
    final u = (1 - x / hw) / 2, v = 1 - u;
    return v * v * (hh + 0.15 * K) + 2 * u * v * (hh - 0.08 * K) + u * u * (hh + 0.12 * K);
  }

  void rail(double x0, double x1, ui.Path fill, ui.Path line) {
    const n = 6;
    fill.moveTo(x0 * s, -hh * s);
    for (var i = 0; i <= n; i++) {
      final x = x0 + (x1 - x0) * i / n;
      fill.lineTo(x * s, -sheer(x) * s);
    }
    fill
      ..lineTo(x1 * s, -hh * s)
      ..close();
    for (var i = 0; i <= n; i++) {
      final x = x0 + (x1 - x0) * i / n;
      i > 0 ? line.lineTo(x * s, -sheer(x) * s) : line.moveTo(x * s, -sheer(x) * s);
    }
  }

  rail(-hw, -hw + 0.9 * K, h.railFillL, h.railLineL);
  rail(hw - 1.2 * K, hw, h.railFillR, h.railLineR);
  // Кормовые окна под ютом
  for (var i = 0; i < 2; i++) {
    h.windows.addRect(
      ui.Rect.fromLTWH((hw - 0.3 * K - i * 0.2 * K) * s, -(hh - 0.14 * K + 0.1 * K) * s, 0.12 * K * s, 0.1 * K * s),
    );
  }
  // Руль у кормовой кромки днища
  final ry = -hh + 0.5 * K, rx = W(ry);
  h.rudder
    ..moveTo(bw * s, hh * s)
    ..lineTo((bw - 0.12 * K) * s, hh * s)
    ..lineTo((rx - 0.1 * K) * s, -ry * s)
    ..lineTo(rx * s, -ry * s)
    ..close();
  return h;
}

// ---------------------------------------------------------------------------------------------------------
// Кирпичи и их украшения

/// render.js: drawBrick — кирпич крепости или доска корабля (цвет — по материалу из `cfg.brick`).
void drawBrick(ui.Canvas canvas, BattleCamera cam, Game game, Brick b, {double dpr = 2}) {
  final s = cam.scale;
  final p = b.body.position, a = b.body.angle;
  final dmg = 1 - b.hp / b.maxHp;
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  final w = b.w * s, h = b.h * s;
  final cb = game.cfg.brick;
  final base = identical(b.material, game.physics.cfg.brick.stone) ? cb.stone.color : cb.wood.color;
  final rect = ui.Rect.fromLTWH(-w / 2, -h / 2, w, h);
  canvas.drawRect(rect, _f(_rgb(base, b.shade * (1 - dmg * 0.45))));
  canvas.drawRect(rect, _s(const ui.Color.fromRGBO(40, 30, 20, 0.55), _lw(0.03, s, dpr)));
  // Трещины
  if (dmg > 0.25) {
    final cr = ui.Path()
      ..moveTo(-w * 0.3, -h / 2)
      ..lineTo(-w * 0.05, 0)
      ..lineTo(-w * 0.15, h / 2);
    if (dmg > 0.55) {
      cr
        ..moveTo(w * 0.35, -h / 2)
        ..lineTo(w * 0.1, h * 0.1)
        ..lineTo(w * 0.3, h / 2);
    }
    canvas.drawPath(cr, _s(const ui.Color.fromRGBO(30, 20, 10, 0.7), _lw(0.03, s, dpr)));
  }
  canvas.restore();
}

/// render.js: drawYard — рея у верха секции мачты и свёрнутый под ней парус
void drawYard(ui.Canvas canvas, BattleCamera cam, Brick b, double K, {double dpr = 2}) {
  final s = cam.scale;
  final p = b.body.position, a = b.body.angle;
  final len = (1.5 - 0.35 * (b.section ?? 0)) * K * s;
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  final top = -b.h * s / 2;
  canvas.drawRect(ui.Rect.fromLTWH(-len * 0.45, top, len * 0.9, 0.06 * s), _f(const ui.Color(0xFFD8CFB8)));
  canvas.drawLine(ui.Offset(-len / 2, top), ui.Offset(len / 2, top), _s(const ui.Color(0xFF3A2A18), _lw(0.05, s, dpr)));
  canvas.restore();
}

/// render.js: drawBoat — шлюпка на борту: трапеция шире сверху, светлая планка по борту
void drawBoat(ui.Canvas canvas, BattleCamera cam, Brick b, {double dpr = 2}) {
  final s = cam.scale;
  final p = b.body.position, a = b.body.angle;
  final dmg = 1 - b.hp / b.maxHp;
  final w = b.w * s, h = b.h * s;
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  final path = ui.Path()
    ..moveTo(-w / 2, -h / 2)
    ..lineTo(w / 2, -h / 2)
    ..lineTo(0.35 * w, h / 2)
    ..lineTo(-0.35 * w, h / 2)
    ..close();
  canvas.drawPath(path, _f(const ui.Color(0xFF8A5A32)));
  canvas.drawPath(path, _f(ui.Color.fromRGBO(0, 0, 0, dmg * 0.45)));
  canvas.drawRect(ui.Rect.fromLTWH(-w / 2, -h / 2, w, math.max(1.0 / dpr, 0.04 * s)), _f(_cTrim));
  canvas.drawPath(path, _s(const ui.Color.fromRGBO(40, 30, 20, 0.55), _lw(0.03, s, dpr)));
  canvas.restore();
}

/// render.js: drawBowsprit — у корпуса полная высота доски, к носу — половина
void drawBowsprit(ui.Canvas canvas, BattleCamera cam, Game game, Brick b, {double dpr = 2}) {
  final s = cam.scale;
  final p = b.body.position, a = b.body.angle;
  final dmg = 1 - b.hp / b.maxHp;
  final w = b.w * s, h = b.h * s;
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  final owner = b.owner;
  if (owner is Ship && owner.facing == 1) canvas.scale(-1, 1);
  final path = ui.Path()
    ..moveTo(-w / 2, -h / 4)
    ..lineTo(w / 2, -h / 2)
    ..lineTo(w / 2, h / 2)
    ..lineTo(-w / 2, h / 4)
    ..close();
  final cb = game.cfg.brick;
  final base = identical(b.material, game.physics.cfg.brick.stone) ? cb.stone.color : cb.wood.color;
  canvas.drawPath(path, _f(_rgb(base, b.shade * (1 - dmg * 0.45))));
  canvas.drawPath(path, _s(const ui.Color.fromRGBO(40, 30, 20, 0.55), _lw(0.03, s, dpr)));
  canvas.restore();
}

/// render.js: drawFunnel — труба парохода над колесом (только рисунок)
void drawFunnel(ui.Canvas canvas, BattleCamera cam, Ship sh) {
  final F = sh.T.funnel;
  if (F == null) return;
  final s = cam.scale, k = sh.T.scale;
  final p = sh.hull.position, a = sh.hull.angle;
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  final x = F.x * k * s, w = F.w * k * s, y0 = -sh.hh * s, h = F.h * k * s;
  canvas.drawRect(ui.Rect.fromLTWH(x - w / 2, y0 - h, w, h), _f(sh.alive ? const ui.Color(0xFF2A2A2C) : const ui.Color(0xFF1C1C1D)));
  canvas.drawRect(ui.Rect.fromLTWH(x - w / 2, y0 - h + 0.12 * k * s, w, 0.14 * k * s), _f(const ui.Color(0xFF8A2A20))); // красный поясок
  canvas.drawRect(ui.Rect.fromLTWH(x - w * 0.6, y0 - h, w * 1.2, 0.08 * k * s), _f(const ui.Color(0xFF111111)));
  canvas.restore();
}

/// render.js: drawWheel — гребное колесо в полукруглом кожухе; разбитое — без кожуха, с обломанными плицами
void drawWheel(ui.Canvas canvas, BattleCamera cam, Ship sh, {double dpr = 2}) {
  final w = sh.wheel;
  if (w == null) return;
  final s = cam.scale;
  final c = sh.hull.worldPoint(Vector2(w.local.x, w.local.y)), a = sh.hull.angle;
  final r = w.r * s;
  canvas.save();
  canvas.translate(cam.sx(c.x), cam.sy(c.y));
  canvas.rotate(-a);
  final lw = _lw(0.05, s, dpr);
  final rim = w.alive ? const ui.Color(0xFF3B2412) : const ui.Color(0xFF24170C);
  // Обод и спицы с плицами
  canvas.drawCircle(ui.Offset.zero, r * 0.92, _s(rim, lw));
  const n = 10;
  for (var i = 0; i < n; i++) {
    if (!w.alive && i % 3 != 0) continue; // у разбитого колеса уцелели лишь несколько плиц
    final ang = w.angle + i * math.pi * 2 / n; // идёт влево — вращается против часовой
    final cx = math.cos(ang), cy = math.sin(ang);
    canvas.drawLine(ui.Offset.zero, ui.Offset(cx * r, cy * r), _s(rim, lw));
    canvas.save();
    canvas.translate(cx * r * 0.85, cy * r * 0.85);
    canvas.rotate(ang);
    canvas.drawRect(
      ui.Rect.fromLTWH(-r * 0.15, -r * 0.08, r * 0.3, r * 0.16),
      _f(w.alive ? const ui.Color(0xFF5A3A1F) : const ui.Color(0xFF33220F)),
    );
    canvas.restore();
  }
  canvas.drawCircle(ui.Offset.zero, r * 0.12, _f(const ui.Color(0xFF222222)));
  // Кожух над колесом: пока цел; повреждённый темнеет
  if (w.alive) {
    final dmg = 1 - w.hp / w.maxHp;
    final cover = ui.Path()
      ..arcTo(ui.Rect.fromCircle(center: ui.Offset.zero, radius: r * 1.08), math.pi, math.pi, true)
      ..lineTo(r * 1.08, 0)
      ..lineTo(r * 0.95, 0)
      ..arcTo(ui.Rect.fromCircle(center: ui.Offset.zero, radius: r * 0.95), 0, -math.pi, false)
      ..close();
    canvas.drawPath(
      cover,
      _f(ui.Color.fromRGBO((120 - dmg * 50).toInt(), (84 - dmg * 35).toInt(), (48 - dmg * 20).toInt(), 1)),
    );
    canvas.drawRect(ui.Rect.fromLTWH(-r * 1.08, -r * 0.04, r * 2.16, r * 0.08), _f(_cTrim));
  }
  canvas.restore();
}

// ---------------------------------------------------------------------------------------------------------
// Корабль

/// render.js: drawShip. [drawGuns] — рисунок пушек корабля (`drawShipGuns` из `fort_art.dart`), вызывается там же,
/// где веб рисует пушки: после флага, до полос.
void drawShip(
  ui.Canvas canvas,
  BattleCamera cam,
  Game game,
  Ship sh,
  RenderClock clock, {
  double dpr = 2,
  void Function()? drawGuns,
}) {
  final s = cam.scale;
  final p = sh.hull.position, a = sh.hull.angle;
  final fx = sh.facing == 1 ? -1.0 : 1.0; // корабль носом вправо — рисунок корпуса зеркально
  final K = sh.T.scale;
  final hh = sh.verts[2].y;
  final hp = _hullPaths(sh, s);
  final colHull = sh.alive ? _cHull : _cHullDead;

  // Корпус
  canvas.save();
  canvas.translate(cam.sx(p.x), cam.sy(p.y));
  canvas.rotate(-a);
  if (fx < 0) canvas.scale(-1, 1);
  canvas.drawPath(hp.hull, _f(colHull));
  canvas.drawPath(hp.planks, _s(const ui.Color.fromRGBO(30, 18, 8, 0.5), _lw(0.03, s, dpr)));
  canvas.drawPath(hp.hold, _f(const ui.Color(0xFF4A2E18)));
  canvas.drawPath(hp.frames, _s(const ui.Color.fromRGBO(110, 70, 38, 0.6), _lw(0.03, s, dpr)));
  for (final r in hp.planshir) {
    canvas.drawRect(r, _f(_cTrim));
  }
  // Детали корпуса (у мёртвого корабля — темнее); у плота-мишени их нет
  if (sh.T.shieldCols == null) {
    final ga = sh.alive ? 1.0 : 0.7;
    canvas.drawRect(hp.portBand, _f(_cTrim, ga));
    canvas.drawPath(hp.ports, _f(_cPort, ga));
    for (final side in [(hp.railFillL, hp.railLineL), (hp.railFillR, hp.railLineR)]) {
      canvas.drawPath(side.$1, _f(colHull, ga));
      canvas.drawPath(side.$1, _f(const ui.Color.fromRGBO(255, 255, 255, 0.15), ga));
      canvas.drawPath(side.$2, _s(_cTrim, _lw(0.03 * K, s, dpr), ga));
    }
    canvas.drawPath(hp.windows, _f(_cWindow, ga));
    canvas.drawPath(hp.rudder, _f(_cPort, ga));
  }
  // Пробоины от урона
  final dmg = 1 - sh.hp / sh.maxHp;
  final holes = (dmg * 6).floor();
  for (var i = 0; i < holes; i++) {
    final hx = math.sin(i * 12.9898 + sh.maxHp) * sh.verts[1].x * 0.8;
    final hy = math.cos(i * 7.233) * hh * 0.4;
    canvas.drawCircle(ui.Offset(hx * s, -hy * s), 0.16 * s, _f(_cPort));
  }
  // Пробоины у ватерлинии (затопление): рваная дыра в борту; через неё льёт, пока она под водой
  for (final h in sh.leaks) {
    final cx = h.x * fx * s, cy = -h.y * s;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(0.4);
    canvas.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: 0.34 * s, height: 0.24 * s), _f(const ui.Color(0xFF1A120B)));
    canvas.restore();
    final chips = ui.Path();
    for (var i = 0; i < 6; i++) { // щепа по краю
      final an = i * 1.05 + 0.3, r0 = 0.15 * s, r1 = 0.24 * s;
      chips
        ..moveTo(cx + math.cos(an) * r0, cy + math.sin(an) * r0 * 0.75)
        ..lineTo(cx + math.cos(an) * r1, cy + math.sin(an) * r1 * 0.75);
    }
    canvas.drawPath(chips, _s(const ui.Color(0xFFC9A877), _lw(0.035, s, dpr)));
  }
  canvas.restore();

  // Вода в трюме — горизонтальная, переливается к нижнему борту
  final wp = sh.waterPoly;
  if (wp != null && wp.length > 2) {
    final path = ui.Path();
    for (var i = 0; i < wp.length; i++) {
      i > 0 ? path.lineTo(cam.sx(wp[i].x), cam.sy(wp[i].y)) : path.moveTo(cam.sx(wp[i].x), cam.sy(wp[i].y));
    }
    path.close();
    canvas.drawPath(path, _f(const ui.Color.fromRGBO(50, 120, 165, 0.85)));
    // Поверхность — только пока трюм не залит целиком и она выше уровня моря
    var top = double.negativeInfinity;
    for (final v in wp) {
      top = math.max(top, v.y);
    }
    final surf = [for (final v in wp) if ((v.y - top).abs() < 1e-3) v];
    final full = sh.water >= sh.holdArea * 0.999;
    final midX = surf.isNotEmpty ? (surf.first.x + surf.last.x) / 2 : 0.0;
    if (!full && surf.length >= 2 && top > game.physics.waterY(midX)) {
      canvas.drawLine(
        ui.Offset(cam.sx(surf.first.x), cam.sy(top)),
        ui.Offset(cam.sx(surf.last.x), cam.sy(top)),
        _s(const ui.Color.fromRGBO(210, 240, 255, 0.8), _lw(0.04, s, dpr)),
      );
    }
  }

  if (sh.T.funnel != null) drawFunnel(canvas, cam, sh);
  for (final b in sh.bricks) {
    if (!b.alive) continue;
    if (b.decor == 'boat') {
      drawBoat(canvas, cam, b, dpr: dpr);
    } else if (b.decor == 'bowsprit') {
      drawBowsprit(canvas, cam, game, b, dpr: dpr);
    } else {
      drawBrick(canvas, cam, game, b, dpr: dpr);
      if (b.tag == 'mast') drawYard(canvas, cam, b, K, dpr: dpr);
    }
  }
  if (sh.wheel != null) drawWheel(canvas, cam, sh, dpr: dpr);

  // Очаги пожара: зарево на корпусе
  for (final f in sh.fires) {
    final w = sh.hull.worldPoint(Vector2(f.x, f.y)), r = (0.5 + f.power * 0.9) * s;
    final flick = 0.85 + clock.rnd.nextDouble() * 0.15;
    final k = math.min(1.0, f.power * 2);
    final c = ui.Offset(cam.sx(w.x), cam.sy(w.y));
    _fill.shader = ui.Gradient.radial(
      c,
      r,
      [
        ui.Color.fromRGBO(255, 200, 80, 0.75 * flick * k),
        ui.Color.fromRGBO(240, 90, 20, 0.4 * flick * k),
        const ui.Color.fromRGBO(200, 40, 0, 0),
      ],
      const [0, 0.5, 1],
    );
    _fill.color = const ui.Color(0xFF000000);
    canvas.drawCircle(c, r, _fill);
    _fill.shader = null;
  }

  // Флаг на топе самой высокой мачты: держится за верхнюю секцию и падает вместе с ней
  final fm = sh.flagMast;
  final topSec = fm != null && fm.sections.length > 2 ? fm.sections[2] : null;
  if (topSec != null && topSec.alive) {
    final ang = topSec.body.angle;
    final tp = topSec.body.worldPoint(Vector2(topSec.w / 2, topSec.h / 2));
    final fw = sh.flag == 'uk' ? 1.1 : (sh.flag == 'usa' ? 1.05 : 0.85); // Юнион Джек 1:2, США 10:19, триколор и Андреевский 2:3
    Flags.draw(canvas, cam, sh.flag, tp.x, tp.y, ang, fw * K, 0.55 * K, sh.hull.position.x, game.physics.time);
  }

  drawGuns?.call();
  drawShipBars(canvas, cam, game, sh, clock, dpr: dpr);
}

// ---------------------------------------------------------------------------------------------------------
// Полосы над кораблём

ui.Path _dropPath(double cx, double cy, double r) => ui.Path()
  ..moveTo(cx, cy - 2.2 * r)
  ..quadraticBezierTo(cx + r * 1.1, cy - 0.6 * r, cx + r, cy)
  ..arcTo(ui.Rect.fromCircle(center: ui.Offset(cx, cy), radius: r), 0, math.pi, false)
  ..quadraticBezierTo(cx - r * 1.1, cy - 0.6 * r, cx, cy - 2.2 * r);

TextPainter? _routedFill, _routedStroke;
double _routedSize = 0, _routedStrokeW = 0;

/// render.js: drawShip (:609-650) — вода в трюме и капли пробоин, HP, команда, «отходит».
void drawShipBars(ui.Canvas canvas, BattleCamera cam, Game game, Ship sh, RenderClock clock, {double dpr = 2}) {
  final s = cam.scale;
  final p = sh.hull.position;
  final bx = cam.sx(p.x - 1.5), top = cam.sy(p.y + 4.6 * sh.T.scale);
  const back = ui.Color.fromRGBO(0, 0, 0, 0.5);

  // Полоска воды в трюме (до уровня, при котором корабль тонет) и пробоины — по капле справа от неё
  // (мигает, пока льёт)
  if (sh.alive && (sh.water > 0.01 || sh.leaks.isNotEmpty)) {
    final k = sh.water / (sh.holdArea * game.cfg.flood.sinkFraction);
    final by = top + 0.3 * s;
    canvas.drawRect(ui.Rect.fromLTWH(bx, by, 3 * s, 0.16 * s), _f(back));
    canvas.drawRect(
      ui.Rect.fromLTWH(bx, by, 3 * s * math.min(1.0, k), 0.16 * s),
      _f(k > 0.7 ? const ui.Color(0xFF7FD0FF) : const ui.Color(0xFF4AA8E0)),
    );
    final blink = (clock.t * 1000 ~/ 300) % 2 == 1;
    for (var i = 0; i < sh.leaks.length; i++) {
      final on = !(sh.leaks[i].flow > 0) || blink;
      final d = _dropPath(bx + 3.25 * s + i * 0.34 * s, by + 0.1 * s, 0.11 * s);
      canvas.drawPath(d, _f(on ? const ui.Color(0xFF6CC4F5) : const ui.Color(0xFF1D4D6E)));
      canvas.drawPath(d, _s(const ui.Color.fromRGBO(0, 0, 0, 0.7), _lw(0.02, s, dpr)));
    }
  }
  // Полоска HP
  if (sh.alive && sh.hp < sh.maxHp) {
    canvas.drawRect(ui.Rect.fromLTWH(bx, top, 3 * s, 0.22 * s), _f(back));
    canvas.drawRect(
      ui.Rect.fromLTWH(bx, top, 3 * s * (sh.hp / sh.maxHp).clamp(0.0, 1.0), 0.22 * s),
      _f(sh.routed ? const ui.Color(0xFF8A7F78) : const ui.Color(0xFFE05040)),
    );
  }
  // Полоса команды (доля живых людей)
  if (sh.alive && sh.menMax > 0 && sh.men < sh.menMax) {
    final by = top - 0.2 * s;
    canvas.drawRect(ui.Rect.fromLTWH(bx, by, 3 * s, 0.12 * s), _f(back));
    canvas.drawRect(
      ui.Rect.fromLTWH(bx, by, 3 * s * (sh.men / sh.menMax).clamp(0.0, 1.0), 0.12 * s),
      _f(const ui.Color(0xFFE8DCB8)),
    );
  }
  // Подпись: разбитый корабль отходит
  if (sh.alive && sh.routed) {
    final size = math.max(10 / dpr, 0.32 * s), sw = math.max(2.0, 0.05 * s * dpr) / dpr;
    var fill = _routedFill, stroke = _routedStroke;
    if (fill == null || stroke == null || _routedSize != size || _routedStrokeW != sw) {
      TextPainter make(ui.Paint? fg, ui.Color? color) => TextPainter(
        text: TextSpan(
          text: 'отходит',
          style: TextStyle(fontFamily: 'PTSerif', fontSize: size, fontStyle: FontStyle.italic, color: color, foreground: fg),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      stroke = make(
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = sw
          ..strokeJoin = ui.StrokeJoin.round
          ..color = const ui.Color.fromRGBO(0, 0, 0, 0.6),
        null,
      );
      fill = make(null, const ui.Color(0xFFF3EAD2));
      _routedFill = fill;
      _routedStroke = stroke;
      _routedSize = size;
      _routedStrokeW = sw;
    }
    // y — базовая линия текста, как textBaseline = alphabetic в вебе
    final base = fill.computeDistanceToActualBaseline(ui.TextBaseline.alphabetic);
    final at = ui.Offset(cam.sx(p.x) - fill.width / 2, top - 0.35 * s - base);
    stroke.paint(canvas, at);
    fill.paint(canvas, at);
  }
}
