import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/render/bake/ground_bake.dart';
import 'package:petropavlovsk/render/bake/noise.dart' as nz;
import 'package:petropavlovsk/render/ground_art.dart';
import 'package:petropavlovsk/render/scene_art.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ref = jsonDecode(File('test/reference/art/ground.json').readAsStringSync()) as Map<String, dynamic>;
  double d(Object? v) => (v as num).toDouble();

  test('outline совпадает с вебом', () {
    for (final o in ref['outlines'] as List) {
      final pts = [for (final p in o['pts'] as List) (x: d(p['x']), y: d(p['y']))];
      final seed = o['seed'] as int;
      expect(nz.seedOf(o['level'] as String), seed, reason: o['level']);
      final line = outline(pts, seed);
      final reason = '${o['battery']} ${o['level']}';
      expect(line.length, o['length'], reason: reason);
      final first = o['first'] as List;
      for (int i = 0; i < first.length; i++) {
        final w = first[i], g = line[i];
        for (final (name, a, b) in [
          ('x', g.x, w['x']),
          ('y', g.y, w['y']),
          ('steep', g.steep, w['steep']),
          ('s', g.s, w['s']),
          ('nx', g.nx, w['nx']),
          ('ny', g.ny, w['ny']),
        ]) {
          expect((a - d(b)).abs(), lessThanOrEqualTo(1e-9), reason: '$reason #$i $name');
        }
      }
    }
  });

  test('pixel совпадает с вебом', () {
    double worst = 0;
    for (final p in ref['pixels'] as List) {
      final kind = p['kind'] as String, seed = p['seed'] as int, water = d(p['water']);
      for (final s in p['samples'] as List) {
        final c = pixel(d(s['x']), d(s['y']), d(s['d']), d(s['sl']), kind, seed, water);
        final want = (s['rgb'] as List).map(d).toList();
        for (int j = 0; j < 3; j++) {
          final diff = (c[j] - want[j]).abs();
          if (diff > worst) worst = diff;
          expect(diff, lessThanOrEqualTo(1), reason: '$kind $s ch$j');
        }
      }
    }
    // ignore: avoid_print
    print('pixel: наибольшее расхождение с вебом $worst');
  });

  test('depthField: фаска на квадратной маске', () {
    const tw = 11, th = 9;
    final mask = Uint8List(tw * th);
    for (int y = 1; y < th - 1; y++) {
      for (int x = 1; x < tw - 1; x++) {
        mask[y * tw + x] = 1;
      }
    }
    final f = depthField(mask, tw, th, 22);
    // Кромка — рамка в один пиксель: прямой шаг (1) не длиннее пары диагоналей (2·√2),
    // поэтому расстояние — до ближайшей стороны рамки.
    for (int y = 0; y < th; y++) {
      for (int x = 0; x < tw; x++) {
        final want = [x, y, tw - 1 - x, th - 1 - y].reduce((a, b) => a < b ? a : b).toDouble();
        expect(f[y * tw + x], want, reason: '($x, $y)');
      }
    }
    expect(f[4 * tw + 5], 4); // центр
    expect(f[4 * tw + 1], 1); // у края
    // Маска сплошная — кромки нет: «глубоко внутри»
    final full = depthField(Uint8List(16)..fillRange(0, 16, 1), 4, 4, 22);
    expect(full.every((v) => v == 40 * 22), isTrue);
    // Одна точка кромки в углу: по диагонали — √2 (во float32)
    final m2 = Uint8List(9)..fillRange(1, 9, 1);
    final f2 = depthField(m2, 3, 3, 22);
    expect(f2[4], closeTo(1.4142135, 1e-6));
    expect(f2[8], closeTo(2 * 1.4142135, 1e-6));
  });

  test('groundMask: центр пикселя внутри многоугольника', () {
    // ровная кромка на высоте 1 м, ppm 2 — внутри строки с центром ниже кромки
    final line = <LinePt>[
      (x: 0.0, y: 1.0, steep: 0.0, s: 0.0, nx: 0.0, ny: 1.0),
      (x: 4.0, y: 1.0, steep: 0.0, s: 4.0, nx: 0.0, ny: 1.0),
    ];
    const B = (x0: 0.0, x1: 4.0, y0: 0.0, y1: 2.0);
    final m = groundMask(line, B, 2, 8, 4);
    for (int y = 0; y < 4; y++) {
      for (int x = 0; x < 8; x++) {
        expect(m[y * 8 + x], y >= 2 ? 1 : 0, reason: '($x, $y)');
      }
    }
  });

  test('bakeGround и composeGround для боя 12 на 844 × 390 × 2', () async {
    final data = await loadGameDataFromAssets();
    final level = data.levels.list[11];
    final cfg = (Game(data, seed: 1)..start(level, freshProfileMap())).cfg;
    final cam = BattleCamera.forGame(const Size(844, 390), cfg);
    final params = GroundBakeParams.of(cfg, level.id, cam, 2);
    final sw = Stopwatch()..start();
    final g = params.bake();
    final bakeMs = sw.elapsedMilliseconds;
    expect(g.B.x0, lessThanOrEqualTo(cam.minX - 0.5));
    expect(g.texRgba.length, g.texW * g.texH * 4);
    sw.reset();
    final img = await composeGround(g, params.pxPerM);
    final composeMs = sw.elapsedMilliseconds;
    expect(img.img.width, ((g.B.x1 - g.B.x0) * params.pxPerM).ceil());
    // ignore: avoid_print
    print('bakeGround ${level.id}: $bakeMs мс (фактура ${g.texW}×${g.texH}, ppm ${g.ppm}), '
        'composeGround: $composeMs мс (${img.img.width}×${img.img.height})');
    final art = SceneArt();
    await art.prepare(cfg: cfg, levelId: level.id, cam: cam, dpr: 2);
    expect(art.ground, isNotNull);
    final clip = groundClipPath(cam, art);
    expect(clip, isNotNull);
    expect(identical(groundClipPath(cam, art), clip), isTrue);
    img.dispose();
  });
}
