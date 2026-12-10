import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/rendering.dart';
import 'package:forge2d/forge2d.dart' hide Transform;

import 'camera.dart';

final _sky = Paint()..color = const Color(0xFF9CC3DD);
final _ground = Paint()..color = const Color(0xFFB59A6A);
final _rampart = Paint()..color = const Color(0xFF8C7A50);
final _hull = Paint()..color = const Color(0xFF4E3220);
final _shipGun = Paint()..color = const Color(0xFF7A2E1E);
final _wheel = Paint()..color = const Color(0xFF5A4030);
final _fortGun = Paint()..color = const Color(0xFF3E4A3A);
final _cannon = Paint()..color = const Color(0xFF2F4F2F);
final _barrel = Paint()
  ..color = const Color(0xFF222222)
  ..strokeCap = StrokeCap.butt
  ..style = PaintingStyle.stroke;
final _waterFill = Paint()..color = const Color(0xAA2F6D8C);
final _waterLine = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..color = const Color(0xFFD8EEF7);
final _dot = Paint();
final _barBack = Paint()..color = const Color(0x80000000);
final _barWater = Paint();
final _barHp = Paint();
final _barHpRouted = Paint()..color = const Color(0xFF8A7F78);
final _barMen = Paint()..color = const Color(0xFFE8DCB8);
final _drop = Paint();
final _dropEdge = Paint()
  ..style = PaintingStyle.stroke
  ..color = const Color(0xB3000000);

const _smokeColor = Color(0xFF9A9A9A);
const _whiteColor = Color(0xFFFFFFFF);
const _fireColor = Color(0xFFFF8A2A);
const _chipColor = Color(0xFF8B5A2B);

final Map<String, Color> _ballColors = {};
final Map<int, Paint> _brickPaints = {};

TextPainter? _routedText;
double _routedSize = 0;

Color _hex(String s) => _ballColors.putIfAbsent(s, () {
  final h = s.startsWith('#') ? s.substring(1) : s;
  return Color(0xFF000000 | (int.tryParse(h, radix: 16) ?? 0xFFFFFF));
});

int _ch(double v) => v.round().clamp(0, 255);

/// Рисует идущий бой: плоские многоугольники тел, вода, ядра, частицы, траектория, полосы кораблей.
/// Ничего не меняет в [game].
void paintScene(Canvas canvas, Size size, Game game, BattleCamera cam) {
  final cfg = game.cfg;
  final physics = game.physics;

  canvas.drawRect(Offset.zero & size, _sky);

  // Земля
  if (cfg.scene.isNotEmpty) {
    final pts = game.entities.groundPoints();
    if (pts.isNotEmpty) {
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
  }

  // Тела: кирпичи сразу, остальное по слоям
  final stone = physics.cfg.brick.stone;
  final tiers = <List<(Body, Fixture, Paint)>>[[], [], []];
  PlayerCannon? playerOnBody;
  for (final body in physics.world.bodies) {
    final bu = body.userData;
    if (bu is Brick) {
      if (!bu.alive) continue;
      final base = identical(bu.material, stone)
          ? cfg.brick.stone.color
          : cfg.brick.wood.color;
      final sh = bu.shade;
      final key =
          (_ch(base[0] * sh) << 16) |
          (_ch(base[1] * sh) << 8) |
          _ch(base[2] * sh);
      final paint = _brickPaints.putIfAbsent(
        key,
        () => Paint()..color = Color(0xFF000000 | key),
      );
      for (final f in body.fixtures) {
        _drawFixture(canvas, cam, body, f, paint);
      }
      continue;
    }
    if (bu is ShoreGround || bu is Ball) continue;
    if (bu is Rampart) {
      for (final f in body.fixtures) {
        _drawFixture(canvas, cam, body, f, _rampart);
      }
      continue;
    }
    for (final f in body.fixtures) {
      final u = f.userData ?? bu;
      if (u is Brick || u is Ball || u is ShoreGround) continue;
      if (u is FortGun) {
        tiers[1].add((body, f, _fortGun));
      } else if (u is PlayerCannon) {
        playerOnBody = u;
        tiers[2].add((body, f, _cannon));
      } else if (u is ShipGun) {
        tiers[0].add((body, f, _shipGun));
      } else if (u is Wheel) {
        tiers[0].add((body, f, _wheel));
      } else {
        tiers[0].add((body, f, _hull));
      }
    }
  }
  for (final tier in tiers) {
    for (final (body, f, paint) in tier) {
      _drawFixture(canvas, cam, body, f, paint);
    }
  }

  final cannon = game.cannon ?? playerOnBody;
  if (cannon != null) _drawCannon(canvas, game, cam, cannon);

  // Ядра
  for (final b in game.balls) {
    if (!b.alive) continue;
    final shape = b.body.fixtures.isEmpty ? null : b.body.fixtures.first.shape;
    final r = shape is CircleShape ? shape.radius : b.B.radius;
    _dot.color = _hex(b.B.color);
    final c = b.body.position;
    canvas.drawCircle(cam.p(c.x, c.y), math.max(1.5, r * cam.scale), _dot);
  }

  // Частицы
  final list = game.particles.list;
  final from = math.max(0, list.length - 400);
  for (var i = from; i < list.length; i++) {
    final q = list[i];
    if (q.delay > 0) continue;
    final Color base;
    final qc = q.color;
    if (qc != null && qc.length >= 3) {
      base = Color.fromARGB(255, _ch(qc[0]), _ch(qc[1]), _ch(qc[2]));
    } else {
      base = switch (q.type) {
        'smoke' || 'bubble' => _smokeColor,
        'flame' || 'spark' || 'ember' => _fireColor,
        'chip' || 'splinter' => _chipColor,
        _ => _whiteColor,
      };
    }
    final a = q.alpha.clamp(0.0, 1.0);
    if (a <= 0) continue;
    _dot.color = base.withValues(alpha: a);
    canvas.drawCircle(cam.p(q.x, q.y), math.max(1, q.size * cam.scale), _dot);
  }

  // Вода
  final water = Path();
  final x0 = cam.minX - 1, x1 = cam.maxX + 1;
  water.moveTo(cam.sx(x0), size.height);
  final line = Path();
  var first = true;
  for (var x = x0; x <= x1 + 0.001; x += 0.5) {
    final p = cam.p(x, physics.waterY(x));
    water.lineTo(p.dx, p.dy);
    if (first) {
      line.moveTo(p.dx, p.dy);
      first = false;
    } else {
      line.lineTo(p.dx, p.dy);
    }
  }
  water
    ..lineTo(cam.sx(x1), size.height)
    ..close();
  canvas.drawPath(water, _waterFill);
  canvas.drawPath(line, _waterLine);

  for (final s in game.ships) {
    _drawShipBars(canvas, game, cam, s);
  }
}

void _drawFixture(
  Canvas canvas,
  BattleCamera cam,
  Body body,
  Fixture fix,
  Paint paint,
) {
  final shape = fix.shape;
  if (shape is PolygonShape) {
    final path = Path();
    for (var i = 0; i < shape.vertices.length; i++) {
      final p = body.worldPoint(shape.vertices[i]);
      if (i == 0) {
        path.moveTo(cam.sx(p.x), cam.sy(p.y));
      } else {
        path.lineTo(cam.sx(p.x), cam.sy(p.y));
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  } else if (shape is CircleShape) {
    final c = body.worldPoint(shape.position);
    canvas.drawCircle(cam.p(c.x, c.y), shape.radius * cam.scale, paint);
  }
}

void _drawCannon(Canvas canvas, Game game, BattleCamera cam, PlayerCannon c) {
  final host = c.host;
  if (host != null && !host.alive && host.deadTime > 3) return;
  final cfg = game.cfg;
  final a = c.angle * math.pi / 180;
  final L = cfg.playerCannon.barrelLength;
  final dx = math.cos(a), dy = math.sin(a);

  if (c.hp > 0 && game.state == 'play') {
    _drawTrajectory(canvas, game, cam, c, a);
  }

  final back = c.recoil * 0.3;
  final p0 = cam.p(c.pivot.x - dx * back, c.pivot.y - dy * back);
  final p1 = cam.p(c.pivot.x + dx * (L - back), c.pivot.y + dy * (L - back));
  _barrel.strokeWidth = math.max(2, 0.22 * cam.scale);
  canvas.drawLine(p0, p1, _barrel);
}

void _drawTrajectory(
  Canvas canvas,
  Game game,
  BattleCamera cam,
  PlayerCannon c,
  double a,
) {
  final cfg = game.cfg;
  final L = cfg.playerCannon.barrelLength;
  final k = game.dragK('player', c.ballType);
  final ball = cfg.balls[c.ballType];
  if (ball == null) return;
  final v = cfg.powderSpeed[c.powder] * ball.speedMul;
  final x = c.pivot.x + math.cos(a) * L, y = c.pivot.y + math.sin(a) * L;
  final pts = <Vec>[];
  game.ballistics.flyArc(x, y, math.cos(a) * v, math.sin(a) * v, k, (
    px,
    py,
    vx,
    vy,
    t,
  ) {
    if (px > cfg.world.width + 1) return true;
    final floor = math.max(game.terrain.groundY(px), game.physics.waterY(px));
    if (py < floor) return true;
    pts.add((x: px, y: py));
    return false;
  }, 8);
  final n = (pts.length * cfg.playerCannon.trajectoryPreview).floor();
  final ready = c.reload <= 0;
  final r = math.max(1.5, 0.07 * cam.scale);
  for (var i = 0; i < n; i += 6) {
    // Как в вебе (render.js:278): у половины дуги точки гаснут до нуля.
    final fade = cfg.playerCannon.trajectoryPreview < 1 ? 1.0 : 0.5;
    final alpha = (ready ? 0.85 : 0.35) * (1 - (i / n) * fade);
    _dot.color = _whiteColor.withValues(alpha: alpha);
    canvas.drawCircle(cam.p(pts[i].x, pts[i].y), r, _dot);
  }
}

void _drawShipBars(Canvas canvas, Game game, BattleCamera cam, Ship sh) {
  if (!sh.alive) return;
  final s = cam.scale;
  final p = sh.hull.position;
  final bx = cam.sx(p.x - 1.5), top = cam.sy(p.y + 4.6 * sh.T.scale);

  if (sh.water > 0.01 || sh.leaks.isNotEmpty) {
    final k = sh.water / (sh.holdArea * game.cfg.flood.sinkFraction);
    final by = top + 0.3 * s;
    canvas.drawRect(Rect.fromLTWH(bx, by, 3 * s, 0.16 * s), _barBack);
    _barWater.color = k > 0.7
        ? const Color(0xFF7FD0FF)
        : const Color(0xFF4AA8E0);
    canvas.drawRect(
      Rect.fromLTWH(bx, by, 3 * s * math.min(1.0, k), 0.16 * s),
      _barWater,
    );
    final blink = (game.time * 1000 ~/ 300) % 2 == 1;
    for (var i = 0; i < sh.leaks.length; i++) {
      final on = !(sh.leaks[i].flow > 0) || blink;
      final cx = bx + 3.25 * s + i * 0.34 * s, cy = by + 0.1 * s, r = 0.11 * s;
      final d = Path()
        ..moveTo(cx, cy - 2.2 * r)
        ..quadraticBezierTo(cx + r * 1.1, cy - 0.6 * r, cx + r, cy)
        ..arcTo(
          Rect.fromCircle(center: Offset(cx, cy), radius: r),
          0,
          math.pi,
          false,
        )
        ..quadraticBezierTo(cx - r * 1.1, cy - 0.6 * r, cx, cy - 2.2 * r);
      _drop.color = on ? const Color(0xFF6CC4F5) : const Color(0xFF1D4D6E);
      canvas.drawPath(d, _drop);
      _dropEdge.strokeWidth = math.max(1, 0.02 * s);
      canvas.drawPath(d, _dropEdge);
    }
  }

  if (sh.hp < sh.maxHp) {
    canvas.drawRect(Rect.fromLTWH(bx, top, 3 * s, 0.22 * s), _barBack);
    final Paint hp;
    if (sh.routed) {
      hp = _barHpRouted;
    } else {
      _barHp.color = const Color(0xFFE05040);
      hp = _barHp;
    }
    canvas.drawRect(
      Rect.fromLTWH(
        bx,
        top,
        3 * s * (sh.hp / sh.maxHp).clamp(0.0, 1.0),
        0.22 * s,
      ),
      hp,
    );
  }

  if (sh.menMax > 0 && sh.men < sh.menMax) {
    final by = top - 0.2 * s;
    canvas.drawRect(Rect.fromLTWH(bx, by, 3 * s, 0.12 * s), _barBack);
    canvas.drawRect(
      Rect.fromLTWH(
        bx,
        by,
        3 * s * (sh.men / sh.menMax).clamp(0.0, 1.0),
        0.12 * s,
      ),
      _barMen,
    );
  }

  if (sh.routed) {
    final size = math.max(10.0, 0.32 * s);
    var tp = _routedText;
    if (tp == null || _routedSize != size) {
      tp = TextPainter(
        text: TextSpan(
          text: 'отходит',
          style: TextStyle(
            fontSize: size,
            fontStyle: FontStyle.italic,
            color: const Color(0xFFF3EAD2),
            shadows: const [Shadow(color: Color(0x99000000), blurRadius: 3)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      _routedText = tp;
      _routedSize = size;
    }
    tp.paint(
      canvas,
      Offset(cam.sx(p.x) - tp.width / 2, top - 0.35 * s - tp.height),
    );
  }
}

/// Рисует бой на каждый кадр `repaint`.
class ScenePainter extends CustomPainter {
  ScenePainter(this.game, Listenable repaint) : super(repaint: repaint);

  final Game Function() game;

  @override
  void paint(Canvas canvas, Size size) {
    final g = game();
    paintScene(canvas, size, g, BattleCamera.forGame(size, g.cfg));
  }

  @override
  bool shouldRepaint(ScenePainter old) => true;
}
