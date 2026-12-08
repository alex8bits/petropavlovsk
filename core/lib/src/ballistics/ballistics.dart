/// Баллистика без физики: перенос `Game.dragK`, `flyArc`, `solveShot`, `solveFromMuzzle`,
/// `solveAngle`, `arcClears`, `aimOptions` (js/main.js) строка в строку — ответы совпадают с JS.
library;

import 'dart:math' as math;

import '../config/game_config.dart';
import 'js_math.dart';
import 'terrain.dart';

export 'terrain.dart' show Vec, Terrain;

/// Состояние ядра в конце `flyArc`.
class FlyState {
  final double x, y, vx, vy, t;
  const FlyState(this.x, this.y, this.vx, this.vy, this.t);
  Map<String, Object?> toJson() => {'x': x, 'y': y, 'vx': vx, 'vy': vy, 't': t};
}

/// Угол возвышения и время полёта от дула до x цели.
class ShotSolution {
  final double th, t;
  const ShotSolution(this.th, this.t);
  Map<String, Object?> toJson() => {'th': th, 't': t};
}

/// Годная дуга на цель: заряд, угол, ветвь (навесная), время полёта.
class AimOption {
  final int powder;
  final double th;
  final bool high;
  final double t;
  const AimOption(this.powder, this.th, this.high, this.t);
  Map<String, Object?> toJson() => {'powder': powder, 'th': th, 'high': high, 't': t};
}

/// Высота ядра на x цели минус высота цели и время (внутреннее `err` из `solveShot`).
class _Err {
  final double h, t;
  const _Err(this.h, this.t);
}

class Ballistics {
  final GameConfig cfg;
  final Terrain terrain;

  Ballistics(this.cfg, this.terrain);

  /// Наибольший заряд — по числу скоростей в `powderSpeed` (`MAX_POWDER`).
  int get maxPowder => cfg.powderSpeed.length - 1;

  /// Коэффициент сопротивления воздуха (1/м) для стороны ('player' | 'support' | 'enemy') и типа ядра.
  double dragK(String side, String typeKey) {
    final type = cfg.balls[typeKey];
    if (type == null) return 0;
    final d = cfg.airDrag;
    final double s = switch (side) {
      'player' => d.player,
      'support' => d.support,
      'enemy' => d.enemy,
      _ => 0,
    };
    return s * type.dragMul;
  }

  /// Полёт ядра с сопротивлением a = −k·|v|·v (k = 0 — парабола): шаг `world.step`, сила от скорости
  /// в начале шага, затем скорость → позиция. [visit] после каждого шага; вернул true — стоп.
  FlyState flyArc(double x, double y, double vx, double vy, double k,
      bool Function(double x, double y, double vx, double vy, double t) visit,
      [double maxT = 8]) {
    final dt = cfg.world.step, g = cfg.world.gravity;
    var t = 0.0;
    while (t < maxT) {
      final s = jsHypot(vx, vy);
      vx -= k * s * vx * dt;
      vy -= (g + k * s * vy) * dt;
      x += vx * dt;
      y += vy * dt;
      t += dt;
      if (visit(x, y, vx, vy, t)) break;
    }
    return FlyState(x, y, vx, vy, t);
  }

  /// Угол возвышения и время полёта от дула до x цели или null (не достаёт); см. `Game.solveShot`.
  ShotSolution? solveShot(Vec pivot, double L, int dir, Vec target, double v,
      [bool high = false, double k = 0]) {
    if (k == 0) {
      final th = solveFromMuzzle(pivot, L, dir, target, v, high);
      if (th == null) return null;
      final mx = pivot.x + dir * math.cos(th) * L;
      return ShotSolution(th, dir * (target.x - mx) / (v * math.cos(th)));
    }
    final seabed = cfg.water.seabedY;
    // Полёт из дула под углом th: (h, t) или null (упало ниже дна или кончилось время до x цели)
    _Err? err(double th) {
      final c = math.cos(th), sn = math.sin(th);
      final x0 = pivot.x + dir * c * L, y0 = pivot.y + sn * L;
      if (dir * (x0 - target.x) >= 0) return _Err(y0 - target.y, 0);
      var px = x0, py = y0, pt = 0.0;
      _Err? res;
      flyArc(x0, y0, dir * c * v, sn * v, k, (x, y, vx, vy, t) {
        if (dir * (x - target.x) >= 0) {
          final f = (target.x - px) / (x - px);
          res = _Err(py + (y - py) * f - target.y, pt + (t - pt) * f);
          return true;
        }
        if (y < seabed) return true;
        px = x;
        py = y;
        pt = t;
        return false;
      });
      return res;
    }

    const th0 = -0.5, step = 0.05, n = 40;
    final nodes = <_Err?>[];
    var im = -1;
    for (var i = 0; i <= n; i++) {
      final r = err(th0 + i * step);
      nodes.add(r);
      if (r != null && (im < 0 || r.h > nodes[im]!.h)) im = i;
    }
    if (im < 0 || nodes[im]!.h < 0) return null;
    bool neg(_Err? r) => r == null || r.h < 0;
    // Ближайший к θm узел своей ветви с h < 0; пара (a — h < 0, b — h ≥ 0)
    var a = -1, b = -1;
    if (!high) {
      for (var i = im - 1; i >= 0; i--) {
        if (neg(nodes[i])) {
          a = i;
          b = i + 1;
          break;
        }
      }
    } else {
      for (var i = im + 1; i <= n; i++) {
        if (neg(nodes[i])) {
          a = i;
          b = i - 1;
          break;
        }
      }
    }
    if (a < 0) return null;
    var ta = th0 + a * step, tb = th0 + b * step;
    var rb = nodes[b];
    for (var it = 0; it < 12; it++) {
      final tm = (ta + tb) / 2, r = err(tm);
      if (neg(r)) {
        ta = tm;
      } else {
        tb = tm;
        rb = r;
      }
    }
    // Последняя точка с h ≥ 0 — ближе всего к корню сверху; уточняем серединой отрезка
    final tm = (ta + tb) / 2, r = err(tm);
    return r != null ? ShotSolution(tm, r.t) : ShotSolution(tb, rb!.t);
  }

  /// Угол возвышения из дула (на расстоянии L от оси) для попадания в цель; dir ±1.
  /// k > 0 — численно (`solveShot`), k = 0 — парабола, несколько итераций.
  double? solveFromMuzzle(Vec pivot, double L, int dir, Vec target, double v,
      [bool high = false, double k = 0]) {
    if (k > 0) return solveShot(pivot, L, dir, target, v, high, k)?.th;
    var th = solveAngle(dir * (target.x - pivot.x), target.y - pivot.y, v, high);
    for (var i = 0; i < 4 && th != null; i++) {
      final mx = pivot.x + dir * math.cos(th) * L, my = pivot.y + math.sin(th) * L;
      th = solveAngle(dir * (target.x - mx), target.y - my, v, high);
    }
    return th;
  }

  double? solveAngle(double dx, double dy, double v, [bool high = false]) {
    final g = cfg.world.gravity;
    final v2 = v * v;
    final disc = v2 * v2 - g * (g * dx * dx + 2 * dy * v2);
    if (disc < 0) return null;
    return math.atan2(v2 + (high ? 1 : -1) * math.sqrt(disc), g * dx);
  }

  /// Дуга из дула (угол th, скорость v, dir ±1) проходит над рельефом до цели на clear м;
  /// k = 0 — парабола (точки через 0,25 м), k > 0 — точки шагов `flyArc`.
  bool arcClears(Vec pivot, double L, int dir, double th, double v, Vec target,
      [double clear = 0.3, double k = 0]) {
    final g = cfg.world.gravity, c = math.cos(th), t = math.tan(th);
    final x0 = pivot.x + dir * c * L, y0 = pivot.y + math.sin(th) * L;
    final span = dir * (target.x - x0);
    if (k > 0) {
      var ok = false;
      flyArc(x0, y0, dir * c * v, math.sin(th) * v, k, (x, y, vx, vy, t) {
        if (dir * (x - x0) >= span - 0.5) {
          ok = true;
          return true;
        }
        return y < terrain.groundY(x) + clear;
      });
      return ok;
    }
    for (var d = 0.25; d < span - 0.5; d += 0.25) {
      final y = y0 + t * d - g * d * d / (2 * v * v * c * c);
      if (y < terrain.groundY(x0 + dir * d) + clear) return false;
    }
    return true;
  }

  /// Все годные дуги на цель: заряды 1…maxPowder, оба корня; угол в (minTh, maxTh), дуга над рельефом.
  /// [speed] — скорость ядра на заряде p.
  List<AimOption> aimOptions(Vec pivot, double L, int dir, Vec target,
      double Function(int p) speed, double minTh, double maxTh,
      [double k = 0]) {
    final out = <AimOption>[];
    for (var p = 1; p <= maxPowder; p++) {
      final v = speed(p);
      for (final high in const [false, true]) {
        final sol = solveShot(pivot, L, dir, target, v, high, k);
        if (sol == null) continue;
        final th = sol.th;
        if (th <= minTh || th >= maxTh) continue;
        if (out.any((o) => o.powder == p && (o.th - th).abs() < 0.01)) continue; // корни совпали
        if (arcClears(pivot, L, dir, th, v, target, 0.3, k)) out.add(AimOption(p, th, high, sol.t));
      }
    }
    return out;
  }
}
