/// Конфиг пробы физики (этап 0): только то, что нужно для крепости, фрегата и ядра.
///
/// Числа выписаны из `js/config.js` `BASE_CFG` и `js/levels.js` `Batteries.cemetery`
/// на 2026-12-08; после этапа 1 их заменит выгрузка `export-data.js`.
library;

import '../physics/physics_config.dart';

/// Раскладка кладки крепости (`CFG.fortress`).
class FortressLayout {
  final double x0;
  final int wallCols, wallRows, towerCols, towerRows;
  const FortressLayout({
    required this.x0,
    required this.wallCols,
    required this.wallRows,
    required this.towerCols,
    required this.towerRows,
  });
}

/// Берег (`CFG.shore` без профиля).
class ShoreConfig {
  final double topY, edgeX, slopeEndX;
  const ShoreConfig({
    required this.topY,
    required this.edgeX,
    required this.slopeEndX,
  });
}

/// Тип ядра (`CFG.balls[type]`).
class BallType {
  final double radius, density, damage, speedMul, dragMul;
  const BallType({
    required this.radius,
    required this.density,
    required this.damage,
    required this.speedMul,
    required this.dragMul,
  });
}

class MastSpec {
  final double x, h;
  const MastSpec(this.x, this.h);
}

/// Тип корабля (`CFG.ships[type]`).
class ShipType {
  final double scale, hp, hullDensity, speed;
  final List<double> cannons;
  final List<MastSpec> masts;
  final List<String> decor;
  const ShipType({
    required this.scale,
    required this.hp,
    required this.hullDensity,
    required this.speed,
    required this.cannons,
    required this.masts,
    required this.decor,
  });
}

const FortressLayout baseFortress = FortressLayout(
  x0: 0.6,
  wallCols: 7,
  wallRows: 9,
  towerCols: 2,
  towerRows: 6,
);

const FortressLayout cemeteryFortress = FortressLayout(
  x0: 0.6,
  wallCols: 6,
  wallRows: 8,
  towerCols: 2,
  towerRows: 4,
);

/// Крепость сцены S5 пробы (10 × 12).
const FortressLayout s5Fortress = FortressLayout(
  x0: 0.6,
  wallCols: 10,
  wallRows: 12,
  towerCols: 2,
  towerRows: 6,
);

const ShoreConfig baseShore = ShoreConfig(topY: 4, edgeX: 10.5, slopeEndX: 14);

const ShoreConfig cemeteryShore = ShoreConfig(
  topY: 8,
  edgeX: 10.5,
  slopeEndX: 12,
);

class ProbeConfig {
  final PhysicsConfig physics;
  final ShoreConfig shore;
  final FortressLayout fortress;
  final ShipType frigate;
  final Map<String, BallType> balls;
  final List<double> mastSections, mastWidth;
  final double gunHp;
  final double airDragPlayer;
  final List<double> powderSpeed;
  final double damagePerJoule, minImpactSpeed;
  final double shockRadiusPerSqrtJ, shockMaxRadius, shockBreakChance;
  final double slosh;

  /// Целость крепости: доля кирпичей, не ушедших от места (`js/main.js:1301-1309`).
  final double fortressMinHomeDist;

  const ProbeConfig({
    this.physics = basePhysicsConfig,
    this.shore = baseShore,
    this.fortress = baseFortress,
    this.frigate = const ShipType(
      scale: 0.9,
      hp: 1000,
      hullDensity: 1.2,
      speed: 0.6,
      cannons: [-2.6, -0.3],
      masts: [MastSpec(-1.6, 4.6), MastSpec(0.5, 5.2), MastSpec(2.2, 4.0)],
      decor: ['bowsprit', 'taffrail', 'boat'],
    ),
    this.balls = const {
      'iron': BallType(
        radius: 0.17,
        density: 20,
        damage: 1.0,
        speedMul: 1,
        dragMul: 1,
      ),
      'heavy': BallType(
        radius: 0.23,
        density: 20,
        damage: 1.0,
        speedMul: 0.85,
        dragMul: 0.75,
      ),
    },
    this.mastSections = const [0.45, 0.33, 0.22],
    this.mastWidth = const [0.12, 0.09, 0.07],
    this.gunHp = 100,
    this.airDragPlayer = 0.003,
    this.powderSpeed = const [0, 9.6, 12.2, 14.8, 17.4, 20],
    this.damagePerJoule = 0.24,
    this.minImpactSpeed = 3,
    this.shockRadiusPerSqrtJ = 1 / 12,
    this.shockMaxRadius = 2.0,
    this.shockBreakChance = 1.0,
    this.slosh = 0.5,
    this.fortressMinHomeDist = 0.6,
  });
}
