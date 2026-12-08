/// Конфигурация физики: часть `BASE_CFG` веб-версии, нужная для `Physics`.
library;

/// Волна воды: амплитуда, длина, скорость (может быть отрицательной).
class Wave {
  final double a;
  final double len;
  final double speed;
  const Wave(this.a, this.len, this.speed);
}

class WaterConfig {
  final double level;
  final double seabedY;
  final double density;
  final double drag;
  final double dragX;
  final double angularDrag;
  final List<Wave> waves;
  const WaterConfig({
    required this.level,
    required this.seabedY,
    required this.density,
    required this.drag,
    required this.dragX,
    required this.angularDrag,
    required this.waves,
  });
}

class BrickMaterial {
  final double w;
  final double h;
  final double density;
  final double hp;
  final double friction;
  const BrickMaterial({
    required this.w,
    required this.h,
    required this.density,
    required this.hp,
    required this.friction,
  });
}

class BrickConfig {
  final BrickMaterial stone;
  final BrickMaterial wood;
  final double jointBreakForce;
  final double jointBreakTorque;
  const BrickConfig({
    required this.stone,
    required this.wood,
    required this.jointBreakForce,
    required this.jointBreakTorque,
  });
}

class PhysicsConfig {
  final double gravity;
  final WaterConfig water;
  final BrickConfig brick;
  const PhysicsConfig({
    required this.gravity,
    required this.water,
    required this.brick,
  });
}

// js/config.js BASE_CFG: world.gravity, water, brick
const PhysicsConfig basePhysicsConfig = PhysicsConfig(
  gravity: 9.8,
  water: WaterConfig(
    level: 2.6,
    seabedY: -5,
    density: 5.0,
    drag: 2.2,
    dragX: 0.5,
    angularDrag: 0.6,
    waves: [Wave(0.20, 11, 1.6), Wave(0.14, 5.3, -1.1), Wave(0.06, 2.1, 2.3)],
  ),
  brick: BrickConfig(
    stone: BrickMaterial(w: 0.8, h: 0.4, density: 10, hp: 70, friction: 0.7),
    wood: BrickMaterial(w: 0.6, h: 0.35, density: 2.0, hp: 60, friction: 0.8),
    jointBreakForce: 260,
    jointBreakTorque: 90,
  ),
);
