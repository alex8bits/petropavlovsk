import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/render/bake/noise.dart' as nz;
import 'package:petropavlovsk/render/bake/sky_bake.dart';
import 'package:petropavlovsk/render/scene_art.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clampByte: округление к чётному на .5', () {
    expect(clampByte(0.5), 0);
    expect(clampByte(1.5), 2);
    expect(clampByte(2.5), 2);
    expect(clampByte(254.5), 254);
    expect(clampByte(300), 255);
    expect(clampByte(-3), 0);
    expect(clampByte(double.nan), 0);
  });

  test('buildSky совпадает с вебом', () {
    final ref = jsonDecode(File('test/reference/art/sky.json').readAsStringSync()) as Map<String, dynamic>;
    final sw = Stopwatch();
    for (final c in ref['cases'] as List) {
      final id = c['id'] as String, fog = (c['fog'] as num).toDouble();
      expect(nz.seedOf(id), c['seed'], reason: id);
      sw.start();
      final layers = buildSky(c['seed'] as int, fog);
      sw.stop();
      for (final (i, name) in [(0, 'cum'), (1, 'cir')]) {
        final r = c[name] as Map<String, dynamic>, l = layers[i];
        final reason = '$id fog=$fog $name';
        expect(l.w, r['width'], reason: reason);
        expect(l.h, r['height'], reason: reason);
        expect(l.y0, (r['y0'] as num).toDouble(), reason: reason);
        expect(l.y1, (r['y1'] as num).toDouble(), reason: reason);
        for (final s in r['samples'] as List) {
          final k = ((s['y'] as int) * l.w + (s['x'] as int)) * 4;
          final want = (s['rgba'] as List).cast<num>();
          for (int j = 0; j < 4; j++) {
            expect((l.rgba[k + j] - want[j]).abs(), lessThanOrEqualTo(1), reason: '$reason $s ch$j');
          }
        }
        int sum = 0;
        for (final b in l.rgba) {
          sum += b;
        }
        final want = (r['sum'] as num).toDouble();
        expect((sum - want).abs() / (want == 0 ? 1 : want), lessThan(1e-4), reason: '$reason сумма $sum против $want');
      }
    }
    // ignore: avoid_print
    print('buildSky: ${sw.elapsedMilliseconds / 6} мс на пару лент');
  });

  group('SceneArt.prepare', () {
    late GameConfig cfg;
    late BattleCamera cam;
    late Future<List<SkyLayer>> Function(int, double) saved;

    SkyLayer tiny() => SkyLayer(1, 1, 0, 1, Uint8List.fromList([1, 2, 3, 255]));

    setUpAll(() async {
      final data = await loadGameDataFromAssets();
      final level = data.levels.list.first;
      cfg = (Game(data, seed: 1)..start(level, freshProfileMap())).cfg;
      cam = BattleCamera.forGame(const Size(844, 390), cfg);
    });
    setUp(() => saved = SceneArt.skyBuilder);
    tearDown(() => SceneArt.skyBuilder = saved);

    test('два ключа подряд — побеждает последний', () async {
      final gates = <String, Completer<void>>{'a': Completer(), 'b': Completer()};
      SceneArt.skyBuilder = (seed, fog) async {
        await gates[seed == nz.seedOf('a') ? 'a' : 'b']!.future;
        return [tiny(), tiny()];
      };
      final art = SceneArt();
      final fa = art.prepare(cfg: cfg, levelId: 'a', cam: cam, dpr: 2);
      final fb = art.prepare(cfg: cfg, levelId: 'b', cam: cam, dpr: 2);
      gates['b']!.complete();
      await fb;
      gates['a']!.complete();
      await fa;
      expect(art.key, SceneArt.keyFor(cfg: cfg, levelId: 'b', cam: cam, dpr: 2));
      expect(art.ready, isTrue);
      expect(art.skyLayers, hasLength(2));
    });

    test('тот же ключ дважды — один расчёт и тот же Future', () async {
      int calls = 0;
      SceneArt.skyBuilder = (seed, fog) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return [tiny(), tiny()];
      };
      final art = SceneArt();
      final f1 = art.prepare(cfg: cfg, levelId: 'a', cam: cam, dpr: 2);
      final f2 = art.prepare(cfg: cfg, levelId: 'a', cam: cam, dpr: 2);
      expect(identical(f1, f2), isTrue);
      await f1;
      await art.prepare(cfg: cfg, levelId: 'a', cam: cam, dpr: 2);
      expect(calls, 1);
      // другой масштаб — небо не пересчитывается
      final cam2 = BattleCamera.forGame(const Size(640, 360), cfg);
      await art.prepare(cfg: cfg, levelId: 'a', cam: cam2, dpr: 2);
      expect(calls, 1);
      expect(art.key, SceneArt.keyFor(cfg: cfg, levelId: 'a', cam: cam2, dpr: 2));
    });

    test('настоящий расчёт в изоляте даёт картинки', () async {
      final art = SceneArt();
      await art.prepare(cfg: cfg, levelId: 'menu', cam: cam, dpr: 2);
      expect(art.skyLayers, hasLength(2));
      expect(art.skyLayers[0].img.width, 768);
    });
  });
}
