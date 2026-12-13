/// Сценарии механики M1–M8 на Dart-бое: перенос `tools/mechanics-node.js` веба (объект `SCENARIOS` и `runners`) дословно —
/// уровень, координаты, сроки, коэффициенты регулятора M8, способы подсчёта метрик. Эталон planck —
/// `test/reference/mechanics_web.json`; сравнение — `bin/mechanics.dart --compare`, `test/battle/mechanics_test.dart`.
///
/// Каждый сценарий — новый бой (`Game(data, seed: s, effects: false)`), спавн отключён, корабль стоит (stopX = x),
/// стрельба кораблей и пушек крепости выключена, игрок не стреляет. Шаг — `step(1/60)`.
/// Метрика, которая не наступила за срок, записывается длительностью сценария (после события).
library;

import 'dart:math' as math;

import 'package:forge2d/forge2d.dart' hide Particle;

import '../config/build_config.dart';
import '../data/game_data.dart';
import '../physics/bricks.dart';
import 'entities.dart';
import 'game.dart';

// mechanics-node.js: SCENARIOS
const double _dt = 1 / 60;
const double _settle = 2;
const String _shipType = 'frigate';
const double _shipX = 30;

/// Сценарии по порядку (`Object.keys(runners)`).
const List<String> mechanicsScenarioIds = ['M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'M7', 'M8'];

/// Значения метрик по зёрнам: сценарий → метрика → значения (по порядку `seeds`).
typedef MechanicsValues = Map<String, Map<String, List<double>>>;

/// Прогон сценариев: по каждому зерну из [seeds] (в вебе — 1..N). [only] — подмножество сценариев.
MechanicsValues runMechanics(
  GameData data, {
  required List<int> seeds,
  Set<String>? only,
  void Function(String id, int seed)? onProgress,
}) {
  final out = <String, Map<String, List<double>>>{};
  for (final id in mechanicsScenarioIds) {
    if (only != null && !only.contains(id)) continue;
    final values = <String, List<double>>{};
    for (final seed in seeds) {
      onProgress?.call(id, seed);
      final r = runMechanicsScenario(data, id, seed);
      r.forEach((k, v) {
        if (!v.isFinite) throw StateError('$id/$k: не конечное число ($v)');
        (values[k] ??= []).add(v);
      });
    }
    out[id] = values;
  }
  return out;
}

/// Один сценарий на одном зерне: метрика → значение.
Map<String, double> runMechanicsScenario(GameData data, String id, int seed) => switch (id) {
      'M1' => _m1(data, seed),
      'M2' => _m2(data, seed),
      'M3' => _m3(data, seed),
      'M4' => _m4(data, seed),
      'M5' => _m5(data, seed),
      'M6' => _m6(data, seed),
      'M7' => _m7(data, seed),
      'M8' => _m8(data, seed),
      _ => throw ArgumentError('Неизвестный сценарий $id'),
    };

/// Среднее значений.
double mechanicsMean(List<num> v) => v.isEmpty ? double.nan : v.fold<double>(0, (a, b) => a + b) / v.length;

// ---------- Допуски сверки с planck ----------

/// Допуск метрики: абсолютный (в единицах метрики) или относительный (доля среднего planck).
class MechanicsTolerance {
  final bool absolute;
  final double limit;
  const MechanicsTolerance.abs(this.limit) : absolute = true;
  const MechanicsTolerance.rel(this.limit) : absolute = false;

  /// Отклонение среднего Dart от среднего planck в единицах допуска (абсолютное или доля).
  double deviation(double dart, double planck) => absolute ? (dart - planck) : (dart - planck) / planck;

  bool passes(double dart, double planck, {double scale = 1}) => deviation(dart, planck).abs() <= limit * scale + 1e-12;

  /// Допуск по метрике и среднему planck:
  /// - доли-исходы 0/1 (`sunk`) — абсолютный 0,2;
  /// - приток через борт M8 (`inflowPctPerS*`, ~0,07–0,3 %/с) — относительный 30% или абсолютный 0,03 %/с, что шире:
  ///   при 30° приток — только слой глубже `flood.deck.shed` (0,1 м), он зависит от крена и волны почти пороговым образом;
  ///   абсолютные 0,15 %/с больше самой величины и ничего не проверяли бы;
  /// - среднее по модулю < 1 — абсолютный 0,15;
  /// - иначе — относительный 15%.
  factory MechanicsTolerance.of(String metric, double planckMean) {
    if (metric == 'sunk') return const MechanicsTolerance.abs(0.2);
    if (metric.startsWith('inflowPctPerS')) {
      return planckMean.abs() * 0.3 >= 0.03 ? const MechanicsTolerance.rel(0.3) : const MechanicsTolerance.abs(0.03);
    }
    if (planckMean.abs() < 1) return const MechanicsTolerance.abs(0.15);
    return const MechanicsTolerance.rel(0.15);
  }
}

// ---------- Сцена ----------

/// mechanics-node.js: scene — бой на уровне сценария, спавн отключён, пушки крепости молчат; корабль, если нужен.
class _Scene {
  final Game g;
  Ship? s;
  _Scene(GameData data, int seed, String level, {bool ship = true, double? shipX, double? stopX})
      : g = Game(data, seed: seed, effects: false) {
    g.start(data.levels.get(level)!, freshProfileMap());
    g.paused = true;
    g.spawnIndex = g.cfg.fleet.length; // веб: CFG.fleet.forEach(e => e.t += 1e6)
    for (final gun in g.fortGuns) {
      gun.reload = 1e9;
    }
    if (ship) {
      final x = shipX ?? _shipX;
      final sh = g.entities.createShip(_shipType, x, stopX ?? x);
      for (final c in sh.cannons) {
        c.fireTimer = 1e9;
      }
      g.ships.add(sh);
      s = sh;
    }
  }

  void step() => g.step(_dt);

  void run(double seconds) {
    final n = (seconds / _dt).round();
    for (var i = 0; i < n; i++) {
      step();
    }
  }

  /// mechanics-node.js: loop — шагает до срока; check(t) после каждого шага (t — секунды после события); true — выход.
  void loop(double duration, bool Function(double t) check) {
    final n = (duration / _dt).round();
    for (var i = 1; i <= n; i++) {
      step();
      if (check(i * _dt)) return;
    }
  }
}

// M1: { level: 'training', duration: 90, igniteLocalX: 0, igniteLocalY: 'hh', ignitePower: 'CFG.fire.ignite' }
Map<String, double> _m1(GameData data, int seed) {
  const duration = 90.0;
  final o = _Scene(data, seed, 'training'), s = o.s!, g = o.g;
  o.run(_settle);
  final w = s.hull.worldPoint(Vector2(0, s.hh));
  g.ignite(s, w.x, w.y, g.cfg.fire.ignite);
  double? out;
  o.loop(duration, (t) {
    if (out == null && s.fires.isEmpty) out = t;
    return false;
  });
  return {'hullLossPct': (s.maxHp - s.hp) / s.maxHp * 100, 'fireOutT': out ?? duration};
}

// M2: { level: 'training', duration: 90, holeDx: [-1, 1], holeDy: 0.05 }
Map<String, double> _m2(GameData data, int seed) {
  const duration = 90.0, holeDy = 0.05;
  final o = _Scene(data, seed, 'training'), s = o.s!, g = o.g;
  o.run(_settle);
  for (final dx in const [-1.0, 1.0]) {
    final w = s.hull.worldPoint(Vector2(dx, -s.hh + holeDy));
    g.holeHull(s, w.x, w.y);
  }
  var max = 0.0;
  o.loop(duration, (_) {
    max = math.max(max, s.water / s.holdArea * 100);
    return false;
  });
  return {'maxWaterPct': max, 'sunk': s.alive ? 0 : 1};
}

// M3: { level: 'training', duration: 60, fullFraction: 0.99, underDepth: 1 }
Map<String, double> _m3(GameData data, int seed) {
  const duration = 60.0, fullFraction = 0.99, underDepth = 1.0;
  final o = _Scene(data, seed, 'training'), s = o.s!, g = o.g;
  o.run(_settle);
  g.killShip(s);
  double? tFull, tUnder, tRemoved;
  o.loop(duration, (t) {
    if (tFull == null && s.water >= fullFraction * s.holdArea) tFull = t;
    final p = s.hull.position;
    if (tUnder == null && p.y < g.physics.waterY(p.x) - underDepth) tUnder = t;
    if (tRemoved == null && s.removed) {
      tRemoved = t;
      return true;
    }
    return false;
  });
  return {'tFull': tFull ?? duration, 'tUnder': tUnder ?? duration, 'tRemoved': tRemoved ?? duration};
}

// M4: { level: 'training', duration: 40, offsets: [-0.6, 0, 0.6], dy: 0.3, vy: -1 }
Map<String, double> _m4(GameData data, int seed) {
  const duration = 40.0, dy = 0.3, vy = -1.0;
  final o = _Scene(data, seed, 'training'), s = o.s!, g = o.g;
  o.run(_settle);
  final c = s.hull.position.clone();
  final balls = [
    for (final dx in const [-0.6, 0.0, 0.6]) g.entities.createBall('iron', 'enemy', c.x + dx, c.y + dy, 0, vy, born: g.time),
  ];
  g.balls.addAll(balls);
  final gone = List<double?>.filled(balls.length, null);
  o.loop(duration, (t) {
    for (var i = 0; i < balls.length; i++) {
      if (gone[i] == null && !balls[i].alive) gone[i] = t;
    }
    return gone.every((x) => x != null);
  });
  final sorted = [for (final x in gone) x ?? duration]..sort();
  return {'tGone1': sorted[0], 'tGone2': sorted[1], 'tGone3': sorted[2]};
}

/// M5: осколки, попавшие в корабль (корпус, доски, пушки, колесо). Веб оборачивает processImpacts и смотрит очередь
/// impacts перед разбором; здесь — обёртка над слушателем контактов: удары, добавленные onContact за шаг, — те же записи.
class _ShardHits implements ContactListener {
  final Game g;
  final Ship s;
  final Set<Ball> hit = {};
  _ShardHits(this.g, this.s);

  bool _ofShip(Object t) {
    if (identical(g.shipOf(t), s)) return true;
    final part = t is ShipGun ? t.ship : (t is Wheel ? t.ship : null); // веб: imp.target.ship
    return identical(part, s);
  }

  @override
  void beginContact(Contact contact) {
    final n0 = g.impacts.length;
    g.beginContact(contact);
    for (var i = n0; i < g.impacts.length; i++) {
      final imp = g.impacts[i];
      if (imp.ball.B.shard == true && _ofShip(imp.target)) hit.add(imp.ball);
    }
  }

  @override
  void preSolve(Contact contact, Manifold oldManifold) => g.preSolve(contact, oldManifold);

  @override
  void endContact(Contact contact) => g.endContact(contact);

  @override
  void postSolve(Contact contact, ContactImpulse impulse) => g.postSolve(contact, impulse);
}

// M5: { level: 'training', duration: 3, gapLeft: 0.5 }
Map<String, double> _m5(GameData data, int seed) {
  const duration = 3.0, gapLeft = 0.5;
  final o = _Scene(data, seed, 'training'), s = o.s!, g = o.g;
  o.run(_settle);
  final counter = _ShardHits(g, s);
  g.physics.world.setContactListener(counter);
  final hw = s.halfWidthAt(s.hh);
  final w = s.hull.worldPoint(Vector2(-hw - gapLeft, s.hh)); // слева от борта на высоте палубы
  final bomb = g.entities.createBall('bomb', 'player', w.x, w.y, 0, 0, born: g.time);
  g.balls.add(bomb);
  g.explode(bomb);
  o.loop(duration, (_) => false);
  return {
    'hullDmg': s.maxHp - s.hp,
    'shardsHit': counter.hit.length.toDouble(),
    'menLost': (s.menMax - s.men).toDouble(),
    'gunsDown': s.cannons.where((c) => !c.alive).length.toDouble(),
  };
}

// M6: { level: 'training', duration: 90, shipX: 30, stopX: 20, hpFraction: 0.25 }
Map<String, double> _m6(GameData data, int seed) {
  const duration = 90.0, hpFraction = 0.25;
  final o = _Scene(data, seed, 'training', shipX: 30, stopX: 20), s = o.s!, g = o.g;
  o.run(_settle);
  s.hp = s.maxHp * hpFraction;
  double? tEdge;
  o.loop(duration, (t) {
    if (s.removed || g.shipLeftEdge(s) > g.cfg.world.width) {
      tEdge = t;
      return true;
    }
    return false;
  });
  return {'tEdge': tEdge ?? duration};
}

// M7: { level: 'signal-holds', duration: 5, from: { x: 35, y: 3 }, powder: 5, columnTol: 0.5 }
Map<String, double> _m7(GameData data, int seed) {
  const duration = 5.0, fromX = 35.0, fromY = 3.0, powder = 5, columnTol = 0.5;
  final o = _Scene(data, seed, 'signal-holds', ship: false), g = o.g, cfg = g.cfg;
  final fort = g.fortress;
  // Средний кирпич кладки (по индексу) — в башне, за 33 м от пушки корабля: не достаётся; берём морскую колонну стены
  final maxX = fort.map((b) => b.body.position.x).reduce(math.max);
  // Сортировка по y устойчивая, как Array.prototype.sort в JS: при равных y — порядок кладки
  final idx = [for (var i = 0; i < fort.length; i++) if (fort[i].body.position.x >= maxX - columnTol) i];
  idx.sort((a, b) {
    final c = fort[a].body.position.y.compareTo(fort[b].body.position.y);
    return c != 0 ? c : a.compareTo(b);
  });
  final mid = fort[idx[(idx.length - 1) ~/ 2]];
  final target = (x: mid.body.position.x, y: mid.body.position.y);
  final v = cfg.powderSpeed[powder] * cfg.balls['iron']!.speedMul;
  final k = g.dragK('enemy', 'iron');
  final sol = g.ballistics.solveShot((x: fromX, y: fromY), 0, -1, target, v, false, k);
  if (sol == null) throw StateError('M7: цель не достаётся');
  int countJoints() {
    final set = <Joint>{};
    for (final b in fort) {
      set.addAll(b.joints);
    }
    return set.length;
  }

  final joints0 = countJoints();
  // Владелец — не игрок и не корабль (веб: {}): удар по кладке усилен shellPower, как у ядра корабля
  final ball = g.entities.createBall('iron', Object(), fromX, fromY, -math.cos(sol.th) * v, math.sin(sol.th) * v, born: g.time);
  ball.drag = k;
  g.balls.add(ball);
  o.run(duration);
  return {
    'bricksLost': fort.where((Brick b) => !b.alive).length.toDouble(),
    'jointsBroken': (joints0 - countJoints()).toDouble(),
    'integrity': g.fortressIntegrity(),
  };
}

// M8: { level: 'training', duration: 25, heelDeg: [30, 40], K: 30000, D: 3000, rampSeconds: 5, lastSeconds: 10 }
// τ = (θ* − θ)·K − ω·D, θ* растёт от 0 до heelDeg за rampSeconds (рывок сразу на полный угол ломал мачты в первый шаг)
Map<String, double> _m8(GameData data, int seed) {
  const duration = 25.0, K = 30000.0, D = 3000.0, rampSeconds = 5.0, lastSeconds = 10.0;
  final res = <String, double>{};
  for (final deg in const [30, 40]) {
    final o = _Scene(data, seed, 'training'), s = o.s!;
    o.run(_settle);
    final full = deg * math.pi / 180, n = (duration / _dt).round(), from = n - (lastSeconds / _dt).round();
    var sum = 0.0, heel = 0.0, cnt = 0;
    for (var i = 0; i < n; i++) {
      final target = full * math.min(1.0, i * _dt / rampSeconds);
      final tau = (target - s.hull.angle) * K - s.hull.angularVelocity * D;
      s.hull.applyTorque(tau);
      o.step();
      if (i >= from) {
        sum += s.inflow / s.holdArea * 100;
        heel += s.hull.angle;
        cnt++;
      }
    }
    res['inflowPctPerS$deg'] = sum / cnt;
    res['heelDeg$deg'] = heel / cnt * 180 / math.pi;
  }
  return res;
}
