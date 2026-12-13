import 'dart:math';

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

({Particles ps, Physics ph, GameConfig cfg}) _make(int seed,
    {bool enabled = true, Random? fx}) {
  final data = loadGameData();
  final cfg = buildConfig(data, data.levels.get('training')!, freshProfileMap());
  final ph = Physics(basePhysicsConfig)..create();
  return (
    ps: Particles(cfg: cfg, physics: ph, fx: fx ?? Random(seed), enabled: enabled),
    ph: ph,
    cfg: cfg,
  );
}

void main() {
  test('spawn: умолчания JS', () {
    final m = _make(1);
    m.ps.spawn(Particle(type: 'drop', x: 1, y: 2));
    final p = m.ps.list.single;
    expect([p.life, p.max, p.g, p.size, p.alpha], [1, 1, -9.8, 0.1, 1]);
  });

  test('spawn smoke: grow = size + 0,5 max, tau, drag, lift, g = 0', () {
    final m = _make(1);
    m.ps.spawn(Particle(type: 'smoke', x: 0, y: 0, size: 0.2, max: 4, g: 0.9));
    final p = m.ps.list.single;
    expect(p.grow, closeTo(0.2 + 2, 1e-12));
    expect(p.tau, 2);
    expect(p.drag, 1.8);
    expect(p.lift, closeTo(0.5, 1e-12));
    expect(p.g, 0);
    expect(p.peak, 0.5);
    expect(p.tex, inInclusiveRange(0, 5));
  });

  test('ring: не больше 24, 25-й вытесняет первый', () {
    final m = _make(1);
    for (var i = 0; i < 25; i++) {
      m.ps.ring(i.toDouble(), 0.1);
    }
    expect(m.ps.rings.length, 24);
    expect(m.ps.rings.first.x, 1);
  });

  test('ringHeight: 0 без кругов, не 0 при круге', () {
    final m = _make(1);
    expect(m.ps.ringHeight(5, 0), 0);
    m.ps.ring(5, 0.2);
    expect(m.ps.ringHeight(5, 0.05), isNot(0));
  });

  test('splinters не превышает cfg.splinters.max', () {
    final m = _make(2);
    for (var i = 0; i < 200; i++) {
      m.ps.splinters(0, 10, 1000);
    }
    final n = m.ps.list.where((p) => p.type == 'splinter').length;
    expect(n, m.cfg.splinters.max);
  });

  test('enabled: false — ничего не создаёт и не тратит fx', () {
    final fx = Random(7), control = Random(7);
    final m = _make(0, enabled: false, fx: fx);
    m.ps.splash(5, m.ph.waterY(5), 10);
    m.ps.blast(1, 1);
    m.ps.gunSmoke(0, 0, 1, 0, 3);
    m.ps.waterBlast(3, 2, 0.5);
    m.ps.splinters(0, 0, 500);
    m.ps.ring(1, 0.1);
    m.ps.update(0.1);
    expect(m.ps.list, isEmpty);
    expect(m.ps.rings, isEmpty);
    expect(m.ps.ringHeight(1, 0), 0);
    expect(fx.nextDouble(), control.nextDouble());
  });

  test('update убирает частицы с life <= 0', () {
    final m = _make(1);
    m.ps.spawn(Particle(type: 'spark', x: 0, y: 5, life: 0.05, max: 0.05));
    m.ps.spawn(Particle(type: 'spark', x: 0, y: 5, life: 1, max: 1));
    m.ps.update(0.1);
    expect(m.ps.list.length, 1);
  });

  test('splash(x, y, 10) даёт drop и одно кольцо', () {
    final m = _make(4);
    m.ps.splash(5, m.ph.waterY(5), 10);
    expect(m.ps.list.where((p) => p.type == 'drop'), isNotEmpty);
    expect(m.ps.rings.length, 1);
    expect(m.ps.list.where((p) => p.type == 'foam').length, 1);
  });

  test('одинаковое зерно — одинаковые частицы', () {
    final a = _make(9), b = _make(9);
    a.ps.blast(2, 3);
    b.ps.blast(2, 3);
    expect(a.ps.list.length, b.ps.list.length);
    expect(a.ps.list[5].vx, b.ps.list[5].vx);
  });
}
