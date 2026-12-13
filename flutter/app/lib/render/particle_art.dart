/// Частицы боя (`js/render.js:1128-1246`): клубы дыма и языки пламени из заготовок, искры и отсвет пожара
/// сложением цветов, пена-полосы по кромке воды, капли-штрихи, купол подводного взрыва, пузыри, щепа, прочее — квадратиками.
/// Задние частицы рисуются под водой, передние — над ней. Только рисунок: частицы двигает ядро.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:forge2d/forge2d.dart' show Vector2;

import '../battle/camera.dart';
import 'bake/noise.dart' as nz;
import 'scene_art.dart';
import 'water_art.dart';

/// `isFront` из `Render.drawParticles`: что рисуется после воды.
bool isFrontParticle(Particle p) =>
    p.type == 'smoke' ||
    p.type == 'drop' ||
    p.type == 'flame' ||
    p.type == 'ember' ||
    p.type == 'foam' ||
    p.type == 'dome' ||
    p.type == 'bubble' ||
    (p.type == 'splinter' && p.float);

/// `Render.rgb(c, 1, a)`: каналы обрезаются до целого, как `| 0`.
ui.Color _rgb(List<double> c, double a) => ui.Color.fromRGBO(
  math.min(255, c[0]).toInt().clamp(0, 255),
  math.min(255, c[1]).toInt().clamp(0, 255),
  math.min(255, c[2]).toInt().clamp(0, 255),
  a.clamp(0.0, 1.0),
);

/// Кэш `Paint` и счётчик для рисунка частиц одного рендерера.
class ParticleArt {
  final ui.Paint _fill = ui.Paint();
  final ui.Paint _stroke = ui.Paint()..style = ui.PaintingStyle.stroke;
  final ui.Paint _line = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round;
  final ui.Paint _image = ui.Paint()..filterQuality = ui.FilterQuality.high;
  final ui.Paint _plus = ui.Paint()..blendMode = ui.BlendMode.plus;
  final ui.Paint _glow = ui.Paint()..blendMode = ui.BlendMode.plus;
  final ui.Paint _dome = ui.Paint();
  final ui.Path _foam = ui.Path();

  /// Сколько частиц нарисовано последним проходом (для тестов).
  int drawn = 0;

  /// `Render.drawParticles(front)`. [water] — рябь кромки для пены, [dpr] — как у заготовок боя.
  void drawParticles(
    ui.Canvas canvas,
    BattleCamera cam,
    Game game,
    SharedArt? art,
    WaterArt water,
    double dpr, {
    required bool front,
  }) {
    drawn = 0;
    final s = cam.scale, t = game.physics.time, px = 1 / dpr;
    for (final p in game.particles.list) {
      if (p.delay > 0) continue;
      if (isFrontParticle(p) != front) continue;
      final a = math.max(0.0, p.life / p.max);
      switch (p.type) {
        case 'bubble':
          // Пузырь под водой: светлое колечко, глубже — бледнее
          final d = game.physics.waterY(p.x) - p.y, al = math.min(1.0, a * 3) * 0.75 * math.exp(-math.max(0.0, d) / 1.6);
          if (al < 0.03) continue;
          final r = math.max(px, p.size * s);
          _stroke
            ..color = ui.Color.fromRGBO(225, 245, 255, al)
            ..strokeWidth = math.max(0.8 * px, r * 0.35);
          _fill.color = ui.Color.fromRGBO(200, 235, 250, al * 0.3);
          final c = cam.p(p.x, p.y);
          canvas.drawCircle(c, r, _fill);
          canvas.drawCircle(c, r, _stroke);
        case 'drop':
          // Капля — штрих вдоль скорости (≈ 25 мс пути), к концу жизни прозрачнее
          final w = math.max(px, p.size * s * 0.8);
          var dx = p.vx * 0.025 * s, dy = -p.vy * 0.025 * s;
          if (math.sqrt(dx * dx + dy * dy) < w) {
            dx = 0;
            dy = 0.01 * px;
          }
          final c = p.color;
          if (c == null) continue;
          _line
            ..color = _rgb(c, math.min(0.9, a * 1.5))
            ..strokeWidth = w;
          canvas.drawLine(ui.Offset(cam.sx(p.x) - dx, cam.sy(p.y) - dy), cam.p(p.x, p.y), _line);
        case 'foam':
          _drawFoam(canvas, cam, game, water, p, a, t);
        case 'dome':
          // Купол вспученной воды над подводным взрывом: растёт и тает за доли секунды
          final k = 1 - a, r = p.size * (0.4 + 0.8 * math.sqrt(k)), rs = r * s;
          final c = cam.p(p.x, p.y);
          _dome.shader = ui.Gradient.radial(
            c,
            rs,
            [
              ui.Color.fromRGBO(245, 250, 252, (0.95 * a).clamp(0.0, 1.0)),
              ui.Color.fromRGBO(150, 195, 215, (0.85 * a).clamp(0.0, 1.0)),
              const ui.Color.fromRGBO(120, 175, 200, 0),
            ],
            const [0, 0.75, 1],
          );
          canvas.drawArc(ui.Rect.fromCenter(center: c, width: 2 * rs, height: 2 * rs * 0.8), math.pi, math.pi, false, _dome);
        case 'flame':
          final img = art == null || art.flames.isEmpty ? null : art.flames[p.tex % art.flames.length];
          if (img == null) continue;
          // Язык пламени: заготовка из flameSet, мерцает, клонится по скорости (ветру), к концу жизни мельчает и тает
          final k = p.size * (0.55 + 0.45 * a) * (0.85 + 0.15 * math.sin(t * 23 + p.ph)), w = 2.2 * k * s, h = 3.6 * k * s;
          canvas.save();
          canvas.translate(cam.sx(p.x), cam.sy(p.y));
          canvas.rotate(math.atan2(p.vx, math.max(0.5, p.vy)) * 0.6);
          _image.color = ui.Color.fromRGBO(0, 0, 0, math.min(1.0, a * 1.6));
          canvas.drawImageRect(
            img,
            ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            ui.Rect.fromLTWH(-w / 2, -h * 0.75, w, h),
            _image,
          );
          canvas.restore();
        case 'ember':
          // Искра пожара: светится (сложение цветов), мигает, остывает от жёлтого к красному
          final fl = 0.6 + 0.4 * math.sin(t * 19 + p.ph);
          _plus.color = ui.Color.fromRGBO(255, (120 + 110 * a).toInt().clamp(0, 255), (40 * a).toInt().clamp(0, 255), (math.min(1.0, a * 1.5) * fl).clamp(0.0, 1.0));
          canvas.drawCircle(cam.p(p.x, p.y), p.size * s, _plus);
        case 'smoke':
          final col = p.color;
          if (col == null || art == null) continue;
          final set = art.puffsFor(col);
          if (set == null) continue;
          // Растёт от size до grow (сначала быстро), появляется за 0,1 с, гаснет к концу жизни
          final grow = p.grow ?? p.size, r = grow - (grow - p.size) * math.exp(-p.age / (p.tau ?? 1));
          final al = (p.peak ?? 0.5) * math.min(1.0, p.age / 0.1) * math.pow(a, 1.6);
          final img = set[p.tex % set.length];
          _image.color = ui.Color.fromRGBO(0, 0, 0, al.clamp(0.0, 1.0));
          canvas.drawImageRect(
            img,
            ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            ui.Rect.fromLTWH(cam.sx(p.x - r), cam.sy(p.y + r), 2 * r * s, 2 * r * s),
            _image,
          );
        case 'splinter':
          // Щепка — повёрнутая планка
          final c = p.color;
          if (c == null) continue;
          canvas.save();
          canvas.translate(cam.sx(p.x), cam.sy(p.y));
          canvas.rotate(-p.rot);
          _fill.color = _rgb(c, math.min(1.0, a * 2));
          final len = p.size * 2.5 * s, th = math.max(px, p.size * 0.6 * s);
          canvas.drawRect(ui.Rect.fromLTWH(-len / 2, -th / 2, len, th), _fill);
          canvas.restore();
        default:
          final c = p.color;
          if (c == null) continue;
          _fill.color = _rgb(c, math.min(1.0, a * 1.5));
          final sz = p.size * s;
          canvas.drawRect(ui.Rect.fromLTWH(cam.sx(p.x) - sz / 2, cam.sy(p.y) - sz / 2, sz, sz), _fill);
      }
      drawn++;
    }
  }

  /// Пенное пятно лежит на кромке воды (с кругами и рябью): полоса по поверхности растёт и тает,
  /// по краям тоньше; у штриха от капли — короче и быстрее.
  void _drawFoam(ui.Canvas canvas, BattleCamera cam, Game game, WaterArt water, Particle p, double a, double t) {
    final s = cam.scale, grow = p.grow ?? p.size;
    final r = grow - (grow - p.size) * math.exp(-p.age / (p.fleck ? 0.15 : 0.6));
    final th = (p.fleck ? 0.04 : p.wake ? 0.06 + r * 0.06 : math.min(0.16, 0.07 + r * 0.1)) * s;
    _fill.color = ui.Color.fromRGBO(242, 250, 255, (math.min(1.0, a * 1.8) * (p.fleck ? 0.7 : p.wake ? 0.85 : 0.92)).clamp(0.0, 1.0));
    final n = math.max(4, (r / 0.05).ceil()), sizeKey = (p.size * 1000).toInt();
    final path = _foam..reset();
    final bot = <double>[];
    for (int i = 0; i <= n; i++) {
      final u = -1 + 2 * i / n, x = p.x + u * r;
      final y = cam.sy(game.physics.waterY(x) + water.waterRipple(x, t, game.particles));
      final w = th * math.sqrt(math.max(0.0, 1 - u * u)) * (p.fleck ? 1 : 0.7 + 0.6 * nz.hash2(i, sizeKey, 3));
      final sx = cam.sx(x);
      if (i == 0) {
        path.moveTo(sx, y - w * 0.6);
      } else {
        path.lineTo(sx, y - w * 0.6);
      }
      bot..add(sx)..add(y + w * 0.4);
    }
    for (int i = bot.length - 2; i >= 0; i -= 2) {
      path.lineTo(bot[i], bot[i + 1]);
    }
    canvas.drawPath(path, _fill);
  }

  /// `Render.drawFireGlow`: тёплое пятно вокруг каждого очага (сложение цветов), дрожит; под водой нет.
  void drawFireGlow(ui.Canvas canvas, BattleCamera cam, Game game) {
    final s = cam.scale, t = game.physics.time;
    for (final sh in game.ships) {
      for (final f in sh.fires) {
        if (f.power <= 0) continue;
        final w = sh.hull.worldPoint(Vector2(f.x, f.y));
        if (w.y < game.physics.waterY(w.x)) continue;
        final fl = 0.8 + 0.12 * math.sin(t * 17 + f.x * 7) + 0.08 * math.sin(t * 31 + f.y * 5);
        final c = cam.p(w.x, w.y + 0.4), r = (1.3 + 1.6 * f.power) * s;
        _glow.shader = ui.Gradient.radial(
          c,
          r,
          [
            ui.Color.fromRGBO(255, 150, 60, (0.35 * f.power * fl).clamp(0.0, 1.0)),
            ui.Color.fromRGBO(255, 110, 40, (0.12 * f.power * fl).clamp(0.0, 1.0)),
            const ui.Color.fromRGBO(255, 90, 30, 0),
          ],
          const [0, 0.4, 1],
        );
        canvas.drawRect(ui.Rect.fromCircle(center: c, radius: r), _glow);
      }
    }
  }
}
