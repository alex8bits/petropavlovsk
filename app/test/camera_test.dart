import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';

void main() {
  test('камера: туда-обратно, края мира', () {
    for (final size in const [Size(844, 390), Size(1600, 720)]) {
      final cam = BattleCamera(size);
      for (final x in [-3.0, 0.0, 12.5, 48.0]) {
        expect(cam.wx(cam.sx(x)), closeTo(x, 1e-9));
      }
      for (final y in [-5.5, 0.0, 8.0, 21.5]) {
        expect(cam.wy(cam.sy(y)), closeTo(y, 1e-9));
      }
      expect(cam.sy(21.5), cam.top);
      expect(cam.sx(0), cam.left);
    }
    final wide = BattleCamera(const Size(844, 390));
    expect(wide.minX, lessThan(0));
    expect(wide.maxX, greaterThan(48));
  });
}
