import 'dart:typed_data';

/// Копия RGBA с премультиплицированной альфой (RGB × A / 255).
///
/// Заготовки считаются как `ImageData` веба — без премультипликации (так их проверяют эталоны JS),
/// а `ui.decodeImageFromPixels(..., PixelFormat.rgba8888, ...)` ждёт премультиплицированные байты.
/// Без этого полупрозрачные края облаков, каустик и клубов дыма светились бы плашками.
Uint8List premultiplied(Uint8List rgba) {
  final out = Uint8List(rgba.length);
  for (int k = 0; k < rgba.length; k += 4) {
    final a = rgba[k + 3];
    if (a == 255) {
      out[k] = rgba[k];
      out[k + 1] = rgba[k + 1];
      out[k + 2] = rgba[k + 2];
    } else if (a != 0) {
      out[k] = (rgba[k] * a + 127) ~/ 255;
      out[k + 1] = (rgba[k + 1] * a + 127) ~/ 255;
      out[k + 2] = (rgba[k + 2] * a + 127) ~/ 255;
    }
    out[k + 3] = a;
  }
  return out;
}
