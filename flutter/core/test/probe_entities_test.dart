import 'package:core/core.dart';
import 'package:test/test.dart';

({Physics p, ProbeEntities e}) _setup([ProbeConfig? cfg]) {
  final c = cfg ?? const ProbeConfig();
  final p = Physics(c.physics)..create();
  return (p: p, e: ProbeEntities(p, c));
}

void _fortress(
  FortressLayout f,
  ShoreConfig s,
  int bricks,
  int joints,
  int based,
) {
  final w = _setup();
  final g = w.e.createGround(s);
  final list = w.e.createFortress(g, f, s);
  expect(list.length, bricks);
  expect(w.p.jointData.length, joints);
  final base = w.p.jointData.values.where((d) => d.b == null).length;
  expect(base, based);
}

void main() {
  test('крепость базовая 87/214/7', () {
    _fortress(baseFortress, baseShore, 87, 214, 7);
  });
  test('крепость кладбища 66/163', () {
    _fortress(cemeteryFortress, cemeteryShore, 66, 163, 6);
  });
  test('крепость S5 147/388', () {
    _fortress(s5Fortress, baseShore, 147, 388, 10);
  });

  test('рельеф берега', () {
    final w = _setup();
    expect(w.e.groundY(0, baseShore), 4);
    expect(w.e.groundY(12.25, baseShore), closeTo(-0.5, 1e-9));
    expect(w.e.groundY(100, baseShore), -5);
  });

  test('фрегат', () {
    final w = _setup();
    final ship = w.e.createFrigate(30);
    expect(ship.bricks.length, 13);
    expect(w.p.jointData.length, 13);
    expect(ship.hull.mass, closeTo(10.07964, 1e-9));
    expect(ship.masts.length, 3);
    for (final m in ship.masts) {
      for (final b in m.sections) {
        expect(b, isNotNull);
        expect(b!.downJoint, isNotNull);
      }
    }
    expect(ship.holdArea, closeTo(7.05414705882353, 1e-9));
    expect(ship.hull.getLocalCenter().y, closeTo(-0.765 * 0.55, 1e-6));
    expect(ship.cannons.length, 2);
    // planck 1.0.0, настоящий Entities.createShip('frigate', 30, …) (2026-12-08):
    // центр масс x −0.0383280, I вокруг центра масс 30.7027875, вокруг начала тела 32.5019992.
    expect(ship.hull.getLocalCenter().x, closeTo(-0.03832796528447423, 1e-5));
    // Forge2D даёт 30.69953 (совпадает с независимым расчётом по формулам Box2D), planck — 30.70279:
    // расхождение 0.01% в расчёте инерции многоугольника planck, на поведение не влияет.
    expect(ship.hull.inertia, closeTo(30.702787536744786, 1e-2));
    expect(ship.hull.getInertia(), closeTo(32.50199919875274, 1e-2));
  });

  test('ядро iron', () {
    final w = _setup();
    final b = w.e.createBall('iron', 5, 6, 10, 8);
    expect(b.body.mass, closeTo(1.8158405537, 1e-6));
    expect(b.body.isBullet, isTrue);
    expect(b.drag, closeTo(0.003, 1e-12));
  });
}
