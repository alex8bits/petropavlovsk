/// Классы сущностей боя: берег, вал, пушки, корабль и его части, ядро.
/// Поля — как у объектов `js/entities.js`; то, что позже дописывает `js/main.js`, объявлено сразу.
library;

import 'package:forge2d/forge2d.dart';

import '../config/game_config.dart';
import '../data/levels.dart';
import '../physics/bricks.dart';

/// Берег и дно: статичное тело (`kind: 'ground'`).
class ShoreGround {
  final String kind = 'ground';
  final Body body;
  ShoreGround(this.body);
}

/// Земляной вал (`kind: 'rampart'`).
class Rampart {
  final String kind = 'rampart';
  final Body body;
  final List<Pt> verts;
  final int level;
  Rampart({required this.body, required this.verts, required this.level});
}

/// Отложенная наводка: через `t` секунд выстрел зарядом `powder`.
typedef AimPending = ({double t, int powder});

/// Автоматическая пушка (на крепости или на палубе своего корабля).
class FortGun {
  final String kind = 'fortGun';
  final Body body;
  final double hw, hh;
  final Pt pivotLocal;
  final double homeY;
  bool alive = true;

  /// Мировой угол ствола, рад.
  double angle, targetAngle;
  double reload;
  AimPending? aimPending;
  double recoil = 0;
  Ship? host;
  FortGun({
    required this.body,
    required this.hw,
    required this.hh,
    required this.pivotLocal,
    required this.homeY,
    required this.angle,
    required this.targetAngle,
    required this.reload,
  });
}

/// Пушка игрока: на берегу (статичное тело) или на палубе своего корабля (`host`).
class PlayerCannon {
  final String kind = 'cannon';
  final String owner = 'player';
  final Body body;
  final Ship? host;
  final Pt? local;

  /// Ось ствола в мире; у пушки на корабле её двигает `Entities.updateCannonPivot`.
  final Vector2 pivot;

  /// Угол, градусы.
  double angle;
  int powder;
  String ballType = 'iron';
  double reload = 0;
  double hp, maxHp;
  double recoil = 0;

  /// > 0 — пушка разбита и её чинят.
  double repair = 0, repairTotal = 0;
  Fixture? fixture;
  PlayerCannon({
    required this.body,
    required this.pivot,
    required this.angle,
    required this.powder,
    required this.hp,
    this.host,
    this.local,
  }) : maxHp = hp;
}

/// Пушка корабля: свой фикстур на корпусе.
class ShipGun {
  final String kind = 'shipGun';
  final Ship ship;
  bool alive = true;
  double hp, maxHp;
  final Pt local;

  /// Угол ствола относительно корпуса.
  double barrelRel, barrelTarget;
  double fireTimer;
  AimPending? aimPending;
  double recoil = 0;
  double repair = 0, repairTotal = 0;
  late Fixture fixture;
  ShipGun({
    required this.ship,
    required this.hp,
    required this.local,
    required this.barrelRel,
    required this.fireTimer,
  }) : maxHp = hp,
       barrelTarget = barrelRel;
}

/// Гребное колесо парохода: свой фикстур на борту.
class Wheel {
  final String kind = 'wheel';
  final Ship ship;
  bool alive = true;
  double hp, maxHp;
  final Pt local;
  final double r;
  double angle = 0;
  late Fixture fixture;
  Wheel({
    required this.ship,
    required this.hp,
    required this.local,
    required this.r,
  }) : maxHp = hp;
}

/// Мачта из трёх секций; `lostFrom` — с какой секции всё потеряно (3 — стоит целиком).
class Mast {
  final double h;
  final List<Brick> sections = [];
  int lostFrom = 3;
  Mast(this.h);
}

/// Пробоина: место в координатах корпуса, `left` — сколько работы до заделки.
class Leak {
  final double x, y;
  double left;
  double flow;
  double mul;
  bool wreck;
  Leak({
    required this.x,
    required this.y,
    this.left = double.infinity,
    this.flow = 0,
    this.mul = 1,
    this.wreck = false,
  });
}

/// Очаг пожара: место в координатах корпуса, `power` 0…1.
class Fire {
  double x, y, power;
  Fire({required this.x, required this.y, required this.power});
}

/// Параметры создания корабля: запись эскадры или свой корабль (`opts` в `createShip`).
class ShipOpts {
  final String? name, flag, battleFlag;
  final double? speedMul, hpMul, leaveAt;

  /// 1 — нос вправо, иначе влево.
  final int? facing;
  final bool ally, key;
  final double? aimWeight;
  final String? lostMessage;
  const ShipOpts({
    this.name,
    this.flag,
    this.battleFlag,
    this.speedMul,
    this.hpMul,
    this.leaveAt,
    this.facing,
    this.ally = false,
    this.key = false,
    this.aimWeight,
    this.lostMessage,
  });

  /// Враг из `CFG.fleet` (`Entities.createShip(e.type, …, e)` в `Game.spawn`).
  factory ShipOpts.fromFleet(FleetEntry e) => ShipOpts(
    name: e.name,
    flag: e.flag,
    battleFlag: e.battleFlag,
    speedMul: e.speedMul,
    hpMul: e.hpMul,
    leaveAt: e.leaveAt,
  );

  /// Свой корабль из `CFG.allies` (`{ ...A, facing: A.facing ?? 1, ally: true }`).
  factory ShipOpts.fromAlly(AllyDef a) => ShipOpts(
    name: a.name,
    flag: a.flag,
    hpMul: a.hpMul,
    facing: (a.facing ?? 1).toInt(),
    ally: true,
    key: a.key ?? false,
    aimWeight: a.aimWeight,
    lostMessage: a.lostMessage,
  );
}

/// Корабль (`kind: 'hull'`): корпус, точки плавучести, трюм, части и состояние боя.
class Ship {
  final String kind = 'hull';
  final String type;
  final ShipTypeConfig T;
  final Body hull;
  final List<BuoyPoint> points;
  final double cellH;
  final List<Pt> verts;

  /// Толщина стенки корпуса.
  final double wall;
  final double hh;

  /// Полуширина корпуса на высоте y.
  final double Function(double y) halfWidthAt;

  /// Трюм (внутренний контур корпуса) и вода в нём, м².
  final List<Pt> hold;
  late final double holdArea;
  double water = 0;
  List<Pt>? waterPoly;
  double inflow = 0;

  double hp, maxHp;
  bool alive = true;
  double deadTime = 0;
  double? deadAt;
  bool removed = false;
  bool floodSunk = false;

  final double stopX;
  final double speedMul;
  bool retreat = false;

  /// Отступает разбитым (`CFG.ships.rout`).
  bool routed = false;

  /// С от начала боя: тогда корабль уходит.
  final double? leaveAt;
  final int facing;

  /// Множитель местных x палубы: у корабля носом вправо всё зеркально.
  final int mx;
  final String name;
  final String flag;

  final List<ShipGun> cannons = [];
  List<Brick> bricks = [];
  List<Leak> leaks = [];
  List<Fire> fires = [];
  List<Mast> masts = [];
  Mast? flagMast;
  double sailFrac = 1;
  Wheel? wheel;

  int menMax = 0, men = 0;
  double crew = 1;

  final bool ally;
  final bool key;
  final double aimWeight;
  final String? lostMessage;

  Ship({
    required this.type,
    required this.T,
    required this.hull,
    required this.points,
    required this.cellH,
    required this.verts,
    required this.wall,
    required this.hh,
    required this.halfWidthAt,
    required this.hold,
    required this.hp,
    required this.stopX,
    required this.speedMul,
    required this.leaveAt,
    required this.facing,
    required this.mx,
    required this.name,
    required this.flag,
    required this.ally,
    required this.key,
    required this.aimWeight,
    required this.lostMessage,
  }) : maxHp = hp;
}

/// Взрыв бомбы: корабли, по которым уже брошен жребий пробоины.
class Burst {
  final Set<Ship> rolled = {};
}

/// Ядро (и осколок бомбы).
class Ball {
  final String kind = 'ball';
  final String type;
  final BallTypeConfig B;

  /// `'player'` или корабль, выпустивший ядро.
  final Object owner;
  final Body body;
  int hits = 0;
  double age = 0;
  bool inWater = false, wasWet = false;
  bool alive = true;
  double drag = 0;
  final double born;

  /// Накал калёного ядра (1 — из печи, 0 — остыло).
  double heat;

  /// Бомба ещё может взорваться.
  bool fuse;

  /// Подожжена ударом: секунд до взрыва.
  double? fuseTimer;
  bool fromFort = false,
      scored = false,
      ignited = false,
      hitGun = false,
      leakRolled = false;
  Burst? burst;
  Ship? holdShip;
  double? jettison;
  ({double mass, Vector2 center, double I})? baseMass;
  double? fade;

  /// Решения «ядро — тонкая цель» (мачта, пушка, колесо).
  final Map<Object, bool> rolls = {};
  Ball({
    required this.type,
    required this.B,
    required this.owner,
    required this.body,
    required this.born,
    required this.heat,
    required this.fuse,
  });
}
