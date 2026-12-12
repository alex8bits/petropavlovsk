/// Рисунок пушек — набор «Крепостная батарея» (`js/guns.js`): игрок — длинная пушка на крепостном лафете
/// с поворотной рамой, поддержка — бронзовый единорог на полевом лафете, корабли — короткие бомбические
/// пушки на салазках. Только картинка: цапфы и дуло стоят там, где их считает физика.
///
/// Рисует в системе: метры, ось Y вверх, цапфы в (0, 0), опора лафета на y = −H, ствол смотрит в +x
/// (`canvas.scale(s, −s)`), поэтому толщины линий — в метрах. [GunArt._px] — один физический пиксель
/// в метрах: `1 / (s · dpr)` (веб считает s в физических px, порт — в логических).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

/// Ствол: профиль, дуло впереди цапф [fwd], казна позади [back], наибольший диаметр [D].
class GunBarrel {
  const GunBarrel({required this.prof, required this.fwd, required this.back, required this.D, this.dolphin = false});
  final String prof;
  final double fwd, back, D;
  final bool dolphin;
}

/// Поля `o` из `GunArt.draw` веба. [sx], [sy] — точка цапф на экране; [frame] — угол опоры, рад;
/// [face] — 1 (ствол вправо) или −1; [angle] — мировой угол ствола, рад; [recoil] 0…1;
/// [broken]: `'tilt'` — ствол сбит на лафет, `'wreck'` — обломки.
class GunDrawOpts {
  const GunDrawOpts({
    required this.sx,
    required this.sy,
    required this.frame,
    required this.face,
    required this.H,
    required this.carriage,
    this.stretch = 1,
    required this.barrel,
    required this.angle,
    required this.recoil,
    required this.iron,
    required this.wood,
    this.broken,
  });
  final double sx, sy, frame, H, stretch, angle, recoil;
  final int face;
  final String carriage;
  final GunBarrel barrel;
  final ui.Color iron, wood;
  final String? broken;
}

typedef _P = List<double>;

class GunArt {
  GunArt._();

  static const iron = ui.Color(0xFF2B2E33);
  static const ironBroken = ui.Color(0xFF57514A);
  static const bronze = ui.Color(0xFF8A6A35);
  static const fit = ui.Color(0xFF15171A);
  static const roller = ui.Color(0xFF3A3D42);
  static const woodFort = ui.Color(0xFF3F5B3D); // свои лафеты — зелёные (не сверено с источниками)
  static const woodShip = ui.Color(0xFF8A3A26); // салазки противника — красный сурик (окраска условная)

  /// Профили стволов: [доля длины от казны, радиус в долях R].
  static const Map<String, List<List<double>>> prof = {
    'long': [
      [0, .9], [.01, 1.04], [.035, 1.04], [.04, .97], [.31, .93], [.315, .99], [.335, .99], [.34, .86], [.58, .82],
      [.585, .86], [.6, .86], [.605, .74], [.87, .64], [.88, .68], [.895, .68], [.9, .6], [.93, .6], [.96, .72],
      [.975, .77], [1, .77],
    ],
    'shell': [
      [0, .9], [.015, 1.04], [.06, 1.04], [.065, 1], [.45, .95], [.455, .99], [.48, .99], [.485, .9], [.93, .8],
      [.94, .86], [1, .86],
    ],
    'licorne': [
      [0, .6], [.03, .66], [.12, .95], [.13, 1.03], [.16, 1.03], [.17, .97], [.38, .92], [.385, .98], [.41, .98],
      [.415, .86], [.84, .74], [.85, .8], [.87, .8], [.875, .7], [.93, .72], [.97, .86], [1, .86],
    ],
  };
  static const Map<String, List<double>> rings = {
    'long': [.02, .32, .59, .885, .97],
    'shell': [.04, .47, .94],
    'licorne': [.145, .4, .86, .97],
  };

  /// Один физический пиксель в метрах — для толщины линий.
  static double _px = 0.02;
  static ui.StrokeCap _cap = ui.StrokeCap.butt;

  // Пути стволов и многоугольников лафетов зависят только от профиля и размеров — кэш.
  static final Map<String, ui.Path> _paths = {};

  static ui.Path _cached(String key, ui.Path Function() make) {
    if (_paths.length > 96) _paths.clear();
    return _paths.putIfAbsent(key, make);
  }

  // ---------- цвет ----------
  /// k > 0 — светлее, k < 0 — темнее.
  static ui.Color tone(ui.Color c, double k) {
    int f(double v) => (k >= 0 ? v + (255 - v) * k : v * (1 + k)).round();
    return ui.Color.fromARGB(255, f(c.r * 255), f(c.g * 255), f(c.b * 255));
  }

  static ui.Paint _fillP(ui.Color c) => ui.Paint()..color = c;
  static ui.Paint _strokeP(ui.Color c, double w) => ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..color = c
    ..strokeWidth = w
    ..strokeCap = _cap;

  // ---------- примитивы ----------
  static ui.Path _poly(List<_P> pts) {
    final p = ui.Path();
    for (var i = 0; i < pts.length; i++) {
      i == 0 ? p.moveTo(pts[i][0], pts[i][1]) : p.lineTo(pts[i][0], pts[i][1]);
    }
    return p..close();
  }

  static ui.Path _rect(double x, double y, double w, double h) => ui.Path()..addRect(ui.Rect.fromLTWH(x, y, w, h));

  /// Залить фигуру вертикальным градиентом (yTop > yBot) и обвести тонкой тенью.
  static void _fill(ui.Canvas c, ui.Path path, ui.Color base, double yTop, double yBot) {
    final p = _fillP(const ui.Color(0xFF000000))
      ..shader = ui.Gradient.linear(
        ui.Offset(0, yTop),
        ui.Offset(0, yBot),
        [tone(base, .28), base, tone(base, -.45)],
        const [0, .45, 1],
      );
    c.drawPath(path, p);
    c.drawPath(path, _strokeP(const ui.Color.fromRGBO(0, 0, 0, .4), .8 * _px));
  }

  static void _bolt(ui.Canvas c, double x, double y, double r) {
    if (r < _px * .6) return;
    c.drawCircle(ui.Offset(x, y), r, _fillP(fit));
    c.drawCircle(ui.Offset(x - r * .3, y + r * .3), r * .4, _fillP(const ui.Color.fromRGBO(255, 255, 255, .35)));
  }

  /// Волокна дерева под обрезкой по фигуре; на мелком экране не видны.
  static void _grain(ui.Canvas c, ui.Path path, double x0, double x1, List<double> ys, ui.Color base) {
    if (_px > .04) return;
    c.save();
    c.clipPath(path);
    final w = ui.Path();
    for (final y in ys) {
      w.moveTo(x0, y);
      w.cubicTo(x0 + (x1 - x0) * .3, y + .01, x0 + (x1 - x0) * .7, y - .012, x1, y);
    }
    final col = tone(base, -.32);
    c.drawPath(w, _strokeP(col.withValues(alpha: .55), .8 * _px));
    c.restore();
  }

  static void _truck(ui.Canvas c, double x, double y, double r, ui.Color wood) {
    final fillP = _fillP(const ui.Color(0xFF000000))
      ..shader = ui.Gradient.radial(
        ui.Offset(x, y),
        r,
        [tone(wood, .12), tone(wood, -.4)],
        const [0, 1],
        ui.TileMode.clamp,
        null,
        ui.Offset(x - r * .3, y + r * .3),
        r * .1,
      );
    c.drawCircle(ui.Offset(x, y), r, fillP);
    c.drawCircle(ui.Offset(x, y), r, _strokeP(tone(wood, -.5), math.max(.12 * r, _px)));
    _bolt(c, x, y, r * .28);
  }

  static void _spoked(ui.Canvas c, double x, double y, double r, ui.Color wood) {
    final px = _px;
    _cap = ui.StrokeCap.butt;
    final sp = ui.Path();
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6 + .13;
      sp.moveTo(x + math.cos(a) * r * .18, y + math.sin(a) * r * .18);
      sp.lineTo(x + math.cos(a) * r * .86, y + math.sin(a) * r * .86);
    }
    c.drawPath(sp, _strokeP(tone(wood, -.1), math.max(.07 * r, 1.2 * px)));
    c.drawCircle(ui.Offset(x, y), r * .9, _strokeP(tone(wood, .05), math.max(.14 * r, 1.5 * px)));
    c.drawCircle(ui.Offset(x, y), r * .99, _strokeP(fit, math.max(.06 * r, 1.2 * px)));
    c.drawCircle(ui.Offset(x, y), r * .2, _fillP(tone(wood, -.15)));
    c.drawCircle(ui.Offset(x, y), r * .2, _strokeP(fit, math.max(.04 * r, px)));
    _bolt(c, x, y, r * .08);
  }

  // ---------- ствол ----------
  static ui.Path _barrelOutline(GunBarrel b) {
    final key = 'b|${b.prof}|${b.fwd}|${b.back}|${b.D}';
    return _cached(key, () {
      final P = prof[b.prof]!, L = b.fwd + b.back, R = b.D / 2;
      double X(double u) => -b.back + u * L;
      final o = ui.Path();
      for (var i = 0; i < P.length; i++) {
        i == 0 ? o.moveTo(X(P[i][0]), P[i][1] * R) : o.lineTo(X(P[i][0]), P[i][1] * R);
      }
      for (var i = P.length - 1; i >= 0; i--) {
        o.lineTo(X(P[i][0]), -P[i][1] * R);
      }
      return o..close();
    });
  }

  static void _barrel(ui.Canvas c, GunBarrel b, ui.Color color) {
    final L = b.fwd + b.back, R = b.D / 2, px = _px;
    double X(double u) => -b.back + u * L;
    // винград (шишка на казне)
    final knob = ui.Path()
      ..addRect(ui.Rect.fromLTWH(X(0) - .07 * L, -.26 * R, .075 * L, .52 * R))
      ..addOval(ui.Rect.fromCircle(center: ui.Offset(X(0) - .085 * L, 0), radius: .34 * R));
    c.drawPath(knob, _fillP(tone(color, -.1)));
    // тело: блик сверху, тень снизу — литой металл
    final body = _barrelOutline(b);
    final g = _fillP(const ui.Color(0xFF000000))
      ..shader = ui.Gradient.linear(
        ui.Offset(0, R),
        ui.Offset(0, -R),
        [tone(color, -.25), tone(color, .62), tone(color, .2), color, tone(color, -.55), tone(color, -.2)],
        const [0, .16, .3, .62, .88, 1],
      );
    c.drawPath(body, g);
    c.drawPath(body, _strokeP(const ui.Color.fromRGBO(0, 0, 0, .5), .8 * px));
    // кольца: блик у уступа и тень за ним
    if (R > 3 * px) {
      final lw = math.max(.9 * px, .006);
      final lit = ui.Path(), shade = ui.Path();
      for (final u in rings[b.prof]!) {
        lit
          ..moveTo(X(u), -R * .8)
          ..lineTo(X(u), R * .9);
        shade
          ..moveTo(X(u) + 1.4 * px, -R * .8)
          ..lineTo(X(u) + 1.4 * px, R * .9);
      }
      c.drawPath(lit, _strokeP(const ui.Color.fromRGBO(255, 255, 255, .28), lw));
      c.drawPath(shade, _strokeP(const ui.Color.fromRGBO(0, 0, 0, .35), lw));
    }
    // затравка и срез дула
    c.drawCircle(ui.Offset(X(.06), R * .9), math.max(.03 * R, .7 * px), _fillP(const ui.Color.fromRGBO(0, 0, 0, .6)));
    c.drawOval(
      ui.Rect.fromCenter(center: ui.Offset(X(1), 0), width: 2 * math.max(.04 * R, px), height: 2 * R * .42),
      _fillP(const ui.Color(0xFF0B0B0C)),
    );
    // дельфины единорога
    if (b.dolphin) {
      _cap = ui.StrokeCap.round;
      final d = ui.Path();
      for (final u in const [.24, .36]) {
        d.addArc(ui.Rect.fromCircle(center: ui.Offset(X(u), R * .95), radius: .19 * R), math.pi * .1, math.pi * .8);
      }
      c.drawPath(d, _strokeP(tone(color, .25), math.max(.07 * R, 1.2 * px)));
    }
  }

  /// Цапфа под обоймой.
  static void _trunnion(ui.Canvas c, double H, ui.Color color) {
    final r = .1 * H;
    final arc = ui.Path()..addArc(ui.Rect.fromCircle(center: ui.Offset.zero, radius: .16 * H), math.pi, -math.pi);
    c.drawPath(arc, _strokeP(fit, math.max(.05 * H, 1.5 * _px)));
    _bolt(c, -.2 * H, -.02 * H, .028 * H);
    _bolt(c, .2 * H, -.02 * H, .028 * H);
    final g = _fillP(const ui.Color(0xFF000000))
      ..shader = ui.Gradient.radial(
        ui.Offset.zero,
        r,
        [tone(color, .55), tone(color, -.3)],
        const [0, 1],
        ui.TileMode.clamp,
        null,
        ui.Offset(-r * .35, r * .35),
        r * .1,
      );
    c.drawCircle(ui.Offset.zero, r, g);
  }

  // ---------- лафеты: back — неподвижная часть (рама, салазки), front — откатывается со стволом, over — поверх ----------
  static _P _pt(double H, double sx, double a, double b) => [a * H * sx, b * H];

  static void _fortressBack(ui.Canvas c, double H, double sx, ui.Color wood) {
    _P P(double a, double b) => _pt(H, sx, a, b);
    _fill(c, _rect(P(-1.75, -1.0)[0], P(-1.75, -1.0)[1], 2.75 * H * sx, .06 * H), const ui.Color(0xFF4A4743), -.94 * H, -H);
    _fill(c, _rect(P(.5, -.94)[0], P(.5, -.94)[1], .36 * H * sx, .22 * H), roller, -.72 * H, -.94 * H);
    final slide = _cached(
      'fb|$H|$sx',
      () => _poly([P(.85, -.56), P(-1.62, -.56), P(-1.62, -.72), P(.85, -.72)]),
    );
    _fill(c, slide, tone(wood, -.12), -.56 * H, -.72 * H);
    _grain(c, slide, -1.62 * H, .85 * H, [-.61 * H, -.67 * H], tone(wood, -.12));
    final st = ui.Path();
    for (final a in const [.6, -.1, -.9, -1.5]) {
      final p0 = P(a, -.56), p1 = P(a, -.72);
      st
        ..moveTo(p0[0], p0[1])
        ..lineTo(p1[0], p1[1]);
    }
    c.drawPath(st, _strokeP(fit, math.max(.022 * H, _px)));
    _spoked(c, -1.38 * H * sx, -.83 * H, .11 * H, tone(wood, -.2));
  }

  static void _fortressFront(ui.Canvas c, double H, double sx, ui.Color wood) {
    _P P(double a, double b) => _pt(H, sx, a, b);
    final r = .14 * H;
    final cheek = _cached('ff|$H|$sx', () {
      final q = ui.Path();
      var p = P(.48, -.5);
      q.moveTo(p[0], p[1]);
      p = P(.48, -.08);
      q.lineTo(p[0], p[1]);
      q.lineTo(r, 0);
      q.arcTo(ui.Rect.fromCircle(center: ui.Offset.zero, radius: r), 0, -math.pi, false);
      p = P(-.3, -.03);
      q.lineTo(p[0], p[1]);
      final c1 = P(-.8, -.04), c2 = P(-.88, -.44);
      q.quadraticBezierTo(c1[0], c1[1], c2[0], c2[1]);
      p = P(-.88, -.5);
      q.lineTo(p[0], p[1]);
      return q..close();
    });
    _fill(c, cheek, wood, 0, -.5 * H);
    _grain(c, cheek, -H, .6 * H, [-.2 * H, -.36 * H], wood);
    final a = P(.48, -.47), b = P(-.86, -.47);
    c.drawPath(
      ui.Path()
        ..moveTo(a[0], a[1])
        ..lineTo(b[0], b[1]),
      _strokeP(fit, math.max(.035 * H, _px)),
    );
    for (final p in const [[.36, -.36], [-.15, -.38], [-.55, -.34], [.36, -.15]]) {
      final q = P(p[0], p[1]);
      _bolt(c, q[0], q[1], .026 * H);
    }
    _truck(c, .3 * H * sx, -.505 * H, .055 * H, roller);
    _truck(c, -.68 * H * sx, -.505 * H, .055 * H, roller);
  }

  static void _fieldFront(ui.Canvas c, double H, double sx, ui.Color wood) {
    _P P(double a, double b) => _pt(H, sx, a, b);
    final r = .14 * H;
    final trail = _cached('tf|$H|$sx', () {
      final q = ui.Path();
      void m(double a, double b) {
        final p = P(a, b);
        q.moveTo(p[0], p[1]);
      }

      void l(double a, double b) {
        final p = P(a, b);
        q.lineTo(p[0], p[1]);
      }

      m(.36, -.32);
      l(.36, -.05);
      q.lineTo(r, 0);
      q.arcTo(ui.Rect.fromCircle(center: ui.Offset.zero, radius: r), 0, -math.pi, false);
      l(-.32, -.03);
      l(-2.02, -.82);
      l(-2.1, -1.0);
      l(-1.86, -1.0);
      l(-.5, -.42);
      return q..close();
    });
    _fill(c, trail, wood, 0, -H);
    _grain(c, trail, -2.2 * H, .5 * H, [-.3 * H, -.6 * H], wood);
    final a = P(-1.86, -1.0), b = P(-2.1, -1.0), d = P(-2.04, -.86);
    c.drawPath(
      ui.Path()
        ..moveTo(a[0], a[1])
        ..lineTo(b[0], b[1])
        ..lineTo(d[0], d[1]),
      _strokeP(fit, math.max(.04 * H, _px)),
    );
    for (final p in const [[-.8, -.36], [-1.3, -.6], [-1.7, -.78]]) {
      final q = P(p[0], p[1]);
      _bolt(c, q[0], q[1], .035 * H);
    }
  }

  static void _slideBack(ui.Canvas c, double H, double sx, ui.Color wood) {
    for (final ab in const [[.5, .78], [-1.48, -1.2]]) {
      final a = ab[0], b = ab[1];
      _fill(c, _rect(a * H * sx, -H, (b - a) * H * sx, .2 * H), tone(wood, -.2), -.8 * H, -H);
    }
    _fill(c, _rect(-1.55 * H * sx, -.82 * H, 2.4 * H * sx, .13 * H), tone(wood, -.08), -.69 * H, -.82 * H);
  }

  static void _slideFront(ui.Canvas c, double H, double sx, ui.Color wood) {
    _P P(double a, double b) => _pt(H, sx, a, b);
    final r = .14 * H;
    final cheek = _cached('sf|$H|$sx', () {
      final q = ui.Path();
      var p = P(.42, -.69);
      q.moveTo(p[0], p[1]);
      p = P(.42, -.06);
      q.lineTo(p[0], p[1]);
      q.lineTo(r, 0);
      q.arcTo(ui.Rect.fromCircle(center: ui.Offset.zero, radius: r), 0, -math.pi, false);
      for (final pp in const [[-.32, 0.0], [-.32, -.22], [-.66, -.26], [-.66, -.69]]) {
        p = P(pp[0], pp[1]);
        q.lineTo(p[0], p[1]);
      }
      return q..close();
    });
    _fill(c, cheek, wood, 0, -.69 * H);
    _grain(c, cheek, -.7 * H * sx, .5 * H * sx, [-.25 * H, -.48 * H], wood);
    _cap = ui.StrokeCap.round;
    final a = P(-.5, -.5), b = P(-.85, -.88);
    c.drawPath(
      ui.Path()
        ..moveTo(a[0], a[1])
        ..lineTo(b[0], b[1]),
      _strokeP(fit, math.max(.05 * H, 1.2 * _px)),
    );
    for (final p in const [[.28, -.5], [-.3, -.55], [.28, -.2]]) {
      final q = P(p[0], p[1]);
      _bolt(c, q[0], q[1], .03 * H);
    }
  }

  static void _back(String carriage, ui.Canvas c, double H, double sx, ui.Color wood) {
    switch (carriage) {
      case 'fortress':
        _fortressBack(c, H, sx, wood);
      case 'slide':
        _slideBack(c, H, sx, wood);
    }
  }

  static void _front(String carriage, ui.Canvas c, double H, double sx, ui.Color wood) {
    switch (carriage) {
      case 'fortress':
        _fortressFront(c, H, sx, wood);
      case 'field':
        _fieldFront(c, H, sx, wood);
      case 'slide':
        _slideFront(c, H, sx, wood);
    }
  }

  /// Рисует пушку. [s] — логических px на метр; [dpr] — как у `SceneArt.dpr` (толщины линий — в физических px).
  static void draw(ui.Canvas canvas, double s, GunDrawOpts o, {double dpr = 2}) {
    final H = o.H, sx = o.stretch, wood = o.wood;
    _px = 1 / (s * dpr);
    _cap = ui.StrokeCap.butt;
    canvas.save();
    canvas.translate(o.sx, o.sy);
    canvas.scale(s, -s);
    canvas.rotate(o.frame);
    canvas.scale(o.face.toDouble(), 1);
    if (o.broken == 'wreck') {
      final wreck = _poly([
        [-.32 * H * sx, -H],
        [-.2 * H * sx, -.45 * H],
        [.05 * H, -.6 * H],
        [.28 * H * sx, -.3 * H],
        [.4 * H * sx, -H],
      ]);
      _back(o.carriage, canvas, H, sx, tone(wood, -.3));
      canvas.save();
      canvas.translate(-.05, -.69 * H + o.barrel.D * .45);
      canvas.rotate(-.06);
      final cap = _cap;
      _barrel(canvas, o.barrel, o.iron);
      _cap = cap;
      canvas.restore();
      _fill(canvas, wreck, tone(wood, -.35), -.3 * H, -H);
      canvas.restore();
      return;
    }
    // угол ствола в системе лафета
    var rel = o.angle - o.frame;
    if (o.face < 0) rel = math.pi - rel;
    rel = math.atan2(math.sin(rel), math.cos(rel));
    final rec = o.broken != null ? 0.0 : o.recoil;
    _back(o.carriage, canvas, H, sx, wood);
    canvas.save();
    canvas.translate(-rec * .16, 0); // лафет откатывается с рамы назад
    canvas.save();
    if (o.broken == 'tilt') {
      canvas.translate(0, -.15);
      canvas.rotate(-.25);
    } else {
      canvas.rotate(rel);
    }
    canvas.translate(-rec * .09, 0); // и ствол ещё немного — всего 0,25 м, как прежде
    final cap = _cap;
    _barrel(canvas, o.barrel, o.iron);
    _cap = cap;
    canvas.restore();
    _front(o.carriage, canvas, H, sx, wood);
    _trunnion(canvas, H, o.iron);
    if (o.carriage == 'field') _spoked(canvas, -.05 * H, -.15 * H, .85 * H, wood);
    canvas.restore();
    canvas.restore();
  }
}
