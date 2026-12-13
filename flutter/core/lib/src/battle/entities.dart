/// Сущности боя: берег, крепость, вал, пушки, корабли, ядра. Перенос `Entities` из `js/entities.js` 1:1.
library;

import 'dart:math' as math;

import 'package:forge2d/forge2d.dart';

import '../ballistics/terrain.dart';
import '../config/game_config.dart';
import '../physics/bricks.dart';
import '../physics/physics.dart';
import 'entity_types.dart';

export 'entity_types.dart';

/// Место автоматической пушки на крепости.
typedef FortGunSpot = ({double x, double y, String key});

class Entities {
  Entities({
    required this.cfg,
    required this.physics,
    required this.terrain,
    required this.rng,
    this.fx,
  });

  final GameConfig cfg;
  final Physics physics;
  final Terrain terrain;

  /// Случайность логики боя (перезарядка пушек, вращение осколка).
  final math.Random rng;

  /// Случайность рисунка (оттенок кирпичей).
  final math.Random? fx;

  /// Места пушек крепости (заполняет `createFortress`).
  List<FortGunSpot> fortGunSpots = [];

  // ---------- Берег и дно ----------
  List<Vec> groundPoints() => terrain.points;

  double groundY(double x) => terrain.groundY(x);

  ShoreGround createGround() {
    final body = physics.world.createBody(BodyDef(type: BodyType.static));
    final pts = groundPoints();
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (b.x > a.x) {
        body.createFixture(
          FixtureDef(
            PolygonShape()..set([
              Vector2(a.x, -10),
              Vector2(b.x, -10),
              Vector2(b.x, b.y),
              Vector2(a.x, a.y),
            ]),
            friction: 0.9,
            density: 0,
          ),
        );
      }
    }
    final ground = ShoreGround(body);
    body.userData = ground;
    return ground;
  }

  // ---------- Крепость ----------
  List<Brick> createFortress(ShoreGround ground) {
    final m = physics.cfg.brick.stone;
    final top = cfg.shore.topY, F = cfg.fortress;
    final rects = <BrickRect>[];
    final x0 = F.x0;
    void addRow(int row, double xFrom, int cols, bool offset) {
      final y = top + m.h / 2 + row * m.h;
      if (offset) {
        rects.add(BrickRect(xFrom + m.w / 4, y, m.w / 2, m.h));
        for (int c = 0; c < cols - 1; c++) {
          rects.add(
            BrickRect(xFrom + m.w / 2 + c * m.w + m.w / 2, y, m.w, m.h),
          );
        }
        rects.add(BrickRect(xFrom + cols * m.w - m.w / 4, y, m.w / 2, m.h));
      } else {
        for (int c = 0; c < cols; c++) {
          rects.add(BrickRect(xFrom + c * m.w + m.w / 2, y, m.w, m.h));
        }
      }
    }

    // Основная стена с перевязкой
    final wallRows = F.wallRows, wallCols = F.wallCols;
    for (int r = 0; r < wallRows; r++) {
      addRow(r, x0, wallCols, r % 2 == 1);
    }
    // Зубцы стены (на чётных столбцах начиная со второго)
    for (int c = 2; c < wallCols; c += 2) {
      rects.add(
        BrickRect(
          x0 + c * m.w + m.w / 2,
          top + m.h / 2 + wallRows * m.h,
          m.w,
          m.h,
        ),
      );
    }
    // Башня слева
    final towerRows = F.towerRows, towerCols = F.towerCols;
    for (int r = 0; r < towerRows; r++) {
      addRow(wallRows + r, x0, towerCols, r % 2 == 1);
    }
    if (towerRows > 0) {
      // Зубцы башни
      final ty = top + m.h / 2 + (wallRows + towerRows) * m.h;
      rects.add(BrickRect(x0 + m.w / 4, ty, m.w / 2, m.h));
      rects.add(BrickRect(x0 + towerCols * m.w - m.w / 4, ty, m.w / 2, m.h));
    }

    // Места для автоматических пушек: стена (в последнем промежутке между зубцами) и верх башни.
    // Одна пушка при двух местах — там, где выбрал игрок (fortGuns.spot).
    int gap = wallCols - 1;
    if (gap % 2 == 0) gap--;
    final spots = <FortGunSpot>[
      (x: x0 + (gap + 0.5) * m.w, y: top + wallRows * m.h, key: 'wall'),
    ];
    if (towerRows > 0) {
      spots.add((
        x: x0 + towerCols * m.w / 2,
        y: top + (wallRows + towerRows) * m.h,
        key: 'tower',
      ));
    }
    final ordered = cfg.fortGuns.spot == 'tower'
        ? spots.reversed.toList()
        : spots;
    fortGunSpots = ordered.take(cfg.fortGuns.count).toList();

    return physics.buildBricks(
      rects: rects,
      material: m,
      anchorBody: ground.body,
      onBase: (r) => (r.y - r.h / 2 - top).abs() < 0.01,
      owner: 'fortress',
      fx: fx,
    );
  }

  // ---------- Земляной вал ----------
  Rampart? createRampart() {
    final R = cfg.rampart,
        F = cfg.fortress,
        m = physics.cfg.brick.stone,
        top = cfg.shore.topY;
    final k = (R.level >= 0 && R.level < R.heights.length)
        ? R.heights[R.level]
        : 0.0;
    if (k <= 0) return null;
    final xa = F.x0 + F.wallCols * m.w + 0.03;
    final xb = math.min(xa + R.width, cfg.playerCannon.x - 0.75 - 0.15);
    final h = k * F.wallRows * m.h;
    final crest = xa + math.max(0.2, (xb - xa) * 0.3);
    final verts = [
      Pt(xa, top),
      Pt(xb, top),
      Pt(crest, top + h),
      Pt(xa, top + h),
    ];
    final body = physics.world.createBody(BodyDef(type: BodyType.static));
    body.createFixture(
      FixtureDef(
        PolygonShape()..set([for (final p in verts) Vector2(p.x, p.y)]),
        friction: 0.9,
        restitution: 0,
        density: 0,
      ),
    );
    final rampart = Rampart(body: body, verts: verts, level: R.level);
    body.userData = rampart;
    return rampart;
  }

  // ---------- Автоматическая пушка на крепости ----------
  FortGun createFortGun(double x, double baseY) {
    const hw = 0.33, hh = 0.17;
    final body = physics.world.createBody(
      BodyDef(
        type: BodyType.dynamic,
        position: Vector2(x, baseY + hh + 0.005),
        angularDamping: 0.5,
      ),
    );
    body.createFixture(
      FixtureDef(
        PolygonShape()..setAsBoxXY(hw, hh),
        density: 4,
        friction: 0.9,
        restitution: 0,
      ),
    );
    final gun = FortGun(
      body: body,
      hw: hw,
      hh: hh,
      pivotLocal: const Pt(0, hh + 0.12),
      homeY: baseY + hh,
      angle: 0.3,
      targetAngle: 0.3,
      reload: 1 + rng.nextDouble() * 2,
    );
    body.userData = gun;
    return gun;
  }

  Vector2 fortGunPivot(FortGun gun) =>
      gun.body.worldPoint(Vector2(gun.pivotLocal.x, gun.pivotLocal.y));

  /// Пушка поддержки на палубе своего корабля: сварена с корпусом (соединение без записи
  /// в `physics.jointData` — `checkJointStress` его не видит), качается и тонет вместе с ним.
  FortGun createShipFortGun(Ship ship) {
    final T = ship.T, s = T.scale;
    final p = ship.hull.worldPoint(
      Vector2(T.supportMount! * s * ship.mx, ship.hh),
    );
    final gun = createFortGun(p.x, p.y);
    gun.host = ship;
    final def = WeldJointDef()
      ..initialize(ship.hull, gun.body, gun.body.position);
    physics.world.createJoint(WeldJoint(def));
    return gun;
  }

  // ---------- Пушка игрока ----------
  /// host — свой корабль (сцена harbour): пушка на его палубе, ось следует за корпусом.
  PlayerCannon createPlayerCannon([Ship? host]) {
    final c = cfg.playerCannon;
    if (host != null) {
      final T = host.T, s = T.scale;
      final lx = T.playerMount! * s * host.mx;
      final cannon = PlayerCannon(
        body: host.hull,
        host: host,
        local: Pt(lx, host.hh + 0.75),
        pivot: Vector2.zero(),
        angle: 35,
        powder: 4,
        hp: c.hp,
      );
      cannon.fixture = host.hull.createFixture(
        FixtureDef(
          PolygonShape()..setAsBox(0.6, 0.3, Vector2(lx, host.hh + 0.3), 0),
          density: 3,
          friction: 0.6,
          userData: cannon,
        ),
      );
      updateCannonPivot(cannon);
      return cannon;
    }
    final top = cfg.shore.topY;
    final body = physics.world.createBody(
      BodyDef(type: BodyType.static, position: Vector2(c.x, top + 0.4)),
    );
    body.createFixture(
      FixtureDef(
        PolygonShape()..setAsBoxXY(0.75, 0.4),
        friction: 0.8,
        density: 0,
      ),
    );
    final cannon = PlayerCannon(
      body: body,
      pivot: Vector2(c.x, top + 0.85),
      angle: 25,
      powder: 2,
      hp: c.hp,
    );
    body.userData = cannon;
    return cannon;
  }

  /// Ось пушки на корабле — мировая точка палубы (качка двигает ось, угол ствола остаётся мировым).
  void updateCannonPivot(PlayerCannon c) {
    final host = c.host;
    if (host == null) return;
    final p = host.hull.worldPoint(Vector2(c.local!.x, c.local!.y));
    c.pivot.setValues(p.x, p.y);
  }

  // ---------- Корабль ----------
  /// opts — из записи эскадры (`ShipOpts.fromFleet`) или своего корабля (`ShipOpts.fromAlly`).
  Ship createShip(
    String typeKey,
    double x,
    double stopX, [
    ShipOpts opts = const ShipOpts(),
  ]) {
    final T = cfg.ships.types[typeKey]!, s = T.scale;
    // facing: -1 — нос влево (враги, по умолчанию), 1 — нос вправо (свои в ковше).
    // mx — множитель местных x палубы: у корабля носом вправо всё зеркально
    final facing = opts.facing == 1 ? 1 : -1, mx = facing == 1 ? -1 : 1;
    final dmx = mx.toDouble();
    final hw = 3.5 * s,
        bw = 2.6 * s,
        hh = 0.85 * s; // высокие борта — запас от заливания на обычной волне
    final y = cfg.water.level + 0.15;
    final hull = physics.world.createBody(
      BodyDef(
        type: BodyType.dynamic,
        position: Vector2(x, y),
        angularDamping: 0.3,
      ),
    );
    final verts = [Pt(-bw, -hh), Pt(bw, -hh), Pt(hw, hh), Pt(-hw, hh)];
    // Корпус открыт сверху, как ванна: днище и два борта. Ядро, упавшее сверху, остаётся внутри.
    double w(double yy) =>
        bw +
        (hw - bw) * ((yy + hh) / (2 * hh)); // полуширина корпуса на высоте y
    final t = 0.2 * s, y1 = -hh + t;
    void hullFix(List<Vector2> v) => hull.createFixture(
      FixtureDef(PolygonShape()..set(v), density: T.hullDensity, friction: 0.6),
    );
    hullFix([
      Vector2(-bw, -hh),
      Vector2(bw, -hh),
      Vector2(w(y1), y1),
      Vector2(-w(y1), y1),
    ]);
    hullFix([
      Vector2(-w(y1), y1),
      Vector2(-w(y1) + t, y1),
      Vector2(-hw + t, hh),
      Vector2(-hw, hh),
    ]);
    hullFix([
      Vector2(w(y1) - t, y1),
      Vector2(w(y1), y1),
      Vector2(hw, hh),
      Vector2(hw - t, hh),
    ]);

    // Точки плавучести: сетка внутри трапеции
    const rows = 5, cols = 12;
    final cellH = (2 * hh) / rows;
    final points = <BuoyPoint>[];
    for (int r = 0; r < rows; r++) {
      final ly = -hh + cellH * (r + 0.5);
      final halfW = bw + (hw - bw) * ((ly + hh) / (2 * hh));
      final cw = (2 * halfW) / cols;
      for (int c = 0; c < cols; c++) {
        points.add(BuoyPoint(-halfW + cw * (c + 0.5), ly, cw * cellH));
      }
    }

    final hpMul = (opts.hpMul == null || opts.hpMul == 0) ? 1.0 : opts.hpMul!;
    final speedMul = (opts.speedMul == null || opts.speedMul == 0)
        ? 1.0
        : opts.speedMul!;
    final name = (opts.name == null || opts.name!.isEmpty)
        ? T.name
        : opts.name!;
    final flag = opts.battleFlag ?? opts.flag ?? 'uk';
    final ship = Ship(
      type: typeKey,
      T: T,
      hull: hull,
      points: points,
      cellH: cellH,
      verts: verts,
      wall: t,
      hh: hh,
      halfWidthAt: w,
      // Трюм (внутренний контур корпуса) и вода в нём, м²
      hold: [
        Pt(-w(y1) + t, y1),
        Pt(w(y1) - t, y1),
        Pt(w(hh) - t, hh),
        Pt(-w(hh) + t, hh),
      ],
      hp: T.hp * hpMul,
      stopX: stopX,
      speedMul: speedMul,
      leaveAt: opts.leaveAt,
      facing: facing,
      mx: mx,
      name: name,
      flag: flag,
      ally: opts.ally,
      key: opts.key,
      aimWeight: opts.aimWeight ?? 1,
      lostMessage: (opts.lostMessage == null || opts.lostMessage!.isEmpty)
          ? null
          : opts.lostMessage,
    );
    ship.holdArea = Physics.polyArea(ship.hold);
    hull.userData = ship;

    // Пушки: у каждой свой фикстур на корпусе — по нему ловим попадания
    for (int i = 0; i < T.cannons.length; i++) {
      final cx = T.cannons[i];
      final rel = mx == 1
          ? math.pi - 0.4
          : 0.4; // угол ствола относительно корпуса
      final gun = ShipGun(
        ship: ship,
        hp: cfg.ships.gunHp,
        local: Pt(cx * s * dmx, hh + 0.32 * s),
        barrelRel: rel,
        fireTimer: 2 + i * 1.5 + rng.nextDouble() * 2,
      );
      gun.fixture = hull.createFixture(
        FixtureDef(
          PolygonShape()..setAsBox(
            0.5 * s,
            0.3 * s,
            Vector2(gun.local.x, hh + 0.28 * s),
            0,
          ),
          density: 3,
          friction: 0.6,
          userData: gun,
        ),
      );
      ship.cannons.add(gun);
    }

    // Гребное колесо (пароход): свой фикстур на борту, как у пушки, — по нему ловим попадания
    final W = T.wheel;
    if (W != null) {
      final wheel = Wheel(
        ship: ship,
        hp: cfg.ships.wheelHp,
        local: Pt(W.x * s * dmx, W.y * s),
        r: W.r * s,
      );
      wheel.fixture = hull.createFixture(
        FixtureDef(
          CircleShape(
            radius: wheel.r,
            position: Vector2(wheel.local.x, wheel.local.y),
          ),
          density: 0.5,
          friction: 0.6,
          userData: wheel,
        ),
      );
      ship.wheel = wheel;
    }

    // Надстройка из досок
    final m = physics.cfg.brick.wood;
    final rects = <BrickRect>[];
    // Доски масштабируются вместе с кораблём
    final bwS = m.w * s, bhS = m.h * s;
    final deck = hh + bhS / 2;
    // Щит учебной мишени — посередине плота
    final shieldCols = T.shieldCols;
    if (shieldCols != null && shieldCols > 0) {
      final x0 = -shieldCols * bwS / 2;
      for (int r = 0; r < (T.shieldRows ?? 0); r++) {
        for (int c = 0; c < shieldCols; c++) {
          rects.add(
            BrickRect(
              x0 + bwS * (c + 0.5),
              deck + r * bhS,
              bwS,
              bhS,
              tag: 'shield',
            ),
          );
        }
      }
    }
    // Мачты: три тонкие секции друг на друге (нижняя мачта, стеньга, брам-стеньга), каждая приварена к нижней
    final C = cfg.ships;
    for (int mi = 0; mi < T.masts.length; mi++) {
      final M = T.masts[mi];
      double y0 = hh;
      int prev = -1;
      for (int j = 0; j < 3; j++) {
        final hj = M.h * s * C.mastSections[j];
        rects.add(
          BrickRect(
            M.x * s * dmx,
            y0 + hj / 2,
            C.mastWidth[j] * s,
            hj,
            tag: 'mast',
            mastIndex: mi,
            section: j,
            weld: prev >= 0 ? [prev] : null,
          ),
        );
        prev = rects.length - 1;
        y0 += hj;
      }
    }
    // Декор: бушприт, кормовой фальшборт, шлюпка — разрушаемые доски на борту
    final decorRects = <String, List<double>>{
      'bowsprit': [-hw - 0.55 * s, hh + 0.06 * s, 1.3 * s, 0.12 * s],
      'taffrail': [hw - 0.12 * s, hh + 0.2 * s, 0.18 * s, 0.4 * s],
      'boat': [hw - 1.1 * s, hh + 0.14 * s, 0.9 * s, 0.28 * s],
    };
    for (final key in T.decor) {
      final d = decorRects[key]!;
      rects.add(
        BrickRect(d[0] * dmx, d[1], d[2], d[3], tag: 'decor', decor: key),
      );
    }
    // Фальшборт у носовой пушки
    if (T.cannons.isNotEmpty) {
      final minC = T.cannons.reduce(math.min);
      rects.add(
        BrickRect(
          (minC * s - 0.75 * s) * dmx,
          deck,
          0.3 * s,
          bhS,
          tag: 'bulwark',
        ),
      );
    }

    ship.bricks = physics.buildBricks(
      rects: rects,
      material: m,
      frame: hull,
      anchorBody: hull,
      onBase: (r) => (r.y - r.h / 2 - hh).abs() < 0.01,
      owner: ship,
      fx: fx,
    );
    // Мачты: секции и сустав каждой вниз (к нижней секции, у нижней — к корпусу)
    ship.masts = [for (final M in T.masts) Mast(M.h)];
    for (int i = 0; i < rects.length; i++) {
      final r = rects[i];
      final b = ship.bricks[i];
      if (r.decor != null) b.decor = r.decor;
      if (r.tag != 'mast') continue;
      final mast = ship.masts[r.mastIndex!];
      b.mast = mast;
      b.section = r.section;
      mast.sections.add(b);
      final below = r.section! > 0 ? mast.sections[r.section! - 1] : null;
      for (final j in b.joints) {
        final d = physics.jointData[j];
        if (d == null) continue;
        final hit = below != null
            ? (identical(d.a, below) || identical(d.b, below))
            : (d.b == null && identical(d.a, b));
        if (hit) {
          b.downJoint = j;
          break;
        }
      }
    }
    // Флаг — на самой высокой мачте
    Mast? flagMast;
    for (final M in ship.masts) {
      if (flagMast == null || M.h > flagMast.h) flagMast = M;
    }
    ship.flagMast = flagMast;
    ship.sailFrac = 1;
    // Люди: от доли живых — скорость работ команды
    ship.menMax = T.crew;
    ship.men = ship.menMax;
    ship.crew = 1;

    // Балласт: смещаем центр масс корпуса вниз и так, чтобы уравновесить надстройку
    double bx = 0;
    for (final b in ship.bricks) {
      bx += b.body.mass * hull.localPoint(b.body.worldCenter).x;
    }
    // Масса — как у сплошного корпуса (тяжёлый киль и трюм с грузом), иначе пустой корпус слишком лёгкий
    final mass = (hw + bw) * 2 * hh * T.hullDensity;
    final newC = Vector2(-bx / mass, -hh * 0.55);
    // Инерция вокруг центра масс. Body.getMassData() в forge2d 0.14.2+1 удваивает
    // инерцию (I = inertia + getInertia()), поэтому берём поле inertia напрямую.
    final ic = hull.inertia * (mass / hull.mass);
    hull.setMassData(
      MassData()
        ..mass = mass
        ..center.setFrom(newC)
        ..I = ic + mass * (newC.x * newC.x + newC.y * newC.y),
    );
    return ship;
  }

  ({double x, double y, double angle}) cannonWorld(Ship ship, ShipGun gun) {
    final p = ship.hull.worldPoint(Vector2(gun.local.x, gun.local.y));
    return (x: p.x, y: p.y, angle: ship.hull.angle + gun.barrelRel);
  }

  // ---------- Ядро ----------
  /// mass — задать массу (осколок бомбы); осколок — квадрат, осколки друг с другом не сталкиваются.
  /// born — время боя (`Game.time`) в момент выстрела.
  Ball createBall(
    String typeKey,
    Object owner,
    double x,
    double y,
    double vx,
    double vy, {
    double? mass,
    required double born,
  }) {
    final B = cfg.balls[typeKey]!;
    final shard = B.shard == true;
    final body = physics.world.createBody(
      BodyDef(type: BodyType.dynamic, position: Vector2(x, y), bullet: true),
    );
    final Shape shape = shard
        ? (PolygonShape()..setAsBoxXY(B.radius, B.radius))
        : CircleShape(radius: B.radius);
    final area = shard
        ? 4 * B.radius * B.radius
        : math.pi * B.radius * B.radius;
    body.createFixture(
      FixtureDef(
        shape,
        density: (mass != null && mass != 0) ? mass / area : B.density,
        friction: 0.4,
        restitution: 0.25,
        filter: Filter()..groupIndex = shard ? -7 : 0,
      ),
    );
    if (shard) body.angularVelocity = (rng.nextDouble() - 0.5) * 30;
    body.linearVelocity = Vector2(vx, vy);
    // heat — накал калёного ядра (1 — из печи, 0 — остыло; у остальных всегда 0)
    final ball = Ball(
      type: typeKey,
      B: B,
      owner: owner,
      body: body,
      born: born,
      heat: B.ignite == true ? 1 : 0,
      fuse:
          B.explosive ==
          true, // fuse — бомба ещё может взорваться; fuseTimer — подожжена ударом
    );
    body.userData = ball;
    return ball;
  }
}
