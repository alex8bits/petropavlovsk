// Каустики воды (`Render.buildCaustics`, js/render.js:831-849): лента 12 м, 40 пикселей на метр.
// Без зависимостей от графики — годится для Isolate.run.
import 'dart:math' as math;
import 'dart:typed_data';

import 'noise.dart';
import 'sky_bake.dart' show clampByte;

/// `Render.CAUS_LEN`: длина ленты, м (лента периодична по x).
const int causticsLen = 12;

/// `Render.CAUS_PPM`: пикселей на метр.
const int causticsPpm = 40;

/// `Render.CAUS_H`: высота ленты, м.
const double causticsH = 1.8;

/// Ширина ленты каустик, px.
const int causticsW = causticsLen * causticsPpm;

/// Высота ленты каустик, px.
final int causticsPx = (causticsH * causticsPpm).round();

/// Лента каустик как RGBA без премультипликации (`ImageData`), построчно: светлая сеть тает вглубь.
Uint8List buildCaustics(int seed) {
  const P = causticsPpm, tw = causticsW;
  final th = causticsPx;
  final d = Uint8List(tw * th * 4);
  for (int py = 0; py < th; py++) {
    final depth = py / P, fade = math.exp(-depth / 0.6) * math.min(1.0, depth / 0.08);
    for (int px = 0; px < tw; px++) {
      final x = px / P;
      // Хребты шума: 1 − |2n − 1| в высокой степени — тонкие яркие нити
      final n = fbm(x * 14 / causticsLen, depth / 0.5, 14, seed, 3);
      final c = math.pow(1 - (2 * n - 1).abs(), 7) * fade;
      final k = (py * tw + px) * 4;
      d[k] = 210;
      d[k + 1] = 245;
      d[k + 2] = 255;
      d[k + 3] = clampByte(math.min(255.0, c * 330));
    }
  }
  return d;
}
