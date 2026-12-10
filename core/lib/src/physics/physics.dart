/// Физика: мир Forge2D, вода (волны и плавучесть), сборка конструкций из кирпичей.
/// Перенос `js/physics.js` 1:1.
library;

import 'dart:math' as math;

import 'package:forge2d/forge2d.dart';
import 'package:forge2d/forge2d.dart' as f2d;

import 'bricks.dart';
import 'physics_config.dart';

/// Сила к центру масс (planck `applyForceToCenter`): в forge2d такого метода нет;
/// `applyForce` без `point` берёт `worldCenter` (момента нет) и будит тело.
void applyForceToCenter(Body b, Vector2 f) => b.applyForce(f);

class Physics {
  Physics(this.cfg);

  final PhysicsConfig cfg;
  late World world;
  double time = 0;
  final Map<Joint, JointData> jointData = {};

  // Временные векторы, чтобы не создавать новые на каждую точку плавучести.
  final Vector2 _tmpLocal = Vector2.zero();
  final Vector2 _tmpForce = Vector2.zero();

  World create() {
    f2d.velocityIterations = 8;
    f2d.positionIterations = 3;
    world = World(Vector2(0, -cfg.gravity));
    time = 0;
    jointData.clear();
    return world;
  }

  // ---------- Вода ----------
  double waterY(double x, [double? t]) {
    t ??= time;
    double y = cfg.water.level;
    for (final w in cfg.water.waves) {
      final k = (math.pi * 2) / w.len;
      y += w.a * math.sin(k * x - k * w.speed * t);
    }
    return y;
  }

  /// Плавучесть по набору точек, привязанных к телу.
  /// points: локальная точка и площадь кусочка корпуса; cellH — высота кусочка.
  double applyBuoyancyPoints(
    Body body,
    List<BuoyPoint> points,
    double cellH, [
    double mul = 1,
  ]) {
    final g = cfg.gravity, rho = cfg.water.density;
    double submerged = 0;
    for (final p in points) {
      _tmpLocal.setValues(p.x, p.y);
      final wp = body.worldPoint(_tmpLocal);
      final surface = waterY(wp.x);
      final frac = math.min(1.0, math.max(0.0, (surface - wp.y) / cellH + 0.5));
      if (frac <= 0) continue;
      final area = p.a * frac;
      submerged += area;
      final v = body.linearVelocityFromWorldPoint(wp);
      final k = cfg.water.drag * area * rho;
      _tmpForce.setValues(
        -v.x * k * cfg.water.dragX / cfg.water.drag,
        rho * g * area * mul - v.y * k,
      );
      body.applyForce(_tmpForce, point: wp);
    }
    if (submerged > 0) {
      body.applyTorque(
        -body.angularVelocity * cfg.water.angularDrag * body.getInertia() * 2,
      );
    }
    return submerged;
  }

  /// Упрощённая плавучесть для мелких тел (кирпич, ядро): одна точка.
  bool applyBuoyancySimple(Body body, double area, double halfH) {
    final p = body.position;
    final surface = waterY(p.x);
    final frac = math.min(
      1.0,
      math.max(0.0, (surface - p.y) / (halfH * 2) + 0.5),
    );
    if (frac <= 0) return false;
    final a = area * frac, rho = cfg.water.density;
    final v = body.linearVelocity;
    body.applyForce(
      Vector2(
        -v.x * cfg.water.drag * 4 * a * rho,
        rho * cfg.gravity * a - v.y * cfg.water.drag * 4 * a * rho,
      ),
    );
    body.angularVelocity = body.angularVelocity * 0.97;
    return true;
  }

  // ---------- Геометрия многоугольников (для воды в трюме) ----------
  /// Часть выпуклого многоугольника ниже горизонтали y = L (Сазерленд–Ходжман).
  static List<Pt> clipBelow(List<Pt> poly, double L) {
    final out = <Pt>[];
    for (int i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final ain = a.y <= L, bin = b.y <= L;
      if (ain) out.add(a);
      if (ain != bin) {
        final t = (L - a.y) / (b.y - a.y);
        out.add(Pt(a.x + (b.x - a.x) * t, L));
      }
    }
    return out;
  }

  static double polyArea(List<Pt> poly) {
    double s = 0;
    for (int i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      s += a.x * b.y - b.x * a.y;
    }
    return s.abs() / 2;
  }

  static Pt polyCentroid(List<Pt> poly) {
    double cx = 0, cy = 0, s = 0;
    for (int i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final c = a.x * b.y - b.x * a.y;
      s += c;
      cx += (a.x + b.x) * c;
      cy += (a.y + b.y) * c;
    }
    if (s.abs() < 1e-9) return poly[0];
    return Pt(cx / (3 * s), cy / (3 * s));
  }

  /// Горизонтальный уровень жидкости объёмом area в сосуде poly (мировые координаты).
  /// Возвращает многоугольник воды или null.
  static List<Pt>? fillVessel(List<Pt> poly, double area) {
    if (area <= 1e-4) return null;
    double lo = double.infinity, hi = double.negativeInfinity;
    for (final v in poly) {
      lo = math.min(lo, v.y);
      hi = math.max(hi, v.y);
    }
    if (area >= polyArea(poly)) return poly;
    for (int i = 0; i < 18; i++) {
      final mid = (lo + hi) / 2;
      if (polyArea(clipBelow(poly, mid)) < area) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return clipBelow(poly, (lo + hi) / 2);
  }

  // ---------- Конструкции из кирпичей ----------
  /// rects — центры кирпичей. Если задан frame, координаты локальные
  /// относительно него, иначе — мировые. Касающиеся кирпичи свариваются ломкими
  /// соединениями; кирпичи, для которых onBase(rect) == true, привариваются
  /// к anchorBody. fx — генератор оттенка кирпичей (`shade`); без него shade = 1. r.weld — индексы в rects: эти доски свариваются с r явно.
  List<Brick> buildBricks({
    required List<BrickRect> rects,
    required BrickMaterial material,
    Body? frame,
    required Body anchorBody,
    bool Function(BrickRect r)? onBase,
    Object? owner,
    math.Random? fx,
  }) {
    final bricks = <Brick>[];
    final welded = <String>{};
    Vector2 toWorld(double x, double y) =>
        frame != null ? frame.worldPoint(Vector2(x, y)) : Vector2(x, y);
    final angle = frame?.angle ?? 0.0;

    for (final r in rects) {
      final body = world.createBody(
        BodyDef(
          type: BodyType.dynamic,
          position: toWorld(r.x, r.y),
          angle: angle,
        ),
      );
      body.createFixture(
        FixtureDef(
          PolygonShape()..setAsBoxXY(r.w / 2, r.h / 2),
          density: material.density,
          friction: material.friction,
          restitution: 0.05,
        ),
      );
      final brick = Brick(
        body: body,
        w: r.w,
        h: r.h,
        material: material,
        hp: material.hp,
        maxHp: material.hp,
        owner: owner,
        home: toWorld(r.x, r.y),
        tag: r.tag,
        localHome: frame != null ? Pt(r.x, r.y) : null,
      );
      if (fx != null) brick.shade = 0.85 + fx.nextDouble() * 0.3;
      body.userData = brick;
      bricks.add(brick);
    }

    void addWeld(Brick a, Body bBody, Brick? b, Vector2 anchor) {
      final def = WeldJointDef()..initialize(a.body, bBody, anchor);
      final j = WeldJoint(def);
      world.createJoint(j);
      jointData[j] = JointData(a, b);
      a.joints.add(j);
      b?.joints.add(j);
    }

    const eps = 0.02;
    for (int i = 0; i < rects.length; i++) {
      final A = rects[i];
      for (int k = i + 1; k < rects.length; k++) {
        final B = rects[k];
        final left = math.max(A.x - A.w / 2, B.x - B.w / 2);
        final right = math.min(A.x + A.w / 2, B.x + B.w / 2);
        final bot = math.max(A.y - A.h / 2, B.y - B.h / 2);
        final top = math.min(A.y + A.h / 2, B.y + B.h / 2);
        final ovX = right - left, ovY = top - bot;
        final touchV =
            ((A.y - B.y).abs() - (A.h + B.h) / 2).abs() < eps && ovX > 0.1;
        final touchH =
            ((A.x - B.x).abs() - (A.w + B.w) / 2).abs() < eps && ovY > 0.1;
        if (touchV || touchH) welded.add('$i:$k');
        if (touchV) {
          addWeld(
            bricks[i],
            bricks[k].body,
            bricks[k],
            toWorld(left + ovX / 2, (A.y + B.y) / 2),
          );
        } else if (touchH) {
          addWeld(
            bricks[i],
            bricks[k].body,
            bricks[k],
            toWorld((A.x + B.x) / 2, bot + ovY / 2),
          );
        }
      }
      if (onBase != null && onBase(A)) {
        addWeld(bricks[i], anchorBody, null, toWorld(A.x, A.y - A.h / 2));
      }
    }
    // Явная сварка: r.weld — индексы досок в rects, к которым приварить эту
    // (тонкие секции мачт не свариваются по касанию — перекрытие меньше 0,1 м).
    for (int i = 0; i < rects.length; i++) {
      final A = rects[i];
      final list = A.weld;
      if (list == null) continue;
      for (final k in list) {
        final key = '${math.min(i, k)}:${math.max(i, k)}';
        if (k == i || k < 0 || k >= rects.length || welded.contains(key)) {
          continue;
        }
        welded.add(key);
        final B = rects[k];
        // Точка сварки — на краю A, обращённом к B (по большей из разниц координат).
        final dx = B.x - A.x, dy = B.y - A.y;
        final Vector2 anchor;
        if (dy.abs() >= dx.abs()) {
          anchor = toWorld(A.x, A.y + _sign(dy) * A.h / 2);
        } else {
          anchor = toWorld(A.x + _sign(dx) * A.w / 2, A.y);
        }
        addWeld(bricks[i], bricks[k].body, bricks[k], anchor);
      }
    }
    return bricks;
  }

  static double _sign(double v) => v > 0 ? 1.0 : (v < 0 ? -1.0 : 0.0);

  void breakJoint(Joint j) {
    final d = jointData[j];
    if (d == null || d.broken) return;
    d.broken = true;
    d.a.joints.remove(j);
    d.b?.joints.remove(j);
    world.destroyJoint(j);
    jointData.remove(j);
  }

  void breakAllJoints(Brick brick) {
    for (final j in brick.joints.toList()) {
      breakJoint(j);
    }
  }

  /// Разрыв перегруженных соединений (например, когда кусок стены повис).
  int checkJointStress(double invDt) {
    final F = cfg.brick.jointBreakForce, T = cfg.brick.jointBreakTorque;
    final toBreak = <Joint>[];
    for (final j in world.joints) {
      final d = jointData[j];
      if (d == null) continue;
      final f = j.reactionForce(invDt).length;
      final t = j.reactionTorque(invDt).abs();
      final m = d.a.material;
      final scale = m.density * m.w * m.h; // крупные кирпичи держатся сильнее
      if (f > F * scale * 4 || t > T * scale * 4) toBreak.add(j);
    }
    for (final j in toBreak) {
      breakJoint(j);
    }
    return toBreak.length;
  }
}
