// Земля боя (`GroundArt`, js/ground.js): кромка, карта глубины, фактура из шума по виду берега.
// Без зависимостей от графики — годится для Isolate.run. Векторная часть (клип по кромке,
// тень под бровкой, трава, камни) — в ground_art.dart.
import 'dart:math' as math;
import 'dart:typed_data';

import 'noise.dart';
import 'sky_bake.dart' show clampByte;

/// Точка рельефа, м (как `{x, y}` в JS).
typedef GroundPt = ({double x, double y});

/// Точка нарисованной кромки: положение, крутизна отрезка (0 — ровно, 1 — отвесно),
/// длина дуги от начала профиля и нормаль наружу.
typedef LinePt = ({double x, double y, double steep, double s, double nx, double ny});

/// Прямоугольник земли, м: [x0]…[x1] по ширине, [y0] (низ)…[y1] (верх).
typedef GroundBounds = ({double x0, double x1, double y0, double y1});

/// Палитра вида берега (`GroundArt.pal`).
class GroundPalette {
  const GroundPalette(this.a, this.b, this.dark, this.grass, this.grassD);
  final List<double> a, b, dark, grass, grassD;
}

/// `GroundArt.pal`: палитры по виду берега.
const Map<String, GroundPalette> pal = {
  'sand': GroundPalette([206, 182, 128], [176, 150, 98], [120, 98, 66], [104, 140, 66], [62, 92, 42]),
  'rock': GroundPalette([150, 144, 132], [112, 106, 98], [64, 60, 56], [96, 128, 64], [56, 82, 40]),
  'cliff': GroundPalette([184, 124, 80], [150, 96, 60], [92, 56, 34], [98, 134, 60], [58, 86, 38]),
  'grass': GroundPalette([140, 118, 82], [108, 88, 60], [66, 52, 36], [92, 140, 58], [52, 90, 36]),
};

/// `GroundArt.pal[kind] || GroundArt.pal.sand`.
GroundPalette palOf(String kind) => pal[kind] ?? pal['sand']!;

double _clamp(double v, double a, double b) => v < a ? a : (v > b ? b : v);

/// `GroundArt.outline`: контур поверхности с неровностью по нормали; на пологих участках — почти ровный.
List<LinePt> outline(List<GroundPt> pts, int seed) {
  final out = <LinePt>[];
  double arc = 0;
  for (int i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    final dx = b.x - a.x, dy = b.y - a.y;
    final L = math.sqrt(dx * dx + dy * dy);
    if (L < 1e-6) continue;
    final tx = dx / L, ty = dy / L, nx = -ty, ny = tx; // нормаль наружу (вверх-вправо)
    final steep = ty.abs(); // 0 — ровно, 1 — отвесно
    final N = math.max(1, (L / 0.06).ceil());
    for (int k = (i == 1 ? 0 : 1); k <= N; k++) {
      final t = k / N, s = arc + L * t;
      final amp = 0.04 + 0.22 * steep * steep;
      final off = amp * ((f(s * 0.9, 3.3, seed + 5, 4) - 0.5) * 2.2 + (n(s * 6, 7.1, seed + 9) - 0.5) * 0.5);
      // у концов отрезков и на краях кадра — без смещения по нормали вниз (чтобы пушка и кладка стояли)
      final o = steep < 0.15 ? math.max(0.0, off) * 0.3 : off;
      out.add((x: a.x + dx * t + nx * o, y: a.y + dy * t + ny * o, steep: steep, s: s, nx: nx, ny: ny));
    }
    arc += L;
  }
  return out;
}

/// Высота профиля в точке x (линейно; за краями — крайняя точка), как `Terrain.groundY`.
double _profileY(List<GroundPt> pts, double x) {
  if (x <= pts[0].x) return pts[0].y;
  for (int i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    if (x <= b.x) return b.x > a.x ? a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) : b.y;
  }
  return pts.last.y;
}

/// `GroundArt.bounds` плюс видимая полоса камеры: слева `min(−1,2, camMinX − 0,5)`, справа — не меньше
/// `camMaxX + 0,5`, если земля там выше дна кадра; снизу — не выше `camMinY − 0,5`.
GroundBounds bounds(
  List<GroundPt> pts, {
  required double worldBottom,
  required double worldWidth,
  required double camMinX,
  required double camMaxX,
  required double camMinY,
}) {
  final bottom = worldBottom - 0.5;
  double x1 = -1;
  for (final p in pts) {
    if (p.y > worldBottom - 0.2) x1 = math.max(x1, p.x);
  }
  x1 = math.min(worldWidth + 1, math.max(x1, 6) + 1.5);
  if (_profileY(pts, camMaxX + 0.5) > worldBottom - 0.2) x1 = math.max(x1, camMaxX + 0.5);
  double top = bottom;
  for (final p in pts) {
    if (p.x < x1) top = math.max(top, p.y);
  }
  return (
    x0: math.min(-1.2, camMinX - 0.5),
    x1: x1,
    y0: math.min(bottom, camMinY - 0.5),
    y1: top + 1.2,
  );
}

/// Маска «под кромкой» в сетке `tw × th` при [ppm] (как заливка многоугольника в `depthField`,
/// js/ground.js:65-72, вынос на 2 м за кадр): пиксель внутри, если его центр внутри (ненулевая обмотка).
Uint8List groundMask(List<LinePt> line, GroundBounds B, double ppm, int tw, int th) {
  double X(double x) => (x - B.x0) * ppm;
  double Y(double y) => (B.y1 - y) * ppm;
  final vx = <double>[X(B.x0 - 2), X(B.x0 - 2)];
  final vy = <double>[Y(B.y0 - 2), Y(line[0].y)];
  for (final p in line) {
    vx.add(X(p.x));
    vy.add(Y(p.y));
  }
  vx
    ..add(X(B.x1 + 2))
    ..add(X(B.x1 + 2));
  vy
    ..add(Y(line.last.y))
    ..add(Y(B.y0 - 2));
  final m = Uint8List(tw * th);
  final nv = vx.length;
  final xs = <double>[], dirs = <int>[], order = <int>[];
  for (int py = 0; py < th; py++) {
    final yc = py + 0.5;
    xs.clear();
    dirs.clear();
    for (int i = 0; i < nv; i++) {
      final j = i + 1 == nv ? 0 : i + 1;
      final y1 = vy[i], y2 = vy[j];
      if ((y1 <= yc) == (y2 <= yc)) continue;
      xs.add(vx[i] + (yc - y1) * (vx[j] - vx[i]) / (y2 - y1));
      dirs.add(y2 > y1 ? 1 : -1);
    }
    if (xs.isEmpty) continue;
    order
      ..clear()
      ..addAll(List<int>.generate(xs.length, (k) => k))
      ..sort((a, b) => xs[a].compareTo(xs[b]));
    int wind = 0;
    double start = 0;
    for (final k in order) {
      final was = wind;
      wind += dirs[k];
      if (was == 0 && wind != 0) {
        start = xs[k];
      } else if (was != 0 && wind == 0) {
        final a = math.max(0, (start - 0.5).ceil()), b = math.min(tw, (xs[k] - 0.5).ceil());
        for (int px = a; px < b; px++) {
          m[py * tw + px] = 1;
        }
      }
    }
  }
  return m;
}

/// `GroundArt.depthField` (js/ground.js:73-90): расстояние в пикселях от каждой точки суши до кромки —
/// двухпроходная фаска (1, √2) по маске; не дошедшее ни от одной кромки — `40·ppm`.
Float32List depthField(Uint8List mask, int tw, int th, double ppm) {
  const inf = 1e9, r2 = math.sqrt2;
  final d = Float32List(tw * th);
  for (int i = 0; i < tw * th; i++) {
    d[i] = mask[i] != 0 ? inf : 0;
  }
  for (int y = 0; y < th; y++) {
    for (int x = 0; x < tw; x++) {
      final i = y * tw + x;
      if (d[i] == 0) continue;
      double v = d[i];
      if (x > 0) v = math.min(v, d[i - 1] + 1);
      if (y > 0) {
        v = math.min(v, d[i - tw] + 1);
        if (x > 0) v = math.min(v, d[i - tw - 1] + r2);
        if (x < tw - 1) v = math.min(v, d[i - tw + 1] + r2);
      }
      d[i] = v;
    }
  }
  for (int y = th - 1; y >= 0; y--) {
    for (int x = tw - 1; x >= 0; x--) {
      final i = y * tw + x;
      if (d[i] == 0) continue;
      double v = d[i];
      if (x < tw - 1) v = math.min(v, d[i + 1] + 1);
      if (y < th - 1) {
        v = math.min(v, d[i + tw] + 1);
        if (x < tw - 1) v = math.min(v, d[i + tw + 1] + r2);
        if (x > 0) v = math.min(v, d[i + tw - 1] + r2);
      }
      d[i] = v;
    }
  }
  for (int i = 0; i < tw * th; i++) {
    if (d[i] >= inf) d[i] = 40 * ppm; // глубоко внутри
  }
  return d;
}

/// `GroundArt.pixel`: цвет фактуры (RGB, без округления) в точке ([x], [y]) м на глубине [d] м
/// под кромкой при наклоне профиля [sl].
List<double> pixel(double x, double y, double d, double sl, String kind, int seed, double water) {
  final P = palOf(kind), sd = seed;
  final big = f(x * 0.35, y * 0.35, sd + 1, 4), fine = n(x * 14, y * 14, sd + 2);
  List<double> c;
  if (kind == 'rock') {
    // пласты: горизонтальные слои с наклоном, рваные вертикальные трещины, грань слоя сверху светлее
    final yy = y + x * 0.12 + (big - 0.5) * 0.8;
    final layer = (yy * 1.6).floor();
    final fy = yy * 1.6 - layer;
    final lid = hash2(layer, 0, sd + 3);
    final q = cell(x * 0.7 + lid * 9, yy * 1.6, sd + 4);
    final crackV = _clamp((q.d2 - q.d1) / 0.12, 0, 1);
    c = mix(P.b, P.a, 0.25 + 0.55 * lid + 0.25 * (q.id - 0.5) + 0.3 * (big - 0.5));
    c = mix(c, const [235, 228, 210], 0.22 * _clamp((fy - 0.82) / 0.12, 0, 1));
    c = mix(c, P.dark, 0.55 * _clamp((0.1 - fy) / 0.1, 0, 1));
    c = mix(P.dark, c, 0.45 + 0.55 * crackV);
    c = mix(c, const [96, 112, 80], 0.25 * _clamp((f(x * 1.5, y * 1.5, sd + 12, 3) - 0.62) / 0.1, 0, 1)); // лишайник
  } else if (kind == 'cliff') {
    // глина: промоины — вертикальные потёки, пласты с прослойками
    final streak = f(x * 3.2, y * 0.25, sd + 4, 3);
    final band = 0.5 + 0.5 * math.sin(y * 4.2 + big * 5);
    c = mix(P.b, P.a, 0.25 + 0.5 * band * 0.6 + 0.5 * (big - 0.5));
    c = mix(c, P.dark, _clamp((0.42 - streak) * 2.2, 0, 0.5));
    final peb = cell(x * 4, y * 4, sd + 5);
    if (peb.d1 < 0.14 && peb.id > 0.7) c = mix(const [140, 128, 112], const [180, 170, 152], peb.id);
  } else if (kind == 'sand') {
    // песок: зерно, косые слои, галька ближе к воде
    final band = 0.5 + 0.5 * math.sin((y - x * 0.15) * 6 + big * 4);
    c = mix(P.b, P.a, 0.4 + 0.3 * band + 0.4 * (big - 0.5));
    c = mix(c, P.dark, 0.18 * (fine > 0.8 ? 1 : 0));
    final peb = cell(x * 6, y * 6, sd + 6);
    final nearW = _clamp(1 - (y - water).abs() / 1.4, 0, 1);
    if (peb.d1 < 0.22 && peb.id > 0.85 - 0.4 * nearW) {
      c = mix(const [120, 112, 100], const [176, 168, 154], peb.id * (1 - peb.d1 * 3));
    }
  } else {
    // задернованный склон: тёмная почва, корни, камни
    final band = 0.5 + 0.5 * math.sin(y * 3 + big * 6);
    c = mix(P.b, P.a, 0.35 + 0.3 * band + 0.4 * (big - 0.5));
    final peb = cell(x * 2.2, y * 2.2, sd + 7);
    if (peb.d1 < 0.2 && peb.id > 0.82) c = mix(const [100, 98, 92], const [150, 146, 136], 1 - peb.d1 * 4);
    final root = n(x * 9 + y * 3, y * 9, sd + 8);
    if (d < 0.6 && (root - 0.5).abs() < 0.025) c = mix(c, P.dark, 0.6);
  }
  // зерно
  c = mix(c, const [0, 0, 0], (fine - 0.5) * 0.12);
  // почвенный слой под дёрном
  if (d < 0.35 && y > water + 0.3 && sl.abs() < 2) {
    c = mix(c, P.dark, 0.45 * (1 - d / 0.35) * (kind == 'rock' ? 0.5 : 1));
  }
  // свет: кромка к солнцу светлее, вглубь темнее
  c = mix(c, const [255, 246, 220], 0.16 * _clamp(1 - d / 0.25, 0, 1) * (sl < -0.3 ? 1 : 0.4));
  c = mix(c, const [20, 16, 12], _clamp(d / 12, 0, 0.25));
  // мокрая полоса у воды и под водой
  final wet = _clamp(1 - (y - water) / 0.5, 0, 1) * _clamp(1 - d / 0.5, 0, 1);
  c = mix(c, mix(c, const [40, 50, 48], 0.6), wet * 0.75);
  return c;
}

/// Запечённая земля: прямоугольник [B], кромка [line], фактура `texW × texH` RGBA при [ppm] пикс/м.
class GroundBake {
  GroundBake({
    required this.B,
    required this.line,
    required this.texW,
    required this.texH,
    required this.texRgba,
    required this.ppm,
    required this.kind,
    required this.seed,
    required this.water,
  });

  final GroundBounds B;
  final List<LinePt> line;
  final int texW, texH;
  final Uint8List texRgba;
  final double ppm;
  final String kind;
  final int seed;
  final double water;
}

/// `GroundArt.build` без векторной части: кромка, маска, карта глубины, фактура в пониженном
/// разрешении `ppm = min(pxPerM, 22)`. [pxPerM] — физические пиксели на метр итоговой картинки.
GroundBake bakeGround({
  required List<GroundPt> pts,
  required int seed,
  required String kind,
  required double water,
  required double worldBottom,
  required double worldWidth,
  required double camMinX,
  required double camMaxX,
  required double camMinY,
  required double pxPerM,
}) {
  final B = bounds(
    pts,
    worldBottom: worldBottom,
    worldWidth: worldWidth,
    camMinX: camMinX,
    camMaxX: camMaxX,
    camMinY: camMinY,
  );
  final line = outline(pts, seed);
  final ppm = math.min(pxPerM, 22.0);
  final tw = ((B.x1 - B.x0) * ppm).ceil(), th = ((B.y1 - B.y0) * ppm).ceil();
  // Глубина под нарисованной кромкой (а не под физической линией): карта расстояний по маске контура
  final d = depthField(groundMask(line, B, ppm, tw, th), tw, th, ppm);
  final D = Uint8List(tw * th * 4);
  // Наклон зависит только от столбца — считаем один раз (тот же результат, что slopeAt на каждый тексел)
  final slopes = List<double>.generate(tw, (px) => slopeAt(pts, B.x0 + (px + 0.5) / ppm));
  for (int py = 0; py < th; py++) {
    final y = B.y1 - (py + 0.5) / ppm;
    for (int px = 0; px < tw; px++) {
      final x = B.x0 + (px + 0.5) / ppm;
      final sl = slopes[px];
      final c = pixel(x, y, d[py * tw + px] / ppm, sl, kind, seed, water);
      final k = (py * tw + px) * 4;
      D[k] = clampByte(c[0]);
      D[k + 1] = clampByte(c[1]);
      D[k + 2] = clampByte(c[2]);
      D[k + 3] = 255;
    }
  }
  return GroundBake(
    B: B,
    line: line,
    texW: tw,
    texH: th,
    texRgba: D,
    ppm: ppm,
    kind: kind,
    seed: seed,
    water: water,
  );
}
