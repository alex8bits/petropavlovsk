/// Сцена пробы физики (этап 0): мини-бой без ИИ — силы в порядке шага боя веб-версии
/// (`js/main.js` `Game.step`), шаг Forge2D, разрыв перегруженных соединений, урон ядер
/// по кладке и метрики. Эталон для сверки — `tool/reference/planck_probe.js`.
library;

import 'dart:math' as math;

import 'package:forge2d/forge2d.dart';

import '../physics/bricks.dart';
import '../physics/physics.dart';
import 'probe_config.dart';
import 'probe_entities.dart';

/// Замер времени шага по частям (микросекунды), как `makeTimings` эталона.
class StepTimings {
  static const int bufferSize = 600;

  int _forces = 0, _world = 0, _joints = 0, _total = 0, _count = 0;
  final List<int> _buf = [];
  int _head = 0;

  int get count => _count;

  void add(int forcesUs, int worldUs, int jointsUs, int totalUs) {
    _forces += forcesUs;
    _world += worldUs;
    _joints += jointsUs;
    _total += totalUs;
    _count++;
    // Кольцевой буфер последних 600 значений total
    if (_buf.length < bufferSize) {
      _buf.add(totalUs);
    } else {
      _buf[_head] = totalUs;
      _head = (_head + 1) % bufferSize;
    }
  }

  void reset() {
    _forces = _world = _joints = _total = _count = 0;
    _buf.clear();
    _head = 0;
  }

  double _mean(int us) => _count > 0 ? us / _count / 1000 : 0;

  double get meanMs => _mean(_total);
  double get forcesMs => _mean(_forces);
  double get worldMs => _mean(_world);
  double get jointsMs => _mean(_joints);

  double get p95Ms {
    if (_buf.isEmpty) return 0;
    final s = List<int>.of(_buf)..sort();
    final i = math.min(s.length - 1, (0.95 * s.length).ceil() - 1);
    return s[i] / 1000;
  }
}

class _Impact {
  final ProbeBall ball;
  final Object target;
  final double energy, x, y;
  _Impact(this.ball, this.target, this.energy, this.x, this.y);
}

class ProbeScene implements ContactListener {
  ProbeScene({ProbeConfig? cfg, int seed = 1})
    : cfg = cfg ?? const ProbeConfig(),
      physics = Physics((cfg ?? const ProbeConfig()).physics),
      rng = math.Random(seed) {
    physics.create();
    physics.world.setContactListener(this);
    entities = ProbeEntities(physics, this.cfg);
  }

  /// Ядро удаляется правее этого x (`CFG.world.width + 15`, ширина мира 48 м).
  static const double ballMaxX = 48 + 15;

  /// Дно трюма фрегата + радиус ядра + зазор (локально).
  static const double holdBottom = -0.585 + 0.17 + 0.01;

  final ProbeConfig cfg;
  final Physics physics;
  late final ProbeEntities entities;
  final math.Random rng;

  late Ground ground;
  List<Brick> fortress = [];
  final List<ProbeShip> ships = [];
  final List<ProbeBall> balls = [];
  double time = 0;
  int bricksDestroyed = 0;
  int jointsBrokenStress = 0;
  final StepTimings timings = StepTimings();

  int _jointsTotal = 0;
  final List<_Impact> _impacts = [];

  /// Сколько секунд кирпич в воде (`br.wet`).
  final Map<Brick, double> _wet = {};

  /// Ядра, уже побывавшие в воде (`b.wasWet`).
  final Set<ProbeBall> _wasWet = {};
  final WorldManifold _wm = WorldManifold();
  final Stopwatch _sw = Stopwatch();

  // ---------- Постройка ----------
  void addShore(ShoreConfig s) {
    ground = entities.createGround(s);
  }

  void addFortress(FortressLayout f, ShoreConfig s) {
    final before = physics.jointData.length;
    fortress = entities.createFortress(ground, f, s);
    _jointsTotal += physics.jointData.length - before;
  }

  ProbeShip addFrigate(double x, {int facing = -1, double targetV = 0}) {
    final before = physics.jointData.length;
    final ship = entities.createFrigate(x, facing: facing);
    ship.targetV = targetV;
    ships.add(ship);
    _jointsTotal += physics.jointData.length - before;
    return ship;
  }

  ProbeBall fire(String type, double x, double y, double vx, double vy) {
    final ball = entities.createBall(type, x, y, vx, vy);
    balls.add(ball);
    return ball;
  }

  void setHoldWater(ProbeShip s, double fraction) {
    s.water = fraction * s.holdArea;
  }

  /// Ядро, лежащее в трюме: без плавучести, сопротивления, удаления и роста возраста.
  ProbeBall dropInHold(ProbeShip s, double localX) {
    final p = s.hull.worldPoint(Vector2(localX, holdBottom));
    final ball = entities.createBall('iron', p.x, p.y, 0, 0);
    ball.held = true;
    balls.add(ball);
    return ball;
  }

  // ---------- Контакты ----------
  /// Корабль, которому принадлежит тело (корпус или доска надстройки).
  ProbeShip? _shipOf(Object? ud) {
    if (ud is ProbeShip) return ud;
    if (ud is Brick && ud.owner is ProbeShip) return ud.owner as ProbeShip;
    return null;
  }

  /// Ядро среди тел контакта: ядро, фикстура и тело другой стороны.
  ({ProbeBall ball, Fixture fix, Body body})? _ballContact(Contact c) {
    final fa = c.fixtureA, fb = c.fixtureB;
    final da = fa.body.userData, db = fb.body.userData;
    if (da is ProbeBall) return (ball: da, fix: fb, body: fb.body);
    if (db is ProbeBall) return (ball: db, fix: fa, body: fa.body);
    return null;
  }

  @override
  void beginContact(Contact contact) {
    // Мир заблокирован: только очередь ударов, ничего не создаём и не удаляем
    final bc = _ballContact(contact);
    if (bc == null || !bc.ball.alive || bc.fix.isSensor) return;
    final ball = bc.ball, otherBody = bc.body;
    final other = bc.fix.userData ?? otherBody.userData;
    final Vector2 pt;
    if (contact.manifold.pointCount > 0) {
      contact.getWorldManifold(_wm);
      pt = _wm.points[0].clone();
    } else {
      pt = ball.body.position.clone();
    }
    final vb = ball.body.linearVelocity;
    final vo = otherBody.linearVelocityFromWorldPoint(pt);
    final dx = vb.x - vo.x, dy = vb.y - vo.y;
    final rel = math.sqrt(dx * dx + dy * dy);
    // Каждый следующий отскок наносит меньше урона
    final hitFactor = math.pow(0.5, ball.hits).toDouble();
    ball.hits++;
    if (rel < cfg.minImpactSpeed || other == null) return;
    final energy = 0.5 * ball.body.mass * rel * rel * hitFactor;
    _impacts.add(_Impact(ball, other, energy, pt.x, pt.y));
  }

  @override
  void endContact(Contact contact) {}

  @override
  void preSolve(Contact contact, Manifold oldManifold) {
    if (_ballContact(contact) != null) return; // правила ядер в пробе не нужны
    // Разные корабли не сталкиваются (в глубине сцены они на разных линиях)
    final sa = _shipOf(contact.fixtureA.body.userData);
    final sb = _shipOf(contact.fixtureB.body.userData);
    if (sa != null && sb != null && !identical(sa, sb)) {
      contact.isEnabled = false;
    }
  }

  @override
  void postSolve(Contact contact, ContactImpulse impulse) {}

  // ---------- Урон по кладке ----------
  List<Brick> _allBricks() {
    final out = List<Brick>.of(fortress);
    for (final s in ships) {
      out.addAll(s.bricks);
    }
    return out;
  }

  void _destroyBrick(Brick brick) {
    if (!brick.alive) return;
    brick.alive = false;
    bricksDestroyed++;
    physics.breakAllJoints(brick);
    physics.world.destroyBody(brick.body);
  }

  /// Намокший или упавший на дно: не удар, в `bricksDestroyed` не идёт.
  void _destroyBrickQuiet(Brick brick) {
    if (!brick.alive) return;
    brick.alive = false;
    physics.breakAllJoints(brick);
    physics.world.destroyBody(brick.body);
  }

  void _damageBrick(Brick brick, double dmg) {
    brick.hp -= dmg;
    if (brick.hp <= 0) _destroyBrick(brick);
  }

  void _shockwave(double x, double y, double energy) {
    final radius = math.min(
      cfg.shockMaxRadius,
      math.sqrt(energy) * cfg.shockRadiusPerSqrtJ,
    );
    if (radius < 0.3) return;
    for (final br in _allBricks()) {
      if (!br.alive) continue;
      if (br.tag == 'mast') continue;
      final p = br.body.position;
      final dx = p.x - x, dy = p.y - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > radius) continue;
      final chance = 1 - d / radius;
      for (final j in br.joints.toList()) {
        if (rng.nextDouble() < chance * cfg.shockBreakChance) {
          physics.breakJoint(j);
        }
      }
      if (d > 0.3) {
        _damageBrick(br, energy * cfg.damagePerJoule * 0.15 * chance);
      }
    }
  }

  void _processImpacts() {
    final list = List<_Impact>.of(_impacts);
    _impacts.clear();
    for (final imp in list) {
      final target = imp.target;
      // Удар в корпус и в землю урона в пробе не наносит
      if (target is Brick && target.alive) {
        _damageBrick(
          target,
          imp.energy * cfg.damagePerJoule * imp.ball.type.damage,
        );
        _shockwave(imp.x, imp.y, imp.energy);
      }
    }
  }

  /// Полуширина корпуса фрегата на высоте y (`halfWidthAt` в `js/entities.js`).
  double _halfWidthAt(ProbeShip s, double y) {
    final sc = cfg.frigate.scale;
    final hw = 3.5 * sc, bw = 2.6 * sc, hh = s.hh;
    return bw + (hw - bw) * ((y + hh) / (2 * hh));
  }

  /// Лежит ли точка в трюме корабля (как `Game.inHullOf`).
  bool _inHullOf(ProbeShip s, Vector2 p) {
    final l = s.hull.localPoint(p);
    return l.y > -s.hh &&
        l.y < s.hh + 0.05 &&
        l.x.abs() < _halfWidthAt(s, math.min(l.y, s.hh));
  }

  // ---------- Шаг (порядок js/main.js Game.step) ----------
  void step(double dt) {
    _sw
      ..reset()
      ..start();
    time += dt;
    physics.time = time;
    final pc = cfg.physics;
    final rho = pc.water.density;

    // Корабли: плавучесть, вес воды в трюме, тяга
    for (final s in ships) {
      final mul = 0.85 + 0.15 * (s.hp / s.maxHp);
      final sub = physics.applyBuoyancyPoints(s.hull, s.points, s.cellH, mul);
      final poly = [
        for (final v in s.hold) _pt(s.hull.worldPoint(Vector2(v.x, v.y))),
      ];
      final wp = Physics.fillVessel(poly, s.water);
      if (wp != null) {
        final c0 = Physics.polyCentroid(wp);
        final lc = s.hull.localPoint(Vector2(c0.x, c0.y));
        final c = s.hull.worldPoint(Vector2(lc.x * cfg.slosh, lc.y));
        s.hull.applyForce(Vector2(0, -rho * pc.gravity * s.water), point: c);
      }
      if (s.targetV != 0 && sub > 0) {
        final v = s.hull.linearVelocity;
        final drag = s.targetV * pc.water.dragX * sub * rho;
        s.hull.applyForce(
          Vector2((s.targetV - v.x) * s.hull.mass * 3 + drag, 0),
        );
      }
    }

    // Плавучесть кирпичей (кроме лежащих в трюме) и уборка намокших
    for (final br in _allBricks()) {
      if (!br.alive) continue;
      final bp = br.body.position;
      if (ships.any((s) => _inHullOf(s, bp))) continue; // лежит в трюме — сухо
      final inWater = physics.applyBuoyancySimple(br.body, br.w * br.h, br.h / 2);
      if (inWater) {
        final wet = (_wet[br] ?? 0) + dt;
        _wet[br] = wet;
        final p = br.body.position;
        if ((wet > 8 && p.y < pc.water.level - 2) || wet > 25) {
          _destroyBrickQuiet(br);
        }
      }
      if (br.alive && br.body.position.y < pc.water.seabedY - 3) {
        _destroyBrickQuiet(br);
      }
    }

    // Ядра
    for (final b in balls) {
      if (!b.alive || b.held) continue;
      b.age += dt;
      final p = b.body.position, v = b.body.linearVelocity;
      final inWater = p.y < physics.waterY(p.x);
      if (inWater && !b.inWater) {
        if (!_wasWet.contains(b)) b.hits += 2;
        _wasWet.add(b);
      }
      b.inWater = inWater;
      final sp = math.sqrt(v.x * v.x + v.y * v.y);
      if (b.drag != 0 && !inWater) {
        final f = b.drag * sp * b.body.mass;
        b.body.applyForce(Vector2(-f * v.x, -f * v.y));
      }
      if (inWater) {
        final r = b.type.radius;
        physics.applyBuoyancySimple(b.body, math.pi * r * r, r);
      }
      final resting = (b.age > 3 && sp < 0.3) || b.age > 12;
      if (resting ||
          p.y < pc.water.seabedY + 0.4 ||
          p.x > ballMaxX ||
          p.x < -5) {
        b.alive = false;
        physics.world.destroyBody(b.body);
      }
    }
    balls.removeWhere((b) => !b.alive);
    _wasWet.removeWhere((b) => !b.alive);

    final t1 = _sw.elapsedMicroseconds;
    physics.world.stepDt(dt);
    final t2 = _sw.elapsedMicroseconds;
    jointsBrokenStress += physics.checkJointStress(1 / dt);
    final t3 = _sw.elapsedMicroseconds;
    _processImpacts();
    final t4 = _sw.elapsedMicroseconds;
    _sw.stop();
    timings.add(t1, t2 - t1, t3 - t2, t4);
  }

  static Pt _pt(Vector2 v) => Pt(v.x, v.y);

  // ---------- Метрики ----------
  int get jointsTotalAtBuild => _jointsTotal;
  int get jointsAlive => physics.jointData.length;

  double integrity() {
    if (fortress.isEmpty) return 1;
    int ok = 0;
    for (final b in fortress) {
      if (!b.alive) continue;
      if (_drift(b) < cfg.fortressMinHomeDist) ok++;
    }
    return ok / fortress.length;
  }

  double maxBrickDrift() {
    double m = 0;
    for (final b in fortress) {
      if (!b.alive) continue;
      m = math.max(m, _drift(b));
    }
    return m;
  }

  static double _drift(Brick b) {
    final p = b.body.position;
    final dx = p.x - b.home.x, dy = p.y - b.home.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  int mastJointsBroken() {
    int n = 0;
    for (final s in ships) {
      for (final mast in s.masts) {
        for (final b in mast.sections) {
          if (b == null) continue;
          final j = b.downJoint;
          // breakJoint убирает запись из jointData: порванный сустав — записи нет
          final d = j != null ? physics.jointData[j] : null;
          if (!b.alive || (j != null && (d == null || d.broken))) n++;
        }
      }
    }
    return n;
  }

  Map<String, Object> metrics() {
    final total = jointsTotalAtBuild, alive = jointsAlive;
    final m = <String, Object>{
      'bodies': physics.world.bodies.length,
      'joints': alive,
      'jointsTotal': total,
      'jointsBroken': total - alive,
      'bricksDestroyed': bricksDestroyed,
      'integrity': integrity(),
      'maxBrickDrift': maxBrickDrift(),
    };
    if (ships.isNotEmpty) {
      final h = ships.first.hull;
      m['hullY'] = h.position.y;
      m['rollDeg'] = h.angle * 180 / math.pi;
      m['mastJointsBroken'] = mastJointsBroken();
    }
    m['stepMsMean'] = timings.meanMs;
    m['stepMsP95'] = timings.p95Ms;
    return m;
  }
}
