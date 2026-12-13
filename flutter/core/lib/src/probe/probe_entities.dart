/// Фабрики пробы физики (этап 0): берег, крепость, фрегат, ядро.
/// Формулы и порядок создания — 1:1 с `js/entities.js`; на этапе 2 заменяется полноценным `Entities`.
library;

import 'package:forge2d/forge2d.dart';

import '../physics/bricks.dart';
import '../physics/physics.dart';
import 'probe_config.dart';

class Ground {
  final String kind = 'ground';
  final Body body;
  Ground(this.body);
}

class ProbeShipGun {
  final String kind = 'shipGun';
  final ProbeShip ship;
  bool alive = true;
  double hp, maxHp;
  final Pt local;
  late Fixture fixture;
  ProbeShipGun(this.ship, this.local, this.hp, this.maxHp);
}

class ProbeMast {
  final double h;
  final List<Brick?> sections = [null, null, null];
  int lostFrom = 3;
  ProbeMast(this.h);
}

class ProbeShip {
  final String kind = 'hull';
  final Body hull;
  final List<BuoyPoint> points;
  final double cellH, hh;
  final List<Pt> hold;
  final double holdArea;
  double water = 0;
  List<Brick> bricks = [];
  List<ProbeMast> masts = [];
  final List<ProbeShipGun> cannons = [];
  final int facing;
  double targetV = 0;
  bool alive = true;
  double hp, maxHp;
  ProbeShip({
    required this.hull,
    required this.points,
    required this.cellH,
    required this.hh,
    required this.hold,
    required this.holdArea,
    required this.facing,
    required this.hp,
    required this.maxHp,
  });
}

class ProbeBall {
  final String kind = 'ball';
  final Body body;
  final BallType type;
  final String typeKey;
  int hits = 0;
  double age = 0;
  bool alive = true;
  bool inWater = false;
  double drag;

  /// Лежит в трюме: без плавучести и сопротивления (только для S3b).
  bool held = false;
  ProbeBall(this.body, this.type, this.typeKey, this.drag);
}

class ProbeEntities {
  ProbeEntities(this.physics, this.cfg);

  final Physics physics;
  final ProbeConfig cfg;

  // ---------- Берег и дно ----------
  List<Pt> groundPoints(ShoreConfig s) {
    final seabed = cfg.physics.water.seabedY;
    return [
      Pt(-3, s.topY),
      Pt(s.edgeX, s.topY),
      Pt(s.slopeEndX, seabed),
      Pt(90, seabed),
    ];
  }

  double groundY(double x, ShoreConfig s) {
    final pts = groundPoints(s);
    if (x <= pts[0].x) return pts[0].y;
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (x <= b.x) {
        return b.x > a.x ? a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) : b.y;
      }
    }
    return pts.last.y;
  }

  Ground createGround(ShoreConfig s) {
    final body = physics.world.createBody(BodyDef(type: BodyType.static));
    final pts = groundPoints(s);
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (b.x > a.x) {
        body.createFixture(
          FixtureDef(
            PolygonShape()
              ..set([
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
    final ground = Ground(body);
    body.userData = ground;
    return ground;
  }

  // ---------- Крепость ----------
  List<Brick> createFortress(Ground ground, FortressLayout f, ShoreConfig s) {
    final m = cfg.physics.brick.stone;
    final top = s.topY;
    final rects = <BrickRect>[];
    final x0 = f.x0;
    void addRow(int row, double xFrom, int cols, bool offset) {
      final y = top + m.h / 2 + row * m.h;
      if (offset) {
        rects.add(BrickRect(xFrom + m.w / 4, y, m.w / 2, m.h));
        for (int c = 0; c < cols - 1; c++) {
          rects.add(BrickRect(xFrom + m.w / 2 + c * m.w + m.w / 2, y, m.w, m.h));
        }
        rects.add(BrickRect(xFrom + cols * m.w - m.w / 4, y, m.w / 2, m.h));
      } else {
        for (int c = 0; c < cols; c++) {
          rects.add(BrickRect(xFrom + c * m.w + m.w / 2, y, m.w, m.h));
        }
      }
    }

    // Основная стена с перевязкой
    for (int r = 0; r < f.wallRows; r++) {
      addRow(r, x0, f.wallCols, r % 2 == 1);
    }
    // Зубцы стены (на чётных столбцах начиная со второго)
    for (int c = 2; c < f.wallCols; c += 2) {
      rects.add(
        BrickRect(
          x0 + c * m.w + m.w / 2,
          top + m.h / 2 + f.wallRows * m.h,
          m.w,
          m.h,
        ),
      );
    }
    // Башня слева
    for (int r = 0; r < f.towerRows; r++) {
      addRow(f.wallRows + r, x0, f.towerCols, r % 2 == 1);
    }
    if (f.towerRows > 0) {
      // Зубцы башни
      final ty = top + m.h / 2 + (f.wallRows + f.towerRows) * m.h;
      rects.add(BrickRect(x0 + m.w / 4, ty, m.w / 2, m.h));
      rects.add(BrickRect(x0 + f.towerCols * m.w - m.w / 4, ty, m.w / 2, m.h));
    }

    return physics.buildBricks(
      rects: rects,
      material: m,
      anchorBody: ground.body,
      onBase: (r) => (r.y - r.h / 2 - top).abs() < 0.01,
      owner: 'fortress',
    );
  }

  // ---------- Корабль ----------
  ProbeShip createFrigate(double x, {int facing = -1}) {
    final T = cfg.frigate, s = T.scale;
    final mx = facing == 1 ? -1.0 : 1.0;
    final hw = 3.5 * s, bw = 2.6 * s, hh = 0.85 * s;
    final y = cfg.physics.water.level + 0.15;
    final hull = physics.world.createBody(
      BodyDef(
        type: BodyType.dynamic,
        position: Vector2(x, y),
        angularDamping: 0.3,
      ),
    );
    double w(double yy) => bw + (hw - bw) * ((yy + hh) / (2 * hh));
    final t = 0.2 * s, y1 = -hh + t;
    void hullFix(List<Vector2> v) => hull.createFixture(
      FixtureDef(
        PolygonShape()..set(v),
        density: T.hullDensity,
        friction: 0.6,
      ),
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

    final hold = <Pt>[
      Pt(-w(y1) + t, y1),
      Pt(w(y1) - t, y1),
      Pt(w(hh) - t, hh),
      Pt(-w(hh) + t, hh),
    ];
    final ship = ProbeShip(
      hull: hull,
      points: points,
      cellH: cellH,
      hh: hh,
      hold: hold,
      holdArea: Physics.polyArea(hold),
      facing: facing,
      hp: T.hp,
      maxHp: T.hp,
    );
    hull.userData = ship;

    // Пушки: у каждой свой фикстур на корпусе
    for (final cx in T.cannons) {
      final gun = ProbeShipGun(
        ship,
        Pt(cx * s * mx, hh + 0.32 * s),
        cfg.gunHp,
        cfg.gunHp,
      );
      gun.fixture = hull.createFixture(
        FixtureDef(
          PolygonShape()
            ..setAsBox(0.5 * s, 0.3 * s, Vector2(gun.local.x, hh + 0.28 * s), 0),
          density: 3,
          friction: 0.6,
          userData: gun,
        ),
      );
      ship.cannons.add(gun);
    }

    // Надстройка из досок
    final m = cfg.physics.brick.wood;
    final rects = <BrickRect>[];
    final bhS = m.h * s;
    final deck = hh + bhS / 2;
    // Мачты: три тонкие секции друг на друге, каждая приварена к нижней
    for (int mi = 0; mi < T.masts.length; mi++) {
      final M = T.masts[mi];
      double y0 = hh;
      int prev = -1;
      for (int j = 0; j < 3; j++) {
        final hj = M.h * s * cfg.mastSections[j];
        rects.add(
          BrickRect(
            M.x * s * mx,
            y0 + hj / 2,
            cfg.mastWidth[j] * s,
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
    // Декор: бушприт, кормовой фальшборт, шлюпка
    final decorRects = <String, List<double>>{
      'bowsprit': [-hw - 0.55 * s, hh + 0.06 * s, 1.3 * s, 0.12 * s],
      'taffrail': [hw - 0.12 * s, hh + 0.2 * s, 0.18 * s, 0.4 * s],
      'boat': [hw - 1.1 * s, hh + 0.14 * s, 0.9 * s, 0.28 * s],
    };
    for (final key in T.decor) {
      final d = decorRects[key]!;
      rects.add(BrickRect(d[0] * mx, d[1], d[2], d[3], tag: 'decor', decor: key));
    }
    // Фальшборт у носовой пушки
    if (T.cannons.isNotEmpty) {
      double minC = T.cannons.first;
      for (final c in T.cannons) {
        if (c < minC) minC = c;
      }
      rects.add(
        BrickRect((minC * s - 0.75 * s) * mx, deck, 0.3 * s, bhS, tag: 'bulwark'),
      );
    }

    ship.bricks = physics.buildBricks(
      rects: rects,
      material: m,
      frame: hull,
      anchorBody: hull,
      onBase: (r) => (r.y - r.h / 2 - hh).abs() < 0.01,
      owner: ship,
    );
    // Мачты: секции и сустав каждой вниз
    ship.masts = [for (final M in T.masts) ProbeMast(M.h)];
    for (int i = 0; i < rects.length; i++) {
      final r = rects[i];
      final b = ship.bricks[i];
      if (r.decor != null) b.decor = r.decor;
      if (r.tag != 'mast') continue;
      final mast = ship.masts[r.mastIndex!];
      b.mast = mast;
      b.section = r.section;
      mast.sections[r.section!] = b;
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

    // Балласт: смещаем центр масс корпуса вниз и уравновешиваем надстройку
    double bx = 0;
    for (final b in ship.bricks) {
      bx += b.body.mass * hull.localPoint(b.body.worldCenter).x;
    }
    // Масса — как у сплошного корпуса (тяжёлый киль и трюм с грузом)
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

  // ---------- Ядро ----------
  ProbeBall createBall(
    String typeKey,
    double x,
    double y,
    double vx,
    double vy,
  ) {
    final B = cfg.balls[typeKey]!;
    final body = physics.world.createBody(
      BodyDef(type: BodyType.dynamic, position: Vector2(x, y), bullet: true),
    );
    body.createFixture(
      FixtureDef(
        CircleShape(radius: B.radius),
        density: B.density,
        friction: 0.4,
        restitution: 0.25,
      ),
    );
    body.linearVelocity = Vector2(vx, vy);
    final ball = ProbeBall(body, B, typeKey, cfg.airDragPlayer * B.dragMul);
    body.userData = ball;
    return ball;
  }
}
