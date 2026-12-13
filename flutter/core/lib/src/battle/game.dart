/// Бой без отрисовки: перенос `Game` из `js/main.js` 1:1 — те же имена полей и методов, тот же порядок шага.
///
/// Класс [Game] держит поля, жизненный цикл (`start`, `stop`, `reset`) и `step`. Остальные методы — расширения
/// в `part`-файлах по разделам `main.js`; каждый таск правит только свой файл:
/// - `game_contacts.dart` — `onContact`, `onPreSolve`, `processImpacts` (контакты и попадания);
/// - `game_damage.dart` — урон, кирпичи, ударная волна, бомба и осколки;
/// - `game_ship.dart` — корабль: пожар, затопление, пробоины, люди, выброс ядер, гибель, удаление;
/// - `game_ai.dart` — ИИ пушек крепости и кораблей;
/// - `game_player.dart` — выстрел, пушка игрока, порох, ядра;
/// - `game_end.dart` — целостность крепости, конец боя, итоги.
library;

import 'dart:math' as math;

import 'package:forge2d/forge2d.dart' hide Particle;

import '../ballistics/ballistics.dart';
import '../config/build_config.dart';
import '../config/game_config.dart';
import '../data/game_data.dart';
import '../data/levels.dart';
import '../physics/bricks.dart';
import '../physics/physics.dart';
import 'entities.dart';
import 'events.dart';
import 'particles.dart';
import 'results.dart';
import 'tutorial.dart';

part 'game_ai.dart';
part 'game_contacts.dart';
part 'game_damage.dart';
part 'game_end.dart';
part 'game_player.dart';
part 'game_ship.dart';

/// Удар ядра, отложенный до конца шага мира (`impacts` в `js/main.js`, `onContact`).
typedef Impact = ({Ball ball, Object target, double energy, double x, double y});

class Game implements ContactListener {
  Game(this.data, {int? seed, this.events = const NoEvents(), this.effects = true}) : _seedArg = seed;

  final GameData data;

  /// Звук боя (`Sound.event`).
  final GameEvents events;

  /// false — частицы не создаются и не обновляются (бот, тесты); на логику не влияет.
  final bool effects;

  final int? _seedArg;

  /// Зерно текущего боя: из конструктора или случайное (печатает бот).
  late int seed;

  /// Случайность логики боя (`Math.random` в местах, влияющих на исход).
  late math.Random rng;

  /// Случайность вида: частицы, оттенок кирпичей.
  late math.Random fx;

  String state = 'play'; // play | win | lose
  bool active = false; // идёт ли бой (false — меню и прочие экраны)
  bool paused = false;
  LevelDef? level; // данные текущего уровня

  /// Вызывается с итогами боя, когда бой кончился и прошла пауза endDelay.
  void Function(BattleResults r)? onEnd;

  /// Выпущено купленное ядро (не выданное уровнем); приложение списывает его из профиля.
  void Function(String type)? onAmmoSpent;
  double endDelay = 2.5; // с: дать досмотреть, как тонет последний корабль
  double time = 0;

  ShoreGround? ground;
  Rampart? rampart;
  List<Brick> fortress = [];
  PlayerCannon? cannon;
  List<FortGun> fortGuns = [];
  List<Ship> allies = [], ships = [];
  List<Ball> balls = [];

  /// Запас покупных ядер на этот бой: тип → штук (чугунное — без счёта).
  Map<String, int> ammo = {};

  /// Из них выдано уровнем — тратится первым.
  Map<String, int> ammoGift = {};
  int spawnIndex = 0;
  int sunk = 0;
  List<Impact> impacts = [];
  String message = '';

  /// Нажатые клавиши — коды веба (`ArrowUp`, `KeyW`, `ArrowDown`, `KeyS`).
  Set<String> keys = {};

  Ship? keyLost;
  Map<String, int> sunkTypes = {}; // потоплено по типам кораблей — для награды в казну
  Map<String, int> routedTypes = {}; // ушедшие разбитыми по типам — для награды в казну
  int routed = 0; // кораблей, ушедших разбитыми (cfg.ships.rout) — побеждены, как потопленные
  int escaped = 0; // кораблей, ушедших живыми (запись эскадры с leaveAt)
  double endTimer = 0;
  bool endReported = false;
  int shots = 0; // выстрелов игрока
  int hits = 0; // из них попало в корабль (корпус, надстройка, пушка)
  int powderSpent = 0; // мешков
  int powder = 0; // мешков на складе
  double powderTimer = 0; // сколько прошло с последнего подвоза

  late GameConfig cfg;
  late Physics physics;
  late Ballistics ballistics;
  late Terrain terrain;
  late Entities entities;
  late Particles particles;
  Tutorial? tutorial; // подсказки обучения (js/main.js: Tutorial)

  /// Наибольший заряд (`MAX_POWDER`).
  int get maxPowder => ballistics.maxPowder;

  // main.js: start — собрать конфигурацию из базы, уровня и профиля и построить мир заново
  void start(LevelDef level, Map<String, Object?> profile, {bool hints = false}) {
    this.level = level;
    cfg = buildConfig(data, level, profile);
    seed = _seedArg ?? math.Random().nextInt(1 << 31);
    rng = math.Random(seed);
    fx = math.Random(seed ^ 0x5eed);
    reset();
    active = true;
    paused = false;
    tutorial = Tutorial()..start(level, enabled: hints);
  }

  // main.js: stop — уничтожить бой целиком: ничего не переходит в следующий
  void stop() {
    tutorial?.stop();
    // Частиц ещё нет, если боя не было (level задаёт только start)
    if (level != null) {
      particles.list = [];
      particles.rings = [];
    }
    active = false;
    paused = false;
    level = null;
    onEnd = null;
    onAmmoSpent = null;
    ground = null;
    cannon = null;
    rampart = null;
    ammo = {};
    fortress = [];
    fortGuns = [];
    allies = [];
    ships = [];
    balls = [];
    impacts = [];
    keys = {};
  }

  // main.js: reset
  void reset() {
    physics = Physics(physicsConfigOf(cfg))..create();
    terrain = Terrain(cfg);
    ballistics = Ballistics(cfg, terrain);
    particles = Particles(cfg: cfg, physics: physics, fx: fx, enabled: effects);
    entities = Entities(cfg: cfg, physics: physics, terrain: terrain, rng: rng, fx: fx);
    state = 'play';
    time = 0;
    ships = [];
    balls = [];
    impacts = [];
    spawnIndex = 0;
    sunk = 0;
    keyLost = null;
    sunkTypes = {};
    ammo = Map.of(cfg.ammo);
    ammoGift = Map.of(cfg.ammoGift ?? const {});
    routed = 0;
    routedTypes = {};
    escaped = 0;
    endTimer = 0;
    endReported = false;
    shots = 0;
    hits = 0;
    powderSpent = 0;
    powder = cfg.powderStore.start;
    powderTimer = 0;
    ground = entities.createGround();
    allies = [];
    if (cfg.scene == 'harbour') {
      fortress = [];
      rampart = null;
      entities.fortGunSpots = [];
      for (final a in cfg.allies) {
        final s = entities.createShip(a.type, a.x, a.x, ShipOpts.fromAlly(a));
        ships.add(s);
        allies.add(s);
      }
      final hostIdx = cfg.allies.indexWhere((a) => a.player == true);
      if (hostIdx == -1) throw StateError('Сцена harbour: нет своего корабля с player');
      cannon = entities.createPlayerCannon(allies[hostIdx]);
      final mounts = [
        for (var i = 0; i < allies.length; i++)
          if (cfg.allies[i].support == true) allies[i],
      ].take(cfg.fortGuns.count);
      fortGuns = [for (final s in mounts) entities.createShipFortGun(s)];
    } else {
      fortress = entities.createFortress(ground!);
      rampart = entities.createRampart();
      cannon = entities.createPlayerCannon();
      fortGuns = [for (final p in entities.fortGunSpots) entities.createFortGun(p.x, p.y)];
    }
    physics.world.setContactListener(this);
  }

  // ---------- Контакты (ContactListener) — тела в game_contacts.dart ----------
  // main.js: world.on('begin-contact', onContact)
  @override
  void beginContact(Contact contact) => onContact(contact);

  // main.js: world.on('pre-solve', onPreSolve)
  @override
  void preSolve(Contact contact, Manifold oldManifold) => onPreSolve(contact);

  @override
  void endContact(Contact contact) {}

  @override
  void postSolve(Contact contact, ContactImpulse impulse) {}

  // main.js: allBricks — кладка крепости и доски всех кораблей
  List<Brick> allBricks() {
    final out = List<Brick>.of(fortress);
    for (final s in ships) {
      out.addAll(s.bricks);
    }
    return out;
  }

  // ---------- Обновление ----------
  // main.js: step
  void step(double dt) {
    // main.js: step — время боя (только в игре) и время волн (всегда)
    if (state == 'play') time += dt;
    physics.time += dt;

    // main.js: step — появление кораблей
    final lvl = cfg.fleet;
    while (spawnIndex < lvl.length && time >= lvl[spawnIndex].t) {
      final e = lvl[spawnIndex++];
      ships.add(entities.createShip(e.type, e.x0 ?? cfg.world.width + 6, e.stopX, ShipOpts.fromFleet(e)));
    }

    // main.js: step — пушка игрока: поворот, перезарядка, откат, ремонт
    final c = cannon!, pc = cfg.playerCannon;
    entities.updateCannonPivot(c);
    if (state == 'play' && c.hp > 0) {
      if (keys.contains('ArrowUp') || keys.contains('KeyW')) {
        c.angle = math.min(pc.maxAngle, c.angle + pc.turnSpeed * dt);
      }
      if (keys.contains('ArrowDown') || keys.contains('KeyS')) {
        c.angle = math.max(pc.minAngle, c.angle - pc.turnSpeed * dt);
      }
    }
    c.reload = math.max(0.0, c.reload - dt);
    c.recoil = math.max(0.0, c.recoil - dt * 3);
    if (c.repair > 0) {
      c.repair -= dt;
      if (particles.enabled && fx.nextDouble() < dt * 5) {
        particles.spawn(Particle(
          type: 'spark',
          x: c.pivot.x + (fx.nextDouble() - 0.5) * 0.8,
          y: c.pivot.y,
          vx: (fx.nextDouble() - 0.5) * 2,
          vy: 1 + fx.nextDouble() * 2,
          g: -9.8,
          size: 0.06,
          life: 0.3,
          max: 0.3,
          color: [255, 210, 120],
        ));
      }
      if (c.repair <= 0) {
        c.repair = 0;
        c.hp = c.maxHp;
        events.sound('repaired');
      }
    }

    // main.js: step — подвоз пороха: 1 мешок раз в resupplyEvery секунд, пока склад не полон
    final ps = cfg.powderStore;
    if (ps.resupply != false && powder < ps.capacity) {
      powderTimer += dt;
      if (powderTimer >= ps.resupplyEvery) {
        powderTimer -= ps.resupplyEvery;
        powder++;
      }
    } else {
      powderTimer = 0;
    }

    // main.js: step — пушки крепости
    for (final g in fortGuns) {
      if (g.alive) fortGunAI(g, dt);
    }

    // main.js: step — корабли: плавучесть, ход, ИИ (removeShip пересоздаёт ships — обходим копию)
    for (final s in List<Ship>.of(ships)) {
      if (s.removed) continue;
      double mul = 1;
      if (!s.alive) {
        s.deadTime += dt; // тонет от воды в трюме (течь в днище — killShip), плавучесть не урезается
      } else {
        mul = 0.85 + 0.15 * (s.hp / s.maxHp); // пробоины — корабль садится ниже
      }
      if (s.alive) updateShipDamage(s);
      if (s.alive && s.wheel != null) steamerEffects(s, dt);
      waterEffects(s, dt);
      pourEffects(s);
      updateFire(s, dt);
      final sub = physics.applyBuoyancyPoints(s.hull, s.points, s.cellH, mul);
      updateFlooding(s, dt);
      if (s.alive && sub > 0) {
        final v = s.hull.linearVelocity;
        final x = s.hull.position.x;
        final speed = s.T.speed * s.speedMul * speedFactor(s);
        // Отход — разбит, вышел срок (leaveAt) или бой на удержание кончен
        final double targetV = s.ally
            ? math.max(-0.3, math.min(0.3, (s.stopX - x) * 0.5))
            : s.retreat
                ? speed
                : x > s.stopX
                    ? -speed
                    : 0;
        // Тяга: компенсируем сопротивление воды на целевой скорости + подруливаем к ней
        final dragAtTarget = targetV * cfg.water.dragX * sub * cfg.water.density;
        applyForceToCenter(s.hull, Vector2((targetV - v.x) * s.hull.mass * 3 + dragAtTarget, 0));
        if (state == 'play') shipAI(s, dt);
      }
      // Время корабля вышло (leaveAt) — разворачивается и уходит
      if (s.alive && s.leaveAt != null && time >= s.leaveAt! && state == 'play') s.retreat = true;
      if (s.retreat && s.alive && shipLeftEdge(s) > cfg.world.width) {
        // скрылся за правым краем целиком
        if (s.routed) {
          routed++;
          routedTypes[s.type] = (routedTypes[s.type] ?? 0) + 1;
        } else if (state == 'play') {
          escaped++;
        }
        removeShip(s);
      }
      // Убираем, когда лёг на дно (тонет ~25–30 с); 45 с — на случай, если сел на склон
      if (!s.alive && (s.deadTime > 45 || s.hull.position.y < cfg.water.seabedY + 1.2 && s.deadTime > 6)) {
        removeShip(s);
      }
    }

    // main.js: step — плавучесть и уборка кирпичей
    for (final br in allBricks()) {
      if (!br.alive) continue;
      if (insideHull(br.body.position) != null) continue; // лежит в трюме — сухо
      final inWater = physics.applyBuoyancySimple(br.body, br.w * br.h, br.h / 2);
      if (inWater) {
        br.wet += dt;
        final p = br.body.position;
        if ((br.wet > 8 && p.y < cfg.water.level - 2) || br.wet > 25) destroyBrickQuiet(br);
      }
      if (br.body.position.y < cfg.water.seabedY - 3) destroyBrickQuiet(br);
    }

    // main.js: step — ядра (по индексу: осколки, добавленные explode, обходятся в том же проходе)
    for (var i = 0; i < balls.length; i++) {
      final b = balls[i];
      if (!b.alive) continue;
      b.age += dt;
      final p = b.body.position, v = b.body.linearVelocity;
      final surf = physics.waterY(p.x);
      // Ядро в трюме корабля — сухое и остаётся там (утяжеляет корабль)
      // Трюм «свой» держится, пока ядро в нём: проходящий корабль, перекрывший этот, его не перехватывает
      final hs = b.holdShip;
      final inHold = (hs != null && !hs.removed && inHullOf(hs, p)) ? hs : insideHull(p, b);
      b.holdShip = inHold;
      final inWater = inHold == null && p.y < surf;
      if (inWater && !b.inWater) {
        if (!b.wasWet) b.hits += 2; // в воде ядро теряет силу
        b.wasWet = true;
        particles.splash(p.x, surf, v.y.abs(), v.x, v.y);
        events.sound('splash', x: p.x, power: v.y.abs() / 14);
        if (b.heat > 0) {
          b.heat = 0;
          particles.smoke(p.x, surf, 0, 1, 5); // калёное шипит и гаснет
        }
      }
      // Пузырьковый след ядра под водой (только частицы)
      if (inWater && particles.enabled && fx.nextDouble() < dt * 14 * math.min(1.0, _hypot(v.x, v.y) / 2)) {
        particles.spawn(Particle(
          type: 'bubble',
          x: p.x + (fx.nextDouble() - 0.5) * b.B.radius,
          y: p.y + b.B.radius,
          g: 0,
          vx: 0,
          vy: 0.4 + fx.nextDouble() * 0.4,
          size: 0.025 + fx.nextDouble() * 0.03,
          life: 3,
          max: 3,
          ph: fx.nextDouble() * 6.28,
        ));
      }
      if (b.heat > 0) {
        b.heat = math.max(0.0, b.heat - dt / cfg.fire.heatTime);
        // Калёное ядро в трюме поджигает корабль изнутри, пока не остынет
        if (inHold != null && inHold.alive) feedHoldFire(inHold, b, dt);
      }
      // Трубка подожжена ударом — бомба рвётся, где окажется через delay (если не упала в воду)
      if (b.fuse && b.fuseTimer != null) {
        b.fuseTimer = b.fuseTimer! - dt;
        if (b.fuseTimer! <= 0) {
          explode(b);
          continue;
        }
      }
      if (fuseVisible(b) && particles.enabled && fx.nextDouble() < dt * 20) {
        particles.spawn(Particle(
          type: 'spark',
          x: p.x,
          y: p.y + b.B.radius,
          vx: (fx.nextDouble() - 0.5) * 1.5,
          vy: 0.5 + fx.nextDouble(),
          g: -4,
          size: 0.04,
          life: 0.2,
          max: 0.2,
          color: [255, 200, 90],
        ));
      }
      // Команда выбрасывает ядра из трюма (выброшено — ядро удалено)
      if (updateJettison(b, inHold, dt)) continue;
      b.inWater = inWater;
      // Сопротивление воздуха: a = −k·|v|·v (k — ball.drag); в воде и в трюме — нет
      if (b.drag != 0 && !inWater && inHold == null) {
        final sp = _hypot(v.x, v.y), f = b.drag * sp * b.body.mass;
        applyForceToCenter(b.body, Vector2(-f * v.x, -f * v.y));
      }
      if (inWater) physics.applyBuoyancySimple(b.body, math.pi * b.B.radius * b.B.radius, b.B.radius);
      final resting = inHold == null && ((b.age > 3 && _hypot(v.x, v.y) < 0.3) || b.age > 12);
      if (resting || p.y < cfg.water.seabedY + 0.4 || p.x > cfg.world.width + 15 || p.x < -5) {
        b.alive = false;
        physics.world.destroyBody(b.body);
      }
    }
    balls = balls.where((b) => b.alive).toList();

    // main.js: step — шаг мира, разрыв перегруженных соединений, попадания
    physics.world.stepDt(dt);
    physics.checkJointStress(1 / dt);
    processImpacts();
    // main.js: step — частицы и конец боя
    particles.update(dt);
    checkEnd();
    // main.js: step — Tutorial.update
    tutorial?.update(this, dt);
    // main.js: step — звук конца боя и итоги через endDelay
    if (state != 'play' && endTimer == 0) events.sound(state);
    if (state != 'play' && !endReported) {
      endTimer += dt;
      if (endTimer >= endDelay) {
        endReported = true;
        onEnd?.call(results());
      }
    }
  }
}

/// `Math.hypot` для двух чисел.
double _hypot(double x, double y) => math.sqrt(x * x + y * y);
