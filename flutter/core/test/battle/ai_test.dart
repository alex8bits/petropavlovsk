import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

void main() {
  final data = loadGameData();
  LevelDef lvl(String id) => data.levels.get(id)!;

  Game started(String id, {int seed = 3, Map<String, Object?>? profile}) {
    final g = Game(data, seed: seed, effects: false);
    g.start(lvl(id), profile ?? freshProfileMap());
    g.paused = true;
    return g;
  }

  test('krasny-yar, игрок молчит: корабли стреляют, крепость или пушка страдают', () {
    final g = started('krasny-yar');
    final dt = g.cfg.world.step;
    var enemyShots = 0;
    final seen = <Ball>{};
    for (var i = 0; i < 120 * 60; i++) {
      g.step(dt);
      for (final b in g.balls) {
        if (b.owner is Ship && seen.add(b)) enemyShots++;
      }
    }
    expect(enemyShots, greaterThan(0));
    final r = g.results();
    expect((r.integrity ?? 1) < 1 || g.cannon!.hp < g.cannon!.maxHp, isTrue);
  });

  test('пушка крепости стреляет по цели в 32 м, ядра fromFort', () {
    final g = started('krasny-yar', profile: maxedProfileMap(data.workshop));
    expect(g.cfg.fortGuns.count, greaterThan(0));
    expect(g.fortGuns, isNotEmpty);
    final dt = g.cfg.world.step;
    var fromFort = 0;
    final seen = <Ball>{};
    for (var i = 0; i < 180 * 60; i++) {
      g.step(dt);
      for (final b in g.balls) {
        if (b.fromFort && seen.add(b)) fromFort++;
      }
    }
    expect(fromFort, greaterThan(0));
  });

  test('бой 7: враг бьёт по своим кораблям', () {
    final g = started('aurora-defence');
    final dt = g.cfg.world.step;
    for (var i = 0; i < 60 * 60; i++) {
      g.step(dt);
    }
    expect(g.allies.any((s) => s.hp < s.maxHp), isTrue);
  });

  test('разбитый корабль не целится', () {
    final g = started('krasny-yar');
    final dt = g.cfg.world.step;
    for (var i = 0; i < 90 * 60; i++) {
      g.step(dt);
    }
    final s = g.ships.firstWhere((s) => s.alive && !s.ally);
    s.routed = true;
    s.retreat = true;
    for (final gun in s.cannons) {
      gun.aimPending = (t: 1, powder: 3);
    }
    g.step(dt);
    expect(s.cannons.every((c) => c.aimPending == null), isTrue);
  });

  test('пассив до конца: поражение', () {
    final g = started('krasny-yar');
    final dt = g.cfg.world.step;
    final sw = Stopwatch()..start();
    for (var i = 0; i < 900 * 60 && g.state == 'play'; i++) {
      g.step(dt);
    }
    // ignore: avoid_print
    print('passive krasny-yar: state=${g.state} t=${g.time.toStringAsFixed(1)} wall=${sw.elapsedMilliseconds} ms');
    expect(g.state, 'lose');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
