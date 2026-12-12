// Небо боя (`Render.buildSky`, js/render.js:1002-1040): две ленты облаков из шума.
// Без зависимостей от графики — годится для Isolate.run.
import 'dart:math' as math;
import 'dart:typed_data';

import 'noise.dart';

/// `Render.SKY_PPM`: пикселей ленты на метр.
const int skyPpm = 8;

/// `Render.SKY_LEN`: длина ленты, м (лента зациклена).
const int skyLen = 96;

/// `Render.SUN`: солнце на небе, м (от него — блики на воде и лучи в толще).
const sun = (x: 38.0, y: 17.0);

/// Лента неба: RGBA без премультипликации (как `ImageData`), покрывает высоты [y0]…[y1] м.
class SkyLayer {
  SkyLayer(this.w, this.h, this.y0, this.y1, this.rgba);
  final int w, h;
  final double y0, y1;
  final Uint8List rgba;
}

/// Запись в `Uint8ClampedArray`: NaN → 0, зажим 0…255, округление к ближнему чётному на .5.
int clampByte(double v) {
  if (v.isNaN) return 0;
  if (v <= 0) return 0;
  if (v >= 255) return 255;
  final fl = v.floorToDouble();
  final d = v - fl;
  int r = fl.toInt();
  if (d > 0.5 || (d == 0.5 && r.isOdd)) r++;
  return r;
}

double _sm(double a, double b, double x) {
  final t = clamp01((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _clamp(double v, double a, double b) => v < a ? a : (v > b ? b : v);

/// `Render.buildSky(seed, fog)`: `[кучевые, перистые]`.
List<SkyLayer> buildSky(int seed, double fog) {
  const ppm = skyPpm, tw = skyLen * skyPpm;
  final lit = mix([255, 253, 247], [226, 230, 234], fog);
  final shade = mix([138, 150, 170], [150, 156, 164], fog);

  // Кучевые: низ ~13,4 м (± 0,9), толща до ~4 м
  double dens(double x, double y) {
    final base = 13.4 + 0.9 * vnoise(x / 16, 0.5, 6, seed + 7);
    final h = (y - base) / 3.8;
    if (h < -0.03 || h > 1.15) return 0;
    final th = 0.53 +
        0.32 * h * h -
        0.04 * (1 - h) +
        0.24 * (vnoise(x / 24, 1.5, 4, seed + 11) - 0.5) -
        0.1 * fog;
    return _clamp((fbm(x / 8, y / 3.2, 12, seed + 3) - th) / 0.11, 0, 1) *
        _sm(-0.03, 0.05, h);
  }

  SkyLayer layer(double y0, double y1, List<double>? Function(double, double) pixel) {
    final h = ((y1 - y0) * ppm).round();
    final data = Uint8List(tw * h * 4);
    for (int py = 0; py < h; py++) {
      for (int px = 0; px < tw; px++) {
        final c = pixel((px + 0.5) / ppm, y1 - (py + 0.5) / ppm);
        if (c == null) continue;
        final k = (py * tw + px) * 4;
        data[k] = clampByte(c[0]);
        data[k + 1] = clampByte(c[1]);
        data[k + 2] = clampByte(c[2]);
        data[k + 3] = clampByte(c[3]);
      }
    }
    return SkyLayer(tw, h, y0, y1, data);
  }

  final cum = layer(12.4, 19.6, (x, y) {
    final d = dens(x, y);
    if (d <= 0) return null;
    final acc = dens(x + 0.45, y + 0.55) +
        dens(x + 0.9, y + 1.1) +
        dens(x + 1.6, y + 1.9);
    final c = mix(
      shade,
      lit,
      _clamp(math.exp(-acc * 0.8) * 0.8 + _clamp((y - 13.4) / 3.5, 0, 1) * 0.25, 0, 1),
    );
    return [c[0], c[1], c[2], math.pow(d, 0.75) * 0.97 * 255];
  });
  final cir = layer(18.8, 21.6, (x, y) {
    final d = _clamp((fbm(x / 12, y / 0.35, 8, seed + 21) - 0.55) / 0.18, 0, 1) *
        _sm(18.8, 19.6, y) *
        (1 - _sm(20.8, 21.6, y));
    return d > 0 ? [248, 250, 255, d * (0.5 - 0.25 * fog) * 255] : null;
  });
  return [cum, cir];
}
