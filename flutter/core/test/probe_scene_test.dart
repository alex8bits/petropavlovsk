import 'dart:io';

import 'package:core/core.dart';
import 'package:test/test.dart';

const double _dt = 1 / 60;

ProbeScene _cemetery({int seed = 1}) {
  final sc = ProbeScene(
    cfg: const ProbeConfig(shore: cemeteryShore, fortress: cemeteryFortress),
    seed: seed,
  );
  sc.addShore(cemeteryShore);
  sc.addFortress(cemeteryFortress, cemeteryShore);
  return sc;
}

void _run(ProbeScene sc, int steps) {
  for (int i = 0; i < steps; i++) {
    sc.step(_dt);
  }
}

Map<String, Object> _noTimings(Map<String, Object> m) =>
    Map.of(m)..removeWhere((k, _) => k.startsWith('stepMs'));

void main() {
  test('покой: кладка кладбища стоит 10 с', () {
    final sc = _cemetery();
    expect(sc.jointsTotalAtBuild, 163);
    _run(sc, 600);
    final m = sc.metrics();
    stdout.writeln('S1 покой: $m');
    expect(m['jointsBroken'], 0);
    expect(sc.integrity(), 1.0);
    expect(sc.maxBrickDrift(), lessThan(0.02)); // planck: 0.0098
  });

  test('плавучесть: фрегат на воде 10 с', () {
    final sc = ProbeScene();
    sc.addShore(baseShore);
    final ship = sc.addFrigate(30);
    _run(sc, 600);
    final m = sc.metrics();
    stdout.writeln('фрегат: $m');
    // planck (S3, 5–35 с): hullYMean 2.83, rollRms 5.7°
    expect(ship.hull.position.y, inExclusiveRange(2.0, 3.2));
    expect((m['rollDeg'] as double).abs(), lessThan(15));
    expect(sc.mastJointsBroken(), 0);
  });

  test('удар: одиночное ядро в стену', () {
    final sc = _cemetery();
    sc.fire('iron', 14, 9.6, -20, 1);
    _run(sc, 180);
    final m = sc.metrics();
    stdout.writeln('удар: $m');
    expect(
      (m['bricksDestroyed'] as int) + (m['jointsBroken'] as int),
      greaterThan(0),
    );
  });

  test('повторяемость при одном зерне', () {
    Map<String, Object> once() {
      final sc = _cemetery(seed: 7);
      sc.fire('iron', 14, 9.6, -20, 1);
      _run(sc, 120);
      sc.fire('iron', 14, 10.0, -20, 1);
      _run(sc, 120);
      return _noTimings(sc.metrics());
    }

    expect(once(), equals(once()));
  });

  test('корабли проходят сквозь друг друга', () {
    final sc = ProbeScene();
    sc.addShore(baseShore);
    final a = sc.addFrigate(18, targetV: 0.6);
    final b = sc.addFrigate(34, targetV: -0.6);
    expect(sc.jointsTotalAtBuild, 26);
    _run(sc, 2400);
    stdout.writeln(
      'встречные: a.x ${a.hull.position.x}, b.x ${b.hull.position.x}',
    );
    expect(a.hull.position.x, greaterThan(b.hull.position.x));
  });

  test('ядра в трюме и вода: фрегат держится', () {
    final sc = ProbeScene();
    sc.addShore(baseShore);
    final ship = sc.addFrigate(30);
    for (final x in [-1.0, 0.0, 1.0]) {
      sc.dropInHold(ship, x);
    }
    sc.setHoldWater(ship, 0.3);
    _run(sc, 600);
    stdout.writeln('S3b 10 с: ${sc.metrics()}, ядер ${sc.balls.length}');
    expect(sc.balls.length, 3); // held-ядра не удаляются
    expect(ship.hull.position.y, greaterThan(1.0));
  });

  test('StepTimings: среднее и p95', () {
    final t = StepTimings();
    for (int i = 1; i <= 100; i++) {
      t.add(0, 0, 0, i * 1000);
    }
    expect(t.meanMs, closeTo(50.5, 1e-9));
    expect(t.p95Ms, 95);
    t.reset();
    expect(t.meanMs, 0);
    expect(t.p95Ms, 0);
  });
}
