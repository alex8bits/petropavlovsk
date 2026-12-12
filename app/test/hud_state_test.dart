import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/hud_state.dart';
import 'package:petropavlovsk/battle/perf.dart';
import 'package:petropavlovsk/data/asset_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameData data;
  setUpAll(() async => data = await loadGameDataFromAssets());

  Game battle(String id) {
    final g = Game(data, seed: 1, effects: false);
    g.start(data.levels.get(id)!, freshProfileMap());
    g.paused = true;
    for (var i = 0; i < 60; i++) {
      g.step(1 / 60);
    }
    return g;
  }

  test('снимок без шага равен себе', () {
    final g = battle('training');
    expect(HudState.from(g), HudState.from(g));
    expect(HudState.from(g).hashCode, HudState.from(g).hashCode);
  });

  test('угол меняет снимок', () {
    final g = battle('training');
    final a = HudState.from(g);
    g.cannon!.angle += 5;
    expect(HudState.from(g), isNot(a));
  });

  test('после выстрела — перезарядка', () {
    final g = battle('training');
    g.playerFire();
    g.step(1 / 60);
    expect(HudState.from(g).fire, FireState.reloading);
  });

  test('бой у ковша', () {
    final g = battle('aurora-defence');
    final h = HudState.from(g);
    expect(h.fortress, isNull);
    expect(h.allies.length, 2);
    expect(h.gunsLabel, 'Пушки поддержки');
  });

  test('PerfMeter', () {
    final m = PerfMeter();
    for (var i = 0; i < 31; i++) {
      m.stepTime(const Duration(microseconds: 800));
      m.paintTime(const Duration(milliseconds: 2));
      m.frame(1 / 60);
    }
    expect(m.ready, isTrue);
    expect(
      m.summary(312),
      'FPS 60  step 0.8/0.8 ms  paint 2.0/2.0 ms  build 0.0/0.0 ms  raster 0.0/0.0 ms  bodies 312',
    );
    expect(m.ready, isFalse);
  });
}
