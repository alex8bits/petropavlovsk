import 'dart:math' show Random;

import 'package:core/core.dart';
import 'package:forge2d/forge2d.dart' as f2d;
import 'package:forge2d/forge2d.dart' show Body, BodyDef, BodyType, Vector2;
import 'package:test/test.dart';

const double _area = 7.05414705882353;

const hold = [
  Pt(-2.25529411764706, -0.585),
  Pt(2.25529411764706, -0.585),
  Pt(2.97, 0.765),
  Pt(-2.97, 0.765),
];

/// Три кирпича буквой «Г» на статической земле.
({Physics p, List<Brick> bricks}) _scene() {
  final p = Physics(basePhysicsConfig);
  p.create();
  final ground = p.world.createBody(BodyDef(type: BodyType.static));
  final bricks = p.buildBricks(
    rects: const [
      BrickRect(0.4, 0.2, 0.8, 0.4),
      BrickRect(0.4, 0.6, 0.8, 0.4),
      BrickRect(1.2, 0.2, 0.8, 0.4),
    ],
    material: basePhysicsConfig.brick.stone,
    anchorBody: ground,
    onBase: (r) => r.y - r.h / 2 == 0,
  );
  return (p: p, bricks: bricks);
}

void main() {
  test('waterY совпадает с js/physics.js', () {
    final p = Physics(basePhysicsConfig);
    expect(p.waterY(0, 0), closeTo(2.6, 1e-9));
    expect(p.waterY(10, 0), closeTo(2.34064451213134, 1e-9));
    expect(p.waterY(25.5, 3.7), closeTo(2.36898059432903, 1e-9));
    expect(p.waterY(40, 12.25), closeTo(2.47237171142083, 1e-9));
    expect(p.waterY(-3, 100), closeTo(2.92934825457602, 1e-9));
  });

  test('геометрия трюма', () {
    expect(Physics.polyArea(hold), closeTo(_area, 1e-9));
    final c = Physics.polyCentroid(hold);
    expect(c.x, closeTo(0, 1e-9));
    expect(c.y, closeTo(0.120775075987842, 1e-9));

    final clip = Physics.clipBelow(hold, 0);
    const exp = [
      [-2.25529411764706, -0.585],
      [2.25529411764706, -0.585],
      [2.565, 0.0],
      [-2.565, 0.0],
    ];
    expect(clip.length, 4);
    for (var i = 0; i < 4; i++) {
      expect(clip[i].x, closeTo(exp[i][0], 1e-9));
      expect(clip[i].y, closeTo(exp[i][1], 1e-9));
    }

    final w = Physics.fillVessel(hold, 0.3 * _area)!;
    expect(w.length, 4);
    expect(w[2].y, closeTo(-0.139160213470459, 1e-6));
    expect(w[3].y, closeTo(-0.139160213470459, 1e-6));
    expect(w[2].x.abs(), closeTo(2.49132694580976, 1e-6));
    expect(w[3].x.abs(), closeTo(2.49132694580976, 1e-6));
    expect(Physics.polyArea(w), closeTo(2.11623252166821, 1e-6));
    final wc = Physics.polyCentroid(w);
    expect(wc.x, closeTo(0, 1e-6));
    expect(wc.y, closeTo(-0.358385098422468, 1e-6));
  });

  test('наклонённый трюм', () {
    const tilt = [
      Pt(27.9058831706073, 1.72860327886389),
      Pt(32.3265599464229, 2.62471882506185),
      Pt(32.7588156981303, 4.08979884450988),
      Pt(26.9372202257533, 2.90970301958722),
    ];
    final w = Physics.fillVessel(tilt, 0.5 * _area)!;
    final tops = w.where((v) => (v.y - 2.85504499350129).abs() < 1e-6);
    expect(tops.length, 2);
    final c = Physics.polyCentroid(w);
    expect(c.x, closeTo(29.3359128437737, 1e-6));
    expect(c.y, closeTo(2.46914539000554, 1e-6));
  });

  test('fillVessel: пусто и полно', () {
    expect(Physics.fillVessel(hold, 0), isNull);
    expect(identical(Physics.fillVessel(hold, 100), hold), isTrue);
  });

  test('create выставляет итерации решателя', () {
    Physics(basePhysicsConfig).create();
    expect(f2d.velocityIterations, 8);
    expect(f2d.positionIterations, 3);
  });

  test('buildBricks: сварки по касанию и с основанием', () {
    final s = _scene();
    expect(s.bricks.length, 3);
    expect(s.p.world.joints.length, 4);
    expect(s.p.jointData.length, 4);
    expect(s.bricks[0].joints.length, 3); // с 1, с 2, с основанием
    expect(s.bricks[1].joints.length, 1);
    expect(s.bricks[2].joints.length, 2);
  });

  test('checkJointStress и breakJoint', () {
    final s = _scene();
    for (var i = 0; i < 60; i++) {
      s.p.world.stepDt(1 / 60);
      expect(s.p.checkJointStress(60), 0);
    }
    final Body b0 = s.bricks[0].body;
    expect(b0.position.y, closeTo(0.2, 0.05));
    final j = s.bricks[1].joints.first;
    s.p.breakJoint(j);
    expect(s.p.jointData.length, 3);
    expect(s.p.world.joints.length, 3);
    s.p.breakJoint(j);
    expect(s.p.jointData.length, 3);
    s.p.breakAllJoints(s.bricks[0]);
    expect(s.p.world.joints.length, 1);
  });

  test('плавучесть: кирпич на воде получает силу вверх', () {
    final p = Physics(basePhysicsConfig)..create();
    final body = p.world.createBody(
      BodyDef(type: BodyType.dynamic, position: Vector2(0, 2.6)),
    );
    body.createFixture(
      f2d.FixtureDef(f2d.PolygonShape()..setAsBoxXY(0.4, 0.2), density: 1),
    );
    expect(p.applyBuoyancySimple(body, 0.32, 0.2), isTrue);
    final sub = p.applyBuoyancyPoints(body, const [BuoyPoint(0, 0, 0.3)], 0.4);
    expect(sub, greaterThan(0));
  });

  test('buildBricks: shade с fx в [0,85; 1,15], без fx — 1', () {
    List<Brick> build(Random? fx) {
      final p = Physics(basePhysicsConfig)..create();
      final ground = p.world.createBody(BodyDef(type: BodyType.static));
      return p.buildBricks(
        rects: const [
          BrickRect(0.4, 0.2, 0.8, 0.4),
          BrickRect(0.4, 0.6, 0.8, 0.4),
          BrickRect(1.2, 0.2, 0.8, 0.4),
        ],
        material: basePhysicsConfig.brick.stone,
        anchorBody: ground,
        fx: fx,
      );
    }

    for (final b in build(Random(3))) {
      expect(b.shade, inInclusiveRange(0.85, 1.15));
    }
    expect(build(null).every((b) => b.shade == 1), isTrue);
  });
}
