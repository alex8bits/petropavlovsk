import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/render/bake/caustics_bake.dart';
import 'package:petropavlovsk/render/water_art.dart';

Map<String, dynamic> _ref(String name) =>
    jsonDecode(File('test/reference/art/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildCaustics совпадает с вебом', () {
    final sw = Stopwatch();
    for (final c in _ref('caustics.json')['cases'] as List) {
      final seed = c['seed'] as int;
      sw.start();
      final px = buildCaustics(seed);
      sw.stop();
      expect(c['width'], causticsW);
      expect(c['height'], causticsPx);
      expect(px.length, causticsW * causticsPx * 4);
      for (final s in c['samples'] as List) {
        final k = ((s['y'] as int) * causticsW + (s['x'] as int)) * 4;
        final want = (s['rgba'] as List).cast<num>();
        for (int j = 0; j < 4; j++) {
          expect((px[k + j] - want[j]).abs(), lessThanOrEqualTo(1), reason: 'seed $seed $s ch$j');
        }
      }
      int sum = 0;
      for (final b in px) {
        sum += b;
      }
      final want = (c['sum'] as num).toDouble();
      expect((sum - want).abs() / want, lessThan(1e-4), reason: 'seed $seed сумма $sum против $want');
    }
    // ignore: avoid_print
    print('buildCaustics: ${sw.elapsedMilliseconds / 2} мс на ленту');
  });

  test('seabedItems совпадает с вебом', () {
    final art = WaterArt();
    for (final c in _ref('seabed.json')['cases'] as List) {
      final id = c['id'] as String;
      final got = art.seabedItems(id, (c['width'] as num).toDouble());
      final want = c['items'] as List;
      expect(got.length, want.length, reason: id);
      for (int i = 0; i < want.length; i++) {
        final w = want[i] as Map<String, dynamic>, g = got[i];
        expect((g.x - (w['x'] as num)).abs(), lessThan(1e-12), reason: '$id #$i x');
        expect(g.kind, w['kind'], reason: '$id #$i');
        expect((g.size - (w['size'] as num)).abs(), lessThan(1e-12), reason: '$id #$i size');
        expect(g.n, w['n'], reason: '$id #$i n');
        expect((g.ph - (w['ph'] as num)).abs(), lessThan(1e-12), reason: '$id #$i ph');
      }
    }
  });

  test('waterExtra: круг и бурун складываются по формуле веба', () async {
    final data = await loadGameDataFromAssets();
    final game = Game(data, seed: 1)..start(data.levels.list.first, freshProfileMap());
    final art = WaterArt();
    final t = game.physics.time;

    // без возмущений — ноль
    expect(art.waterExtra(10, t, game.particles), 0);

    // круг в момент падения: яма и два совпавших пакета (age = 0, front = 0, sg = 0,22)
    game.particles.ring(20, 0.2);
    double ring(double x) {
      final u = x - 20;
      return -0.2 * 1.4 * math.exp(-u * u / 0.06) + 2 * 0.2 * math.cos(u * 7.5) * math.exp(-u * u / (2 * 0.22 * 0.22));
    }

    expect(art.waterExtra(20.1, t, game.particles), closeTo(ring(20.1), 1e-9));
    expect(art.waterExtra(25, t, game.particles), closeTo(0, 1e-12));

    // бурун: вершина горба в 0,12 м перед носом, ширина 0,4 м
    art.bows = const [(x: 30.0, dir: 1, a: 0.2)];
    expect(art.waterExtra(30.12, t, game.particles), closeTo(0.2, 1e-12));
    expect(art.waterExtra(30.12 + 0.4, t, game.particles), closeTo(0.2 * math.exp(-1), 1e-12));
    art.bows = const [(x: 30.0, dir: -1, a: 0.2)];
    expect(art.waterExtra(30 - 0.12, t, game.particles), closeTo(0.2, 1e-12));
    expect(art.waterExtra(30.12, t, game.particles), closeTo(0.2 * math.exp(-0.36), 1e-12)); // u = −0,12
    expect(art.waterExtra(31.5, t, game.particles), 0); // u = −1,5 — вне горба

    // рябь кромки = две волны + возмущения
    final x = 20.1;
    final base = 0.022 * math.sin(x * 9.1 - t * 5.3) + 0.014 * math.sin(x * 15.7 + t * 7.1);
    art.bows = const [];
    expect(art.waterRipple(x, t, game.particles), closeTo(base + ring(x), 1e-9));
  });
}
