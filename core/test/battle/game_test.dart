import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

void main() {
  final data = loadGameData();
  LevelDef lvl(String id) => data.levels.get(id)!;

  Game started(String id, {int seed = 1, bool effects = false, GameEvents events = const NoEvents(), Map<String, Object?>? profile}) {
    final g = Game(data, seed: seed, effects: effects, events: events);
    g.start(lvl(id), profile ?? freshProfileMap());
    g.paused = true;
    return g;
  }

  /// Бой krasny-yar: выстрел каждые 2 с (20°, 3 мешка); позиции кораблей и ядер в конце.
  List<double> run(Game g, int steps) {
    final dt = g.cfg.world.step;
    for (var i = 0; i < steps; i++) {
      if (i % 120 == 0) {
        g.cannon!
          ..angle = 20
          ..powder = 3;
        g.playerFire();
      }
      g.step(dt);
    }
    return [
      g.time,
      g.shots.toDouble(),
      for (final s in g.ships) ...[s.hull.position.x, s.hull.position.y, s.hull.angle],
      for (final b in g.balls) ...[b.body.position.x, b.body.position.y],
    ];
  }

  test('бой 1: корабли появляются и идут к stopX', () {
    final g = started('training');
    final dt = g.cfg.world.step;
    g.step(dt);
    expect(g.ships, isNotEmpty);
    final first = g.ships.first;
    final x0 = first.hull.position.x;
    for (var i = 1; i < 600; i++) {
      g.step(dt);
    }
    expect(g.ships.length, greaterThan(0));
    expect(first.hull.position.x, lessThan(x0 - 1));
    expect(first.hull.position.x, greaterThan(first.stopX - 1));
  });

  test('повторяемость по зерну', () {
    final a = run(started('krasny-yar', seed: 7), 1200);
    final b = run(started('krasny-yar', seed: 7), 1200);
    expect(a[1], greaterThan(0));
    expect(a, b);
  });

  test('эффекты не влияют на исход', () {
    final a = run(started('krasny-yar', seed: 7, effects: false), 1200);
    final g = started('krasny-yar', seed: 7, effects: true);
    final b = run(g, 1200);
    expect(g.particles.list, isNotEmpty);
    expect(a, b);
  });

  test('playerFire: мало пороха — empty, выстрела нет', () {
    final ev = RecordingEvents();
    final g = started('krasny-yar', events: ev);
    g.powder = 0;
    g.playerFire();
    expect(ev.log.last.name, 'empty');
    expect(g.shots, 0);
    expect(g.balls, isEmpty);
  });

  test('playerFire: купленная бомба списывается, подарок — нет', () {
    final g = started('krasny-yar');
    final spent = <String>[];
    g.onAmmoSpent = spent.add;
    g.ammo['bomb'] = 1;
    expect(g.ballTypes(), containsAllInOrder(['iron', 'bomb']));
    g.cannon!.ballType = 'bomb';
    g.playerFire();
    expect(g.shots, 1);
    expect(g.balls.single.type, 'bomb');
    expect(g.cannon!.ballType, 'iron');
    expect(spent, ['bomb']);
    expect(g.ammoLeft('bomb'), 0);
    expect(g.ammoLeft('iron'), double.infinity);

    final h = started('krasny-yar');
    final spent2 = <String>[];
    h.onAmmoSpent = spent2.add;
    h.ammo['bomb'] = 1;
    h.ammoGift['bomb'] = 1;
    h.cannon!.ballType = 'bomb';
    h.playerFire();
    expect(h.ammoGift['bomb'], 0);
    expect(spent2, isEmpty);
  });

  test('подвоз пороха: +1 за resupplyEvery, у ковша — нет', () {
    final g = started('krasny-yar');
    final dt = g.cfg.world.step, every = g.cfg.powderStore.resupplyEvery;
    g.powder = 50;
    final n = (every / dt).floor();
    for (var i = 0; i < n - 5; i++) {
      g.step(dt);
    }
    expect(g.powder, 50);
    for (var i = 0; i < 10; i++) {
      g.step(dt);
    }
    expect(g.powder, 51);

    final h = started('aurora-defence');
    h.powder = 10;
    for (var i = 0; i < 2 * n; i++) {
      h.step(dt);
    }
    expect(h.powder, 10);
    expect(h.powderTimer, 0);
  });

  test('checkEnd: все потоплены — победа и первая звезда', () {
    final g = started('krasny-yar');
    g.sunk = g.cfg.fleet.length;
    g.spawnIndex = g.cfg.fleet.length;
    g.checkEnd();
    expect(g.state, 'win');
    expect(g.message, 'Все корабли потоплены!');
    final r = g.results();
    expect(r.stars[0], isTrue);
    expect(r.total, g.cfg.fleet.length);
    expect(r.toBattleResult().win, isTrue);
  });

  test('бой 7 у ковша: свои корабли, пушка на «Авроре», пушки поддержки', () {
    final g = started('aurora-defence', profile: maxedProfileMap(data.workshop));
    expect(g.allies.length, 2);
    expect(g.cannon!.host, same(g.allies.first));
    expect(g.fortGuns.length, g.cfg.fortGuns.count < 2 ? g.cfg.fortGuns.count : 2);
    expect(g.fortGuns.length, greaterThan(0));
    expect(g.fortress, isEmpty);
    expect(g.results().integrity, isNull);
  });
}
