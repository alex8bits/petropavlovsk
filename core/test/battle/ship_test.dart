import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:forge2d/forge2d.dart' hide Particle;
import 'package:test/test.dart';

void main() {
  final data = loadGameData();

  /// Бой training без спавна уровня и без частиц.
  Game started({int seed = 1, GameEvents events = const NoEvents()}) {
    final g = Game(data, seed: seed, effects: false, events: events);
    g.start(data.levels.get('training')!, freshProfileMap());
    g.paused = true;
    g.spawnIndex = g.cfg.fleet.length;
    return g;
  }

  void steps(Game g, int n) {
    for (var i = 0; i < n; i++) {
      g.step(g.cfg.world.step);
    }
  }

  /// Фрегат у x = 30 на спокойной воде, пушки молчат, 2 с успокоения.
  Ship frigate(Game g, {String type = 'frigate'}) {
    final s = g.entities.createShip(type, 30, 30);
    for (final c in s.cannons) {
      c.fireTimer = 1e9;
    }
    g.ships.add(s);
    steps(g, 120);
    return s;
  }

  // Сила очага — как от попадания калёного ядра из печи (cfg.fire.ignite × heat 1 = 0,5). При силе 1 свежий фрегат
  // сгорает и в вебе: тушение −0,02/с даёт ≈ 50 с горения и ≈ 450 HP (45%) ещё без гибели людей.
  test('пожар у палубы (попадание калёного): потушен за 90 с, корпус теряет 5–30%', () {
    final g = started();
    final s = frigate(g);
    final p = s.hull.worldPoint(Vector2(0, s.hh));
    g.ignite(s, p.x, p.y, g.cfg.fire.ignite);
    expect(s.fires, hasLength(1));
    final hp0 = s.hp;
    var out = -1.0;
    for (var i = 0; i < 90 * 60; i++) {
      g.step(g.cfg.world.step);
      if (out < 0 && s.fires.isEmpty) out = (i + 1) / 60;
    }
    final loss = (hp0 - s.hp) / s.maxHp;
    print('пожар: потушен за ${out.toStringAsFixed(1)} с, потеря корпуса ${(loss * 100).toStringAsFixed(1)}%, '
        'людей ${s.men}/${s.menMax}');
    expect(s.alive, isTrue);
    expect(s.fires, isEmpty);
    expect(loss, inInclusiveRange(0.05, 0.30));
  });

  test('1 пробоина в днище: заделана за ≈ 8 с, затем вода откачивается', () {
    final g = started();
    final s = frigate(g);
    final p = s.hull.worldPoint(Vector2(0, -s.hh + 0.05));
    g.holeHull(s, p.x, p.y);
    expect(s.leaks, hasLength(1));
    var t = 0.0;
    while (s.leaks.isNotEmpty && t < 30) {
      g.step(g.cfg.world.step);
      t += g.cfg.world.step;
    }
    final atPatch = s.water / s.holdArea;
    steps(g, 20 * 60);
    final later = s.water / s.holdArea;
    print('1 пробоина: заделана за ${t.toStringAsFixed(2)} с, вода ${(atPatch * 100).toStringAsFixed(1)}% → '
        'через 20 с ${(later * 100).toStringAsFixed(1)}%');
    expect(s.alive, isTrue);
    expect(t, closeTo(g.cfg.flood.leak.patchTime, 1));
    expect(atPatch, greaterThan(0));
    expect(later, lessThan(atPatch));
  });

  test('2 пробоины сразу: воды меньше 75% трюма, корабль на плаву', () {
    final g = started();
    final s = frigate(g);
    final bw = s.halfWidthAt(-s.hh);
    for (final lx in [-bw * 0.5, bw * 0.5]) {
      final p = s.hull.worldPoint(Vector2(lx, -s.hh + 0.05));
      g.holeHull(s, p.x, p.y);
    }
    expect(s.leaks, hasLength(2));
    var maxW = 0.0;
    for (var i = 0; i < 60 * 60; i++) {
      g.step(g.cfg.world.step);
      maxW = math.max(maxW, s.water / s.holdArea);
    }
    print('2 пробоины: максимум воды ${(maxW * 100).toStringAsFixed(1)}% трюма');
    expect(s.alive, isTrue);
    expect(s.leaks, isEmpty);
    expect(maxW, lessThan(g.cfg.flood.sinkFraction));
  });

  test('killShip: 2 пробоины-обломка, sink один раз, убран не позже 45 с', () {
    final ev = RecordingEvents();
    final g = started(events: ev);
    final s = frigate(g);
    g.killShip(s);
    expect(s.alive, isFalse);
    expect(s.hp, 0);
    expect(s.deadAt, g.time);
    final W = g.cfg.flood.wreck;
    expect(s.leaks, hasLength(W.holes));
    for (final h in s.leaks) {
      expect(h.wreck, isTrue);
      expect(h.left, double.infinity);
      expect(h.mul, W.flowMul);
    }
    expect(g.sunk, 1);
    g.killShip(s); // повторно — ничего
    expect(g.sunk, 1);
    var t = 0.0;
    while (!s.removed && t < 50) {
      g.step(g.cfg.world.step);
      t += g.cfg.world.step;
    }
    print('гибель: убран через ${t.toStringAsFixed(1)} с');
    expect(s.removed, isTrue);
    expect(t, lessThanOrEqualTo(45.1));
    expect(ev.log.where((e) => e.name == 'sink'), hasLength(1));
  });

  test('3 ядра в трюме: каждое выброшено за 9–11 с, в последнюю секунду легче', () {
    final g = started();
    final s = frigate(g);
    final J = g.cfg.ships.jettison;
    final balls = <Ball>[];
    for (final lx in [-0.6, 0.0, 0.6]) {
      final p = s.hull.worldPoint(Vector2(lx, -s.hh + s.wall + 0.3));
      final b = g.entities.createBall('iron', 'player', p.x, p.y, 0, 0, born: g.time);
      g.balls.add(b);
      balls.add(b);
      expect(g.inHullOf(s, b.body.position), isTrue);
    }
    final mass0 = [for (final b in balls) b.body.mass];
    final gone = List<double>.filled(3, -1);
    final lighter = List<bool>.filled(3, false);
    var t = 0.0;
    while (gone.any((x) => x < 0) && t < 20) {
      g.step(g.cfg.world.step);
      t += g.cfg.world.step;
      for (var i = 0; i < 3; i++) {
        final b = balls[i];
        if (gone[i] < 0 && !b.alive) gone[i] = t;
        if (b.alive && (b.jettison ?? 0) > J.time - J.fade && b.body.mass < mass0[i]) lighter[i] = true;
      }
    }
    print('выброс ядер: ${gone.map((x) => x.toStringAsFixed(2)).join(', ')} с');
    for (var i = 0; i < 3; i++) {
      expect(gone[i], inInclusiveRange(9, 11));
      expect(lighter[i], isTrue);
    }
    expect(s.alive, isTrue);
  });

  test('отступление: hp = 25% → routed и retreat; у щита — нет', () {
    final g = started();
    final s = frigate(g);
    s.hp = 0.25 * s.maxHp;
    g.updateShipDamage(s);
    expect(s.routed, isTrue);
    expect(s.retreat, isTrue);
    final t = g.entities.createShip('target', 20, 20);
    g.ships.add(t);
    t.hp = 0.1 * t.maxHp;
    g.updateShipDamage(t);
    expect(t.routed, isFalse);
    expect(t.retreat, isFalse);
  });

  test('мачта: разрыв сварки нижней секции → lostFrom 0, sailFrac меньше, crash', () {
    final ev = RecordingEvents();
    final g = started(events: ev);
    final s = frigate(g);
    g.updateShipDamage(s);
    expect(s.sailFrac, 1);
    final M = s.masts.first, j = M.sections.first.downJoint;
    expect(j, isNotNull);
    ev.log.clear();
    g.physics.breakJoint(j!);
    g.updateShipDamage(s);
    expect(M.lostFrom, 0);
    expect(s.sailFrac, closeTo(1 - 1 / s.masts.length, 1e-12));
    expect(ev.log.where((e) => e.name == 'crash'), hasLength(1));
    g.updateShipDamage(s); // повторно — звука нет
    expect(ev.log.where((e) => e.name == 'crash'), hasLength(1));
  });

  test('loseCrew: среднее за 1000 вызовов — по формуле (±3%)', () {
    final g = started();
    final s = frigate(g);
    const e = 2.3; // ожидаемо погибших за вызов
    final dmg = e * s.maxHp / (s.menMax * g.cfg.ships.crewLoss.hit);
    var dead = 0;
    for (var i = 0; i < 1000; i++) {
      s.men = s.menMax;
      g.loseCrew(s, dmg, 'hit');
      dead += s.menMax - s.men;
    }
    final mean = dead / 1000;
    print('loseCrew: среднее $mean при ожидании $e');
    expect(mean, closeTo(e, e * 0.03));
    // Без урона и у корабля без людей — ничего
    s.men = s.menMax;
    g.loseCrew(s, 0, 'fire');
    expect(s.men, s.menMax);
  });
}
