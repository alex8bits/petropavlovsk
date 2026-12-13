/// Флаги (`js/flags.js`): пять заготовок по эталонам Викимедиа, рисуются полосками с волной.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import '../battle/camera.dart';

class Flags {
  Flags._();

  static final Map<String, ui.Image> images = {};
  static Future<void>? _loading;

  static final ui.Paint _img = ui.Paint()..filterQuality = ui.FilterQuality.high;
  static final ui.Paint _shade = ui.Paint();

  /// Готовит заготовки один раз; пока не готовы — [draw] ничего не рисует.
  static Future<void> init() => _loading ??= _init();

  static Future<void> _init() async {
    final white = ui.Paint()..color = const ui.Color(0xFFFFFFFF);

    // Великобритания: Юнион Джек 1801 г., viewBox 0 0 60 30
    images['uk'] = await _make(1200, 600, (c) {
      c.scale(20, 20);
      c.clipRect(const ui.Rect.fromLTWH(0, 0, 60, 30));
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 60, 30), ui.Paint()..color = const ui.Color(0xFF012169));
      final diag = ui.Path()
        ..moveTo(0, 0)
        ..lineTo(60, 30)
        ..moveTo(60, 0)
        ..lineTo(0, 30);
      final cross = ui.Path()
        ..moveTo(30, 0)
        ..lineTo(30, 30)
        ..moveTo(0, 15)
        ..lineTo(60, 15);
      c.drawPath(diag, _stroke(0xFFFFFFFF, 6));
      c.save();
      // M30,15 h30 v15 z v15 h-30 z h-30 v-15 z v-15 h30 z — четыре треугольника от центра
      final tri = ui.Path()
        ..moveTo(30, 15)
        ..lineTo(60, 15)
        ..lineTo(60, 30)
        ..close()
        ..moveTo(30, 15)
        ..lineTo(30, 30)
        ..lineTo(0, 30)
        ..close()
        ..moveTo(30, 15)
        ..lineTo(0, 15)
        ..lineTo(0, 0)
        ..close()
        ..moveTo(30, 15)
        ..lineTo(30, 0)
        ..lineTo(60, 0)
        ..close();
      c.clipPath(tri);
      c.drawPath(diag, _stroke(0xFFC8102E, 4));
      c.restore();
      c.drawPath(cross, _stroke(0xFFFFFFFF, 10));
      c.drawPath(cross, _stroke(0xFFC8102E, 6));
    });

    // Россия: Андреевский флаг, viewBox 0 0 9 6
    images['andrew'] = await _make(900, 600, (c) {
      c.scale(100, 100);
      c.clipRect(const ui.Rect.fromLTWH(0, 0, 9, 6));
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 9, 6), white);
      final diag = ui.Path()
        ..moveTo(0, 0)
        ..lineTo(9, 6)
        ..moveTo(9, 0)
        ..lineTo(0, 6);
      c.drawPath(diag, _stroke(0xFF0033A0, 0.9));
    });

    // Россия: гюйс (он же крепостной флаг), viewBox 0 0 30 20
    images['jack'] = await _make(900, 600, (c) {
      c.scale(30, 30);
      c.clipRect(const ui.Rect.fromLTWH(0, 0, 30, 20));
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 30, 20), ui.Paint()..color = const ui.Color(0xFFD52B1E));
      final cross = ui.Path()
        ..moveTo(0, 10)
        ..lineTo(30, 10)
        ..moveTo(15, 0)
        ..lineTo(15, 20);
      c.drawPath(cross, _stroke(0xFFFFFFFF, 1));
      final diag = ui.Path()
        ..moveTo(0, 0)
        ..lineTo(30, 20)
        ..moveTo(0, 20)
        ..lineTo(30, 0);
      c.drawPath(diag, _stroke(0xFFFFFFFF, 4));
      c.drawPath(diag, _stroke(0xFF0039A6, 3));
    });

    // США: флаг 31 звезды (1851–1858), 190 × 100
    images['usa'] = await _make(1140, 600, (c) {
      c.scale(6, 6);
      const st = 100 / 13;
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 190, 100), white);
      final red = ui.Paint()..color = const ui.Color(0xFFB22234);
      for (var i = 0; i < 13; i += 2) {
        c.drawRect(ui.Rect.fromLTWH(0, i * st, 190, st), red);
      }
      const cw = 76.0, ch = 7 * st;
      c.drawRect(const ui.Rect.fromLTWH(0, 0, cw, ch), ui.Paint()..color = const ui.Color(0xFF3C3B6E));
      const rows = [6, 6, 7, 6, 6];
      for (var r = 0; r < rows.length; r++) {
        final n = rows[r];
        final y = ch * (r + 0.5) / rows.length;
        for (var i = 0; i < n; i++) {
          final x = cw * (i + 0.5) / n;
          const R = 2.6;
          final star = ui.Path();
          for (var k = 0; k < 10; k++) {
            final a = -math.pi / 2 + k * math.pi / 5, rr = k % 2 == 1 ? R * 0.382 : R;
            final px = x + rr * math.cos(a), py = y + rr * math.sin(a);
            k == 0 ? star.moveTo(px, py) : star.lineTo(px, py);
          }
          star.close();
          c.drawPath(star, white);
        }
      }
    });

    // Франция: триколор, viewBox 0 0 9 6
    images['france'] = await _make(900, 600, (c) {
      c.scale(100, 100);
      c.drawRect(const ui.Rect.fromLTWH(0, 0, 3, 6), ui.Paint()..color = const ui.Color(0xFF002395));
      c.drawRect(const ui.Rect.fromLTWH(3, 0, 3, 6), white);
      c.drawRect(const ui.Rect.fromLTWH(6, 0, 3, 6), ui.Paint()..color = const ui.Color(0xFFED2939));
    });
  }

  static ui.Paint _stroke(int argb, double w) => ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = w
    ..color = ui.Color(argb);

  static Future<ui.Image> _make(int w, int h, void Function(ui.Canvas c) paint) {
    final rec = ui.PictureRecorder();
    paint(ui.Canvas(rec));
    final pic = rec.endRecording();
    return pic.toImage(w, h);
  }

  /// Флаг на ветру. (x, y) — верх древка/шкаторины в мире, [angle] — наклон древка (0 — вертикально),
  /// [w]/[h] — размер в метрах, [t] — `game.physics.time`. Полотнище развевается вправо.
  static void draw(
    ui.Canvas canvas,
    BattleCamera cam,
    String key,
    double x,
    double y,
    double angle,
    double w,
    double h,
    double phase,
    double t,
  ) {
    final img = images[key];
    if (img == null) return;
    final s = cam.scale;
    const n = 16;
    final iw = img.width.toDouble(), ih = img.height.toDouble(), sw = iw / n;
    canvas.save();
    canvas.translate(cam.sx(x), cam.sy(y));
    canvas.rotate(-angle);
    for (var i = 0; i < n; i++) {
      final u = i / n;
      // У древка полотнище почти неподвижно, к свободному краю волна сильнее
      final wave = math.sin(u * 7 - t * 6 + phase) * h * 0.12 * u;
      final shade = 0.88 + 0.12 * math.cos(u * 7 - t * 6 + phase);
      // как drawImage: источник за краем картинки обрезается вместе с приёмником
      final srcW = math.min(sw + 1, iw - i * sw);
      final dstW = ((w / n) * s + 1) * srcW / (sw + 1);
      canvas.drawImageRect(
        img,
        ui.Rect.fromLTWH(i * sw, 0, srcW, ih),
        ui.Rect.fromLTWH(u * w * s, wave * s, dstW, h * s),
        _img,
      );
      // Лёгкая тень в складках
      final a = ((1 - shade) * 1.5).clamp(0.0, 1.0);
      _shade.color = ui.Color.fromRGBO(0, 0, 0, a);
      canvas.drawRect(ui.Rect.fromLTWH(u * w * s, wave * s, (w / n) * s + 1, h * s), _shade);
    }
    canvas.restore();
  }
}
