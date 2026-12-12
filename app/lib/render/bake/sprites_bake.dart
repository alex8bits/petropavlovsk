// Заготовки частиц: клубы дыма и языки пламени (js/render.js: puffSet, flameSet).
// Без зависимостей от графики — годится для Isolate.run. Байты — как ImageData веба (без премультипликации).
import 'dart:math' as math;
import 'dart:typed_data';

import 'noise.dart';
import 'sky_bake.dart' show clampByte;

/// `Render.SMOKE_COLORS`: основные цвета дыма — для них заготовки готовятся заранее.
const List<List<double>> smokeColors = [
  [228, 226, 218],
  [220, 220, 215],
  [180, 170, 155],
  [235, 242, 248],
  [75, 70, 64],
  [105, 102, 98],
  [60, 55, 50],
];

/// Водяная пыль столба брызг (`Particles.splash`) — в `SMOKE_COLORS` веба её нет, там набор собирается на лету;
/// порт готовит его заранее вместе с основными.
const List<double> waterDustColor = [242, 246, 250];

const int puffSize = 96, flameW = 48, flameH = 80, spriteVariants = 6;

/// Ключ кэша клубов: цвет, огрублённый до 8 уровней (`color.map(c => c >> 3).join()`).
String puffKey(List<double> color) => color.map((c) => c.toInt() >> 3).join(',');

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// `Render.puffSet(color)`: 6 заготовок 96 × 96 RGBA построчно.
List<Uint8List> puffSet(List<double> color) {
  const size = puffSize, big = 1 << 20;
  final light = [for (final c in color) math.min(255.0, c * 1.08 + 10)];
  final dark = [for (final c in color) c * 0.6];
  final set = <Uint8List>[];
  for (int v = 0; v < spriteVariants; v++) {
    final d = Uint8List(size * size * 4);
    final seed = v + 1;
    for (int py = 0; py < size; py++) {
      for (int px = 0; px < size; px++) {
        final u = (px + 0.5) / size * 2 - 1, w = (py + 0.5) / size * 2 - 1;
        final n = fbm(u * 2.3 + seed * 7.1 + 50, w * 2.3 + seed * 3.7 + 50, big, seed, 4);
        final m = _clamp01(((1 - math.sqrt(u * u + w * w)) + (n - 0.5) * 1.1 - 0.02) / 0.48);
        if (m <= 0) continue;
        final l = _clamp01(0.5 + 0.3 * (u * 0.6 - w * 0.9) + (n - 0.5));
        final k = (py * size + px) * 4;
        for (int c = 0; c < 3; c++) {
          d[k + c] = clampByte(dark[c] + (light[c] - dark[c]) * l);
        }
        d[k + 3] = clampByte(m * m * (3 - 2 * m) * 255);
      }
    }
    set.add(d);
  }
  return set;
}

const List<(double, List<double>)> _heatStops = [
  (0, [150, 30, 10]),
  (0.25, [225, 85, 25]),
  (0.55, [255, 170, 60]),
  (0.8, [255, 230, 150]),
  (1, [255, 250, 225]),
];

List<double> _heatColor(double h) {
  for (int i = 1; i < _heatStops.length; i++) {
    if (h <= _heatStops[i].$1) {
      final (a, ca) = _heatStops[i - 1];
      final (b, cb) = _heatStops[i];
      final k = (h - a) / (b - a);
      return [for (int j = 0; j < 3; j++) ca[j] + (cb[j] - ca[j]) * k];
    }
  }
  return _heatStops.last.$2;
}

/// `Render.flameSet()`: 6 заготовок 48 × 80 RGBA построчно.
List<Uint8List> flameSet() {
  const w = flameW, h = flameH, big = 1 << 20;
  final set = <Uint8List>[];
  for (int v = 0; v < spriteVariants; v++) {
    final d = Uint8List(w * h * 4);
    final seed = 40 + v;
    for (int py = 0; py < h; py++) {
      for (int px = 0; px < w; px++) {
        final u = (px + 0.5) / w * 2 - 1, t = 1 - (py + 0.5) / h; // t: 0 — низ, 1 — макушка
        final n = fbm(u * 1.6 + seed * 5.3 + 50, t * 2.4 + seed * 2.1 + 50, big, seed, 4);
        final hw = t < 0.28
            ? 0.8 * math.sqrt(math.max(0.0, 1 - math.pow((0.28 - t) / 0.28, 2)))
            : 0.8 * math.pow(math.max(0.0, 1 - (t - 0.28) / 0.72), 0.8);
        if (hw <= 0) continue;
        final m = 1 - (u + (n - 0.5) * 0.9 * t).abs() / hw + (n - 0.5) * 0.5;
        if (m <= 0) continue;
        final al = math.min(1.0, m / 0.3), c = _heatColor(math.min(1.0, m * (1.25 - t * 0.7)));
        final k = (py * w + px) * 4;
        d[k] = clampByte(c[0]);
        d[k + 1] = clampByte(c[1]);
        d[k + 2] = clampByte(c[2]);
        d[k + 3] = clampByte(al * al * (3 - 2 * al) * 255);
      }
    }
    set.add(d);
  }
  return set;
}
