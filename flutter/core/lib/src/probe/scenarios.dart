/// Сценарии S1–S5 пробы физики: те же числа и порядок вызовов, что в
/// `tool/reference/planck_probe.js` (эталон planck). Менять только вместе с ним.
library;

import 'dart:math' as math;

import 'probe_config.dart';
import 'probe_scene.dart';

typedef ScenarioResult = Map<String, num>;

const String probeEngine = 'forge2d-0.14.2+1';
const List<String> allScenarioIds = ['S1', 'S2', 'S3', 'S3b', 'S4', 'S5'];

const double _dt = 1 / 60;

double _rms(double sumSq, int n) => n > 0 ? math.sqrt(sumSq / n) : 0;

ScenarioResult _brickResult(ProbeScene s) => {
  'jointsTotal': s.jointsTotalAtBuild,
  'jointsBroken': s.jointsTotalAtBuild - s.jointsAlive,
  'bricksDestroyed': s.bricksDestroyed,
  'integrity': s.integrity(),
  'maxBrickDrift': s.maxBrickDrift(),
};

/// Состояние расписания сценария: номер выстрела, флаг сброса замера.
/// Создаётся [buildScenario]; [scheduledShots] зовут перед каждым шагом.
class ScenarioRun {
  ScenarioRun(this.id, this.scene);

  final String id;
  final ProbeScene scene;
  int _shots = 0;
  bool _timingsReset = false;

  static const List<double> _s2Ys = [9.6, 10.0, 9.2, 9.6, 10.0, 9.2];

  /// Выстрелы и сброс замера по расписанию сценария; перед каждым `scene.step`.
  void scheduledShots() {
    final s = scene;
    switch (id) {
      case 'S2':
        if (_shots < 6 && s.time >= 0.5 + 2 * _shots) {
          s.fire('iron', 14, _s2Ys[_shots], -20, 1);
          _shots++;
        }
      case 'S5':
        if (!_timingsReset && s.time >= 5) {
          s.timings.reset();
          _timingsReset = true;
        }
        if (s.time >= 0.25 * (_shots + 1)) {
          final r1 = s.rng.nextDouble();
          final r2 = s.rng.nextDouble();
          if (_shots % 2 == 0) {
            s.fire('iron', 16, 11 + 2 * r1, -20, 2 * r2);
          } else {
            s.fire('iron', 12, 14, 8 + 8 * r1, 3 * r2);
          }
          _shots++;
        }
    }
  }
}

/// Конфиг сцены сценария: задаётся при создании [ProbeScene].
ProbeConfig configFor(String id) {
  switch (id) {
    case 'S1':
    case 'S2':
      return const ProbeConfig(shore: cemeteryShore, fortress: cemeteryFortress);
    case 'S5':
      return const ProbeConfig(fortress: s5Fortress);
    default:
      return const ProbeConfig();
  }
}

/// Пустая сцена с конфигом сценария [id].
ProbeScene createScene(String id, {required int seed}) =>
    ProbeScene(cfg: configFor(id), seed: seed);

/// Строит сценарий [id] в [scene] (созданной с [configFor] — см. [createScene]).
ScenarioRun buildScenario(String id, ProbeScene scene) {
  switch (id) {
    case 'S1':
    case 'S2':
      scene.addShore(cemeteryShore);
      scene.addFortress(cemeteryFortress, cemeteryShore);
    case 'S3':
      scene.addShore(baseShore);
      scene.addFrigate(30);
    case 'S3b':
      scene.addShore(baseShore);
      final ship = scene.addFrigate(30);
      for (final x in const [-1.0, 0.0, 1.0]) {
        scene.dropInHold(ship, x);
      }
      scene.setHoldWater(ship, 0.3);
    case 'S4':
      scene.addShore(baseShore);
      scene.addFrigate(18, targetV: 0.6);
      scene.addFrigate(34, targetV: -0.6);
    case 'S5':
      scene.addShore(baseShore);
      scene.addFortress(s5Fortress, baseShore);
      for (int k = 0; k < 8; k++) {
        scene.addFrigate(16.0 + 4 * k);
      }
    default:
      throw ArgumentError('Неизвестный сценарий $id');
  }
  return ScenarioRun(id, scene);
}

/// S3 / S3b: фрегат на воде, 35 с; [withHold] — ядра и вода в трюме.
ScenarioResult _floatRun(int seed, bool withHold) {
  final scene = createScene(withHold ? 'S3b' : 'S3', seed: seed);
  buildScenario(withHold ? 'S3b' : 'S3', scene);
  final ship = scene.ships.first;
  int n = 0, n1 = 0, n2 = 0;
  double sumY = 0, sumSq = 0, maxAbs = 0, sq1 = 0, sq2 = 0;
  for (int i = 0; i < 2100; i++) {
    scene.step(_dt);
    if (scene.time >= 5) {
      final a = ship.hull.angle * 180 / math.pi;
      n++;
      sumY += ship.hull.position.y;
      sumSq += a * a;
      maxAbs = math.max(maxAbs, a.abs());
      if (scene.time < 20) {
        n1++;
        sq1 += a * a;
      } else {
        n2++;
        sq2 += a * a;
      }
    }
  }
  final res = <String, num>{
    'hullYMean': n > 0 ? sumY / n : 0,
    'rollRmsDeg': _rms(sumSq, n),
    'rollMaxDeg': maxAbs,
  };
  if (withHold) {
    res['afloat'] = ship.hull.position.y > 1.0 ? 1 : 0;
  } else {
    res['rollRms1'] = _rms(sq1, n1);
    res['rollRms2'] = _rms(sq2, n2);
  }
  res['mastJointsBroken'] = scene.mastJointsBroken();
  return res;
}

ScenarioResult runScenario(String id, {required int seed}) {
  switch (id) {
    case 'S1':
      {
        final s = createScene(id, seed: seed);
        buildScenario(id, s);
        for (int i = 0; i < 600; i++) {
          s.step(_dt);
        }
        return _brickResult(s);
      }
    case 'S2':
      {
        final s = createScene(id, seed: seed);
        final run = buildScenario(id, s);
        while (s.time < 15.5) {
          run.scheduledShots();
          s.step(_dt);
        }
        return _brickResult(s);
      }
    case 'S3':
      return _floatRun(seed, false);
    case 'S3b':
      return _floatRun(seed, true);
    case 'S4':
      {
        final s = createScene(id, seed: seed);
        buildScenario(id, s);
        final a = s.ships[0], b = s.ships[1];
        double vMin = double.infinity;
        for (int i = 0; i < 2400; i++) {
          s.step(_dt);
          if (s.time >= 10 && s.time <= 30) {
            final ra = a.hull.linearVelocity.x.abs() / 0.6;
            final rb = b.hull.linearVelocity.x.abs() / 0.6;
            vMin = math.min(vMin, math.min(ra, rb));
          }
        }
        return {
          'passed': a.hull.position.x > b.hull.position.x ? 1 : 0,
          'vMinRatio': vMin.isFinite ? vMin : 0,
        };
      }
    case 'S5':
      {
        final s = createScene(id, seed: seed);
        final run = buildScenario(id, s);
        int bodiesMax = 0;
        while (s.time < 60) {
          run.scheduledShots();
          s.step(_dt);
          bodiesMax = math.max(bodiesMax, s.physics.world.bodies.length);
        }
        final t = s.timings;
        return {
          'bodiesMax': bodiesMax,
          'joints': s.jointsAlive,
          'stepMsMean': t.meanMs,
          'stepMsP95': t.p95Ms,
          'forcesMs': t.forcesMs,
          'worldMs': t.worldMs,
          'jointsMs': t.jointsMs,
        };
      }
    default:
      throw ArgumentError('Неизвестный сценарий $id');
  }
}

/// S2 — [runs] прогонов с зёрнами seed…seed+runs−1, остальные — один прогон.
/// Формат JSON — как у эталона planck.
Map<String, Object> runAll(
  List<String> ids, {
  int runs = 1,
  int seed = 1,
  void Function(String id, int run)? onProgress,
}) {
  final scenarios = <String, Object>{};
  for (final id in ids) {
    final n = id == 'S2' ? runs : 1;
    final list = <ScenarioResult>[];
    for (int i = 0; i < n; i++) {
      onProgress?.call(id, i);
      list.add(runScenario(id, seed: seed + i));
    }
    final mean = <String, num>{};
    for (final k in list.first.keys) {
      mean[k] = list.fold<double>(0, (s, r) => s + r[k]!) / list.length;
    }
    scenarios[id] = {'runs': list, 'mean': mean};
  }
  return {
    'engine': probeEngine,
    'date': DateTime.now().toUtc().toIso8601String(),
    'scenarios': scenarios,
  };
}
