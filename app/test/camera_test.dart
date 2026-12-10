import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/battle/scene_painter.dart';
import 'package:petropavlovsk/data/asset_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('рисунок боя не бросает исключений', () async {
    final data = await loadGameDataFromAssets();
    final auroraId = data.levels.list.firstWhere((l) => l.battery == 'aurora').id;
    for (final id in ['training', auroraId]) {
      final game = Game(data, seed: 1)..start(data.levels.get(id)!, freshProfileMap());
      for (var i = 0; i < 120; i++) {
        game.step(1 / 60);
      }
      const size = Size(844, 390);
      final canvas = Canvas(PictureRecorder());
      paintScene(canvas, size, game, BattleCamera.forGame(size, game.cfg));
    }
  });
}
