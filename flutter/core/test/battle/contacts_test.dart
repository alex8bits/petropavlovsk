import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

void main() {
  final data = loadGameData();

  /// Бой без спавна уровня (cfg.fleet не трогаем — spawnIndex за концом списка), без частиц.
  Game started(String id, {int seed = 1, GameEvents events = const NoEvents()}) {
    final g = Game(data, seed: seed, effects: false, events: events);
    g.start(data.levels.get(id)!, freshProfileMap());
    g.paused = true;
    g.spawnIndex = g.cfg.fleet.length;
    return g;
  }

  void steps(Game g, int n) {
    for (var i = 0; i < n; i++) {
      g.step(g.cfg.world.step);
      expect(g.impacts, isEmpty, reason: 'impacts очищается в processImpacts');
    }
  }

  /// Ядро слева от корпуса над водой (на доле up высоты борта), летит вправо со скоростью (v, vy).
  /// Над водой — чтобы ball.hits не получил +2 за вход в воду.
  Ball shootAt(Game g, Ship s, Object owner, {double v = 15, double vy = 0, double up = 0.3, String type = 'iron'}) {
    final p = s.hull.position;
    final b = g.entities.createBall(type, owner, p.x - s.halfWidthAt(0) - 0.6, p.y + s.hh * up, v, vy, born: g.time);
    g.balls.add(b);
    return b;
  }

  test('ядро игрока в корпус фрегата: урон, одно попадание, точность', () {
    final g = started('krasny-yar');
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    steps(g, 60);
    expect(s.hp, s.maxHp);
    final b = shootAt(g, s, 'player');
    for (var i = 0; i < 60 && s.hp == s.maxHp; i++) {
      steps(g, 1);
    }
    expect(s.hp, lessThan(s.maxHp));
    expect(b.hits, 1);
    expect(g.hits, 1);
    expect(b.scored, isTrue);
  });

  test('ядро корабля не задевает свой корабль (ownHit)', () {
    final g = started('krasny-yar');
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    steps(g, 60);
    expect(g.ownHit(g.entities.createBall('iron', s, 0, 10, 0, 0, born: 0), s), isTrue);
    final b = shootAt(g, s, s, v: 25, vy: 2.5, up: 0.5);
    final far = s.hull.position.x + s.halfWidthAt(0);
    steps(g, 20);
    expect(s.hp, s.maxHp);
    expect(b.hits, 0);
    expect(b.body.position.x, greaterThan(far));
    // Контроль: тот же выстрел чужим ядром попадает
    final c = shootAt(g, s, 'player', v: 25, vy: 2.5, up: 0.5);
    steps(g, 20);
    expect(c.hits, greaterThan(0));
    expect(s.hp, lessThan(s.maxHp));
  });

  test('бой 7: ядро игрока проходит сквозь своих', () {
    final g = started('aurora-defence');
    steps(g, 30);
    final dvina = g.allies.firstWhere((a) => !a.key);
    final hp = [for (final a in g.allies) a.hp];
    final b = shootAt(g, dvina, 'player', v: 25, vy: 2.5, up: 0.5);
    final far = dvina.hull.position.x + dvina.halfWidthAt(0);
    steps(g, 20);
    expect([for (final a in g.allies) a.hp], hp);
    expect(b.hits, 0);
    expect(b.body.position.x, greaterThan(far));
    // Контроль: тот же выстрел ядром врага попадает
    final enemy = g.entities.createShip('frigate', 40, 40);
    g.ships.add(enemy);
    final c = shootAt(g, dvina, enemy, v: 25, vy: 2.5, up: 0.5);
    steps(g, 20);
    expect(c.hits, greaterThan(0));
    expect(dvina.hp, lessThan(dvina.maxHp));
  });

  test('два корабля в одной точке не расталкиваются', () {
    final g = started('krasny-yar');
    final a = g.entities.createShip('frigate', 30, 30);
    final b = g.entities.createShip('frigate', 30, 30);
    g.ships
      ..add(a)
      ..add(b);
    double dist() => (a.hull.position - b.hull.position).length;
    final d0 = dist();
    steps(g, 120);
    expect(dist(), lessThanOrEqualTo(d0 + 0.05));
  });

  test('passesThin: мачта задевается в доле mastHitChance, бросок один на мачту', () {
    final g = started('krasny-yar');
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    final mast = s.masts.first;
    expect(mast.sections.length, 3);
    final ball = g.entities.createBall('iron', 'player', 0, 10, 0, 0, born: 0);
    var hit = 0;
    const n = 400;
    for (var i = 0; i < n; i++) {
      g.rng = math.Random(1000 + i);
      ball.rolls.clear();
      final pass = g.passesThin(ball, mast.sections[0]);
      if (!pass) hit++;
      // Остальные секции той же мачты — то же решение, без нового броска
      expect(g.passesThin(ball, mast.sections[1]), pass);
      expect(g.passesThin(ball, mast.sections[2]), pass);
      expect(ball.rolls.length, 1);
      expect(identical(ball.rolls.keys.single, mast), isTrue);
    }
    expect(hit / n, closeTo(g.cfg.ships.mastHitChance, 0.05));
  });

  test('вражеское ядро по кирпичу: урон × shellPower', () {
    final g = started('krasny-yar');
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    final br = g.fortress.firstWhere((b) => b.alive);
    final p = br.body.position;
    final iron = g.cfg.balls['iron']!;
    final energy = 0.3 * br.hp / (g.cfg.ships.shellPower * g.cfg.brick.damagePerJoule * iron.damage);
    final hp0 = br.hp;
    final enemy = g.entities.createBall('iron', s, 0, 10, 0, 0, born: 0);
    g.impacts.add((ball: enemy, target: br, energy: energy, x: p.x, y: p.y));
    g.processImpacts();
    expect(g.impacts, isEmpty);
    expect(br.hp, closeTo(hp0 - energy * g.cfg.ships.shellPower * g.cfg.brick.damagePerJoule * iron.damage, 1e-9));

    // Ядро игрока — без усиления
    final br2 = g.fortress.lastWhere((b) => b.alive && !identical(b, br));
    final p2 = br2.body.position, hp2 = br2.hp;
    final mine = g.entities.createBall('iron', 'player', 0, 10, 0, 0, born: 0);
    g.impacts.add((ball: mine, target: br2, energy: energy, x: p2.x, y: p2.y));
    g.processImpacts();
    expect(br2.hp, closeTo(hp2 - energy * g.cfg.brick.damagePerJoule * iron.damage, 1e-9));
  });

  test('пушка игрока под ударом теряет hp, в ремонте — нет', () {
    final g = started('krasny-yar');
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    final c = g.cannon!;
    final enemy = g.entities.createBall('iron', s, 0, 10, 0, 0, born: 0);
    final energy = 0.2 * c.hp / 0.106;
    final hp0 = c.hp;
    g.impacts.add((ball: enemy, target: c, energy: energy, x: c.pivot.x, y: c.pivot.y));
    g.processImpacts();
    expect(c.hp, closeTo(hp0 - energy * 0.106, 1e-9));

    c.repair = 5;
    final hp1 = c.hp;
    g.impacts.add((ball: enemy, target: c, energy: energy, x: c.pivot.x, y: c.pivot.y));
    g.processImpacts();
    expect(c.hp, hp1);
  });

  test('звук удара по материалу и порогу', () {
    final ev = RecordingEvents();
    final g = started('krasny-yar', events: ev);
    final br = g.fortress.first;
    g.impactSound(br, 1, 400);
    g.impactSound(br, 1, 400 * 0.1 * 0.1); // power 0,1 < 0,15 — тихо
    g.impactSound(g.cannon!, 1, 400);
    g.impactSound(g.ground!, 1, 400);
    expect([for (final e in ev.log) e.name], ['stone', 'metal', 'earth']);
  });
}
