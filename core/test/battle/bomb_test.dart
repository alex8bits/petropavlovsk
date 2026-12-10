import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

void main() {
  final data = loadGameData();

  /// Бой без спавна уровня, без частиц.
  Game started(String id, {int seed = 1}) {
    final g = Game(data, seed: seed, effects: false);
    g.start(data.levels.get(id)!, freshProfileMap());
    g.paused = true;
    g.spawnIndex = g.cfg.fleet.length;
    return g;
  }

  void steps(Game g, int n) {
    for (var i = 0; i < n; i++) {
      g.step(g.cfg.world.step);
    }
  }

  /// Фрегат у x = 30, успокоившийся на воде.
  Ship frigate(Game g) {
    final s = g.entities.createShip('frigate', 30, 30);
    g.ships.add(s);
    steps(g, 60);
    return s;
  }

  Ball bomb(Game g, double x, double y, {double vx = 0, double vy = 0, Object owner = 'player'}) {
    final b = g.entities.createBall('bomb', owner, x, y, vx, vy, born: g.time);
    g.balls.add(b);
    return b;
  }

  test('взрыв в 0,5 м от борта: корпус теряет blast.hull × k', () {
    final g = started('krasny-yar');
    final s = frigate(g);
    final p = s.hull.position;
    final y = p.y + s.hh * 0.3;
    // Точка в 0,5 м левее левого края корпуса (по AABB)
    var left = double.infinity;
    for (final f in s.hull.fixtures) {
      left = math.min(left, f.getAABB(0).lowerBound.x);
    }
    final x = left - 0.5;
    final b = bomb(g, x, y);
    var d = g.distToBody(s.hull, x, y);
    for (final br in s.bricks) {
      if (br.alive && d > 0) d = math.min(d, g.distToBody(br.body, x, y));
    }
    final k = math.max(0.0, 1 - d / g.cfg.blast.radius);
    expect(k, greaterThan(0));
    final hp = s.hp;
    g.explode(b);
    expect(s.hp, closeTo(hp - g.cfg.blast.hull * k, 1e-9));
    expect(b.alive, isFalse);
    expect(b.fuse, isFalse);
    expect(g.hits, 1, reason: 'бомба игрока задела корабль — попадание');
  });

  test('осколки: 2 × shardAngles, общий burst, groupIndex −7, скорость shardSpeed', () {
    final g = started('krasny-yar');
    final x = 30.0, y = g.physics.waterY(30) + 3;
    final b = bomb(g, x, y);
    final before = g.balls.length;
    g.explode(b);
    final shards = g.balls.sublist(before);
    final X = g.cfg.blast;
    expect(shards.length, 2 * X.shardAngles.length);
    final burst = shards.first.burst;
    expect(burst, isNotNull);
    for (final s in shards) {
      expect(s.type, 'shard');
      expect(identical(s.burst, burst), isTrue);
      expect(s.body.fixtures.first.filterData.groupIndex, -7);
      expect(s.body.linearVelocity.length, closeTo(X.shardSpeed, 1e-5));
      expect(s.hits, 0);
      expect(s.born, g.time);
    }
  });

  test('под водой: осколки медленнее (× shardSpeedWater), hits == 2', () {
    final g = started('krasny-yar');
    final x = 30.0, y = g.physics.waterY(30) - 1.5;
    final b = bomb(g, x, y);
    final before = g.balls.length;
    g.explode(b);
    final shards = g.balls.sublist(before);
    final X = g.cfg.blast;
    expect(shards.length, 2 * X.shardAngles.length);
    for (final s in shards) {
      expect(s.body.linearVelocity.length, closeTo(X.shardSpeed * X.shardSpeedWater, 1e-5));
      expect(s.hits, 2);
      expect(s.inWater, isTrue);
      expect(s.wasWet, isTrue);
    }
  });

  test('взрыв у мачты не рвёт её соединения', () {
    final g = started('krasny-yar');
    final s = frigate(g);
    final sec = s.masts.first.sections[1];
    final p = sec.body.position;
    final masts = [for (final br in s.bricks) if (br.tag == 'mast') br];
    final down = {for (final br in masts) br: br.downJoint};
    expect(down.values.every((j) => j != null), isTrue);
    g.explode(bomb(g, p.x + 0.3, p.y));
    for (final br in masts) {
      expect(br.alive, isTrue);
      expect(br.joints.contains(down[br]), isTrue);
      expect(g.physics.jointData.containsKey(down[br]), isTrue);
    }
  });

  test('бомба, упавшая в воду без удара, не взрывается', () {
    final g = started('krasny-yar');
    final b = bomb(g, 30, g.physics.waterY(30) + 1.5, vy: -3);
    steps(g, 180);
    expect(b.wasWet, isTrue);
    expect(b.fuseTimer, isNull);
    expect(b.fuse, isTrue);
  });

  test('бомба, ударившая в корпус, взрывается через blast.delay', () {
    final g = started('krasny-yar');
    final s = frigate(g);
    final p = s.hull.position;
    final b = bomb(g, p.x - s.halfWidthAt(0) - 0.6, p.y + s.hh * 0.3, vx: 15);
    var n0 = -1;
    for (var i = 0; i < 120 && n0 < 0; i++) {
      steps(g, 1);
      if (b.fuseTimer != null) n0 = i;
    }
    expect(n0, greaterThanOrEqualTo(0), reason: 'удар поджёг трубку');
    final hp = s.hp;
    var n1 = -1;
    for (var i = n0 + 1; i < n0 + 120 && n1 < 0; i++) {
      steps(g, 1);
      if (!b.alive) n1 = i;
    }
    final want = (g.cfg.blast.delay / g.cfg.world.step).round();
    expect((n1 - n0 - want).abs(), lessThanOrEqualTo(1));
    expect(b.fuse, isFalse, reason: 'убрана взрывом, а не по иной причине');
    expect(s.hp, lessThan(hp));
  });
}
