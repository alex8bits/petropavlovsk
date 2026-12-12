// Шум веба (js/render.js: hash2, vnoise, fbm; js/ground.js: seedOf, n, f, clamp, mix, cell, slopeAt)
// с точной 32-битной семантикой JS. Без зависимостей от графики — годится для Isolate.run.
import 'dart:math' as math;

/// `Math.imul`: младшие 32 бита произведения, знаковые. Через 16-битные половины — верно и в dart2js.
int imul(int a, int b) {
  final ua = a.toUnsigned(32), ub = b.toUnsigned(32);
  final ah = (ua >> 16) & 0xffff, al = ua & 0xffff;
  final bh = (ub >> 16) & 0xffff, bl = ub & 0xffff;
  return (al * bl + (((ah * bl + al * bh) & 0xffff) << 16)).toSigned(32);
}

/// `Render.hash2`: хеш целой клетки в [0, 1).
double hash2(int i, int j, int seed) {
  int h = (imul(i, 374761393) + imul(j, 668265263) + imul(seed, 982451653))
      .toSigned(32);
  h = imul(h ^ (h.toUnsigned(32) >> 13), 1274126177);
  h = (h ^ (h.toUnsigned(32) >> 16)).toSigned(32);
  return h.toUnsigned(32) / 4294967296;
}

/// `Render.vnoise`: value noise, по x периодический (P клеток).
double vnoise(double x, double y, int P, int seed) {
  final ix = x.floor(), iy = y.floor();
  final fx = x - ix, fy = y - iy;
  final u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  final i0 = ((ix.remainder(P)) + P).remainder(P), i1 = (i0 + 1).remainder(P);
  final a = hash2(i0, iy, seed), b = hash2(i1, iy, seed);
  final c = hash2(i0, iy + 1, seed), d = hash2(i1, iy + 1, seed);
  return a + (b - a) * u + (c + (d - c) * u - a - (b - a) * u) * v;
}

/// `Render.fbm`: октава `o` — зерно `seed + 17·o`, период `P·2^o`.
double fbm(double x, double y, int P, int seed, [int oct = 5]) {
  double s = 0, a = 0.5, n = 0;
  int f = 1;
  for (int o = 0; o < oct; o++) {
    s += a * vnoise(x * f, y * f, P * f, seed + o * 17);
    n += a;
    a *= 0.5;
    f *= 2;
  }
  return s / n;
}

/// `GroundArt.seedOf`: зерно из id уровня (16 бит).
int seedOf(String id) {
  int s = 0;
  for (final c in id.codeUnits) {
    s = (imul(s, 31) + c).toSigned(32);
  }
  return s & 0xffff;
}

const int _big = 1 << 20;

/// `GroundArt.n`: vnoise без периода.
double n(double x, double y, int seed) => vnoise(x, y, _big, seed);

/// `GroundArt.f`: fbm без периода.
double f(double x, double y, int seed, [int oct = 4]) =>
    fbm(x, y, _big, seed, oct);

/// `GroundArt.clamp(v, 0, 1)`.
double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// `GroundArt.mix`: смесь двух цветов-троек.
List<double> mix(List<double> a, List<double> b, double k) => [
  a[0] + (b[0] - a[0]) * k,
  a[1] + (b[1] - a[1]) * k,
  a[2] + (b[2] - a[2]) * k,
];

/// `GroundArt.cell`: ячеистый шум — расстояния до ближайшей и второй точки, id ячейки.
({double d1, double d2, double id}) cell(double x, double y, int seed) {
  final ix = x.floor(), iy = y.floor();
  double d1 = 9, d2 = 9, id = 0;
  for (int j = -1; j <= 1; j++) {
    for (int i = -1; i <= 1; i++) {
      final cx = ix + i, cy = iy + j;
      final px = cx + hash2(cx, cy, seed), py = cy + hash2(cx, cy, seed + 1);
      final dx = x - px, dy = y - py;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < d1) {
        d2 = d1;
        d1 = d;
        id = hash2(cx, cy, seed + 2);
      } else if (d < d2) {
        d2 = d;
      }
    }
  }
  return (d1: d1, d2: d2, id: id);
}

/// `GroundArt.slopeAt`: наклон профиля (точки x, y слева направо) в точке x.
double slopeAt(List<({double x, double y})> pts, double x) {
  for (int i = 1; i < pts.length; i++) {
    if (x <= pts[i].x && pts[i].x > pts[i - 1].x) {
      return (pts[i].y - pts[i - 1].y) / (pts[i].x - pts[i - 1].x);
    }
  }
  return 0;
}
