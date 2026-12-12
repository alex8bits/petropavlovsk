/// Земля боя и дальний берег (`GroundArt`, js/ground.js): сборка картинки из фактуры и векторных
/// деталей, маска для воды (`clipOutsideGround`), сопки.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';

import '../battle/camera.dart';
import 'bake/ground_bake.dart';
import 'bake/noise.dart' as nz;
import 'render_debug.dart';
import 'scene_art.dart';

/// Собранная земля: картинка [img] в [pxPerM] физических пикселях на метр и данные запекания.
class GroundArtImage {
  GroundArtImage(this.img, this.bake, this.pxPerM);

  final ui.Image img;
  final GroundBake bake;
  final double pxPerM;

  ui.Path? _clip;
  String? _clipKey;

  void dispose() => img.dispose();
}

ui.Color _rgb(List<double> c) => ui.Color.fromARGB(255, c[0].toInt(), c[1].toInt(), c[2].toInt());

/// `GroundArt.build`, векторная часть: фактура под клипом контура, затем `detail`.
Future<GroundArtImage> composeGround(GroundBake g, double pxPerM) async {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(g.texRgba, g.texW, g.texH, ui.PixelFormat.rgba8888, c.complete);
  final tex = await c.future;
  final B = g.B, s = pxPerM;
  final wd = ((B.x1 - B.x0) * s).ceil(), hd = ((B.y1 - B.y0) * s).ceil();
  double X(double x) => (x - B.x0) * s;
  double Y(double y) => (B.y1 - y) * s;
  final line = g.line;
  final path = ui.Path()
    ..moveTo(X(B.x0), Y(B.y0))
    ..lineTo(X(B.x0), Y(line[0].y));
  for (final p in line) {
    if (p.x >= B.x0 - 0.5 && p.x <= B.x1 + 0.5) path.lineTo(X(p.x), Y(p.y));
  }
  path
    ..lineTo(X(B.x1), Y(B.y0))
    ..close();

  final rec = ui.PictureRecorder();
  final cv = ui.Canvas(rec);
  cv.save();
  cv.clipPath(path);
  cv.drawImageRect(
    tex,
    ui.Rect.fromLTWH(0, 0, g.texW.toDouble(), g.texH.toDouble()),
    ui.Rect.fromLTWH(0, 0, wd.toDouble(), hd.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  cv.restore();
  _detail(cv, g, X, Y, s, path);
  final pic = rec.endRecording();
  final img = await pic.toImage(wd, hd);
  pic.dispose();
  tex.dispose();
  return GroundArtImage(img, g, pxPerM);
}

/// `GroundArt.detail`: тень под бровкой, трава пучками, камни у подножия.
void _detail(
  ui.Canvas g,
  GroundBake A,
  double Function(double) X,
  double Function(double) Y,
  double s,
  ui.Path clip,
) {
  final line = A.line, kind = A.kind, seed = A.seed, P = palOf(kind), lv = A.water;
  // тень под бровкой
  g.save();
  g.clipPath(clip);
  final shade = ui.Path();
  for (int i = 0; i < line.length; i++) {
    final p = line[i];
    if (i == 0) {
      shade.moveTo(X(p.x), Y(p.y));
    } else {
      shade.lineTo(X(p.x - p.nx * 0.05), Y(p.y - p.ny * 0.05));
    }
  }
  g.drawPath(
    shade,
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 0.08 * s
      ..color = const ui.Color.fromRGBO(30, 22, 14, 0.35),
  );
  g.restore();
  // трава: пучки по пологим участкам выше воды, на бровке свисает
  bool grassy(LinePt p) => p.y > lv + 0.45 && p.steep < (kind == 'rock' ? 0.55 : 0.75);
  final turf = ui.Paint()..color = _rgb(nz.mix(P.grassD, P.grass, 0.5));
  final blade = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round
    ..strokeWidth = math.max(1, 0.035 * s);
  for (int i = 0; i < line.length; i++) {
    final p = line[i];
    if (!grassy(p)) continue;
    // дёрн
    g.drawCircle(ui.Offset(X(p.x), Y(p.y)), 0.1 * s, turf);
    final edge = !grassy(line[math.min(line.length - 1, i + 6)]);
    final blades = 3 + (nz.hash2(i, 1, seed) * 4).floor();
    for (int b = 0; b < blades; b++) {
      final r = nz.hash2(i, b + 3, seed), h = (0.1 + 0.28 * r * r) * (kind == 'sand' ? 1.3 : 1);
      final lean = -0.25 + (nz.hash2(i, b + 9, seed) - 0.5) * 0.7 + (edge ? 0.9 : 0);
      final x0 = p.x + (nz.hash2(i, b + 13, seed) - 0.5) * 0.06;
      blade.color = _rgb(nz.mix(P.grassD, P.grass, nz.hash2(i, b + 17, seed) * 1.2));
      final ty = edge ? p.y + h * 0.3 - h * 0.5 : p.y + h;
      g.drawPath(
        ui.Path()
          ..moveTo(X(x0), Y(p.y - 0.02))
          ..quadraticBezierTo(X(x0 + lean * h * 0.3), Y(p.y + h * 0.7), X(x0 + lean * h), Y(ty)),
        blade,
      );
    }
  }
  // камни у подножия и на пологом склоне у воды
  const n = 14;
  final stone = ui.Paint();
  for (int k = 0; k < n; k++) {
    final idx = (nz.hash2(k, 31, seed) * line.length).floor();
    if (idx >= line.length) continue;
    final p = line[idx];
    if (p.y > lv + 1.2 || p.y < lv - 2) continue;
    final r = 0.06 + 0.12 * nz.hash2(k, 32, seed);
    final cx = X(p.x + p.nx * r * 0.4), cy = Y(p.y + p.ny * r * 0.4);
    stone.shader = ui.Gradient.radial(
      ui.Offset(cx, cy),
      r * s * 1.2,
      const [ui.Color(0xFFA9A69E), ui.Color(0xFF4E4B46)],
      null,
      ui.TileMode.clamp,
      null,
      ui.Offset(cx + 0.3 * r * s, cy - 0.4 * r * s),
      0,
    );
    g.drawOval(ui.Rect.fromCenter(center: ui.Offset(cx, cy), width: 2 * r * s * 1.3, height: 2 * r * s), stone);
  }
}

final ui.Paint _groundPaint = ui.Paint()..filterQuality = ui.FilterQuality.high;

/// `GroundArt.draw`: картинка земли в координатах камеры (из физических пикселей — в логические).
void drawGround(ui.Canvas canvas, BattleCamera cam, GroundArtImage art) {
  final B = art.bake.B, k = cam.scale / art.pxPerM;
  _groundPaint.filterQuality = RenderDebug.fq(ui.FilterQuality.high);
  canvas.drawImageRect(
    art.img,
    ui.Rect.fromLTWH(0, 0, art.img.width.toDouble(), art.img.height.toDouble()),
    ui.Rect.fromLTWH(cam.sx(B.x0), cam.sy(B.y1), art.img.width * k, art.img.height * k),
    _groundPaint,
  );
}

/// `GroundArt.clipOutsideGround`: весь холст, кроме земли, сдвинутой внутрь на [inset] физических
/// пикселей (even-odd). `null`, пока земля не готова. Путь кэшируется на картинке земли.
ui.Path? groundClipPath(BattleCamera cam, SceneArt art, {double inset = 1.5}) {
  final ga = art.ground;
  if (ga == null) return null;
  final key = '${cam.size.width}|${cam.size.height}|${cam.scale}|${cam.left}|${cam.top}|$inset';
  if (ga._clipKey == key && ga._clip != null) return ga._clip;
  final line = ga.bake.line, B = ga.bake.B, k = inset / ga.pxPerM;
  double X(double x) => cam.sx(x);
  double Y(double y) => cam.sy(y);
  final p = ui.Path()..fillType = ui.PathFillType.evenOdd;
  p.addRect(ui.Rect.fromLTWH(0, 0, cam.size.width, cam.size.height));
  p.moveTo(X(B.x0 - 1), Y(B.y0 - 1));
  p.lineTo(X(B.x0 - 1), Y(line[0].y - line[0].ny * k));
  for (final q in line) {
    p.lineTo(X(q.x - q.nx * k), Y(q.y - q.ny * k));
  }
  p.lineTo(X(B.x1 + 1), Y(line.last.y - k));
  p.lineTo(X(B.x1 + 1), Y(B.y0 - 1));
  p.close();
  ga._clip = p;
  ga._clipKey = key;
  return p;
}

String? _farKey;
ui.Picture? _farPic;

/// `GroundArt.drawFarShore`: сопки в три плана, бледнеют вдаль; лес по ближнему. Правый край —
/// `max(50, cam.maxX + 1)`; левые края планов (14–16 м) всегда правее `cam.minX`. Картинка кэшируется.
void drawFarShore(ui.Canvas canvas, BattleCamera cam, GameConfig cfg, int seed, double fog) {
  final lv = cfg.water.level;
  final key = '$seed|$fog|$lv|${cam.size.width}|${cam.size.height}|${cam.scale}|${cam.left}|${cam.top}';
  if (_farKey != key || _farPic == null) {
    _farPic?.dispose();
    _farPic = _recordFarShore(cam, lv, seed, fog);
    _farKey = key;
  }
  canvas.drawPicture(_farPic!);
}

const _planes = [
  (c: ui.Color(0xFFB9CBD6), h: 4.2, x0: 16.0, f: 0.09),
  (c: ui.Color(0xFF9BB2BF), h: 2.4, x0: 15.0, f: 0.16),
  (c: ui.Color(0xFF7F97A3), h: 1.1, x0: 14.0, f: 0.3),
];

ui.Picture _recordFarShore(BattleCamera cam, double lv, int seed, double fog) {
  final rec = ui.PictureRecorder();
  final ctx = ui.Canvas(rec);
  final xEnd = math.max(50.0, cam.maxX + 1);
  for (int i = 0; i < _planes.length; i++) {
    final P = _planes[i];
    final path = ui.Path()..moveTo(cam.sx(P.x0), cam.sy(lv));
    for (double x = P.x0; x <= xEnd; x += 0.25) {
      final rise = math.min(1.0, (x - P.x0) / 5);
      double h = P.h * (0.35 + 0.65 * nz.f(x * P.f, i * 3.1, seed + 40 + i, 4));
      if (i == 0) h += 2.6 * math.pow(math.max(0.0, 1 - (x - 33).abs() / 6), 1.6); // дальняя сопка конусом
      path.lineTo(cam.sx(x), cam.sy(lv + rise * h));
    }
    path
      ..lineTo(cam.sx(xEnd), cam.sy(lv))
      ..close();
    final alpha = 1 - fog * (0.6 - i * 0.15);
    ctx.drawPath(path, ui.Paint()..color = P.c.withValues(alpha: alpha));
    if (i == 2) {
      // лес по ближнему плану
      final wood = ui.Paint()..color = ui.Color.fromRGBO(70, 95, 85, 0.45 * alpha);
      final r = 0.22 * cam.scale;
      for (double x = 15; x < xEnd; x += 0.35) {
        final h = P.h * (0.35 + 0.65 * nz.f(x * P.f, i * 3.1, seed + 42, 4)) * math.min(1.0, (x - P.x0) / 5);
        if (nz.n(x * 0.4, 1, seed + 77) > 0.45) {
          final c = ui.Offset(cam.sx(x), cam.sy(lv + h - 0.05));
          ctx.drawArc(ui.Rect.fromCircle(center: c, radius: r), math.pi, math.pi, false, wood);
        }
      }
    }
  }
  return rec.endRecording();
}
