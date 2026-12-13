import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

double _d(Object? v) => (v! as num).toDouble();
List<Object?> _l(Object? v) => v! as List<Object?>;
Map<String, Object?> _m(Object? v) => (v! as Map).cast<String, Object?>();

const _refPath = 'test/reference/entities.json';
final _hasRef = File(_refPath).existsSync();

Entities _entities(GameConfig cfg, {int seed = 1}) {
  final ph = Physics(physicsConfigOf(cfg))..create();
  return Entities(
    cfg: cfg,
    physics: ph,
    terrain: Terrain(cfg),
    rng: Random(seed),
    fx: Random(seed + 100),
  );
}

void _near(num actual, Object? expected, double tol, String what) {
  expect(actual.toDouble(), closeTo(_d(expected), tol), reason: what);
}

void _nearRel(double actual, Object? expected, double rel, String what) {
  final e = _d(expected);
  expect(
    (actual - e).abs() / (e.abs() < 1e-9 ? 1 : e.abs()),
    lessThan(rel),
    reason: '$what: $actual vs $e',
  );
}

/// centerTol для кораблей уровня шире: у корабля с пушкой игрока центр пересчитывает
/// `createFixture` (в forge2d вектора float32, в planck float64).
void _checkShip(
  Ship s,
  Map<String, Object?> e,
  String id, {
  double centerTol = 1e-4,
}) {
  expect(s.type, e['type'], reason: id);
  expect(s.facing, e['facing'], reason: id);
  _near(s.hull.mass, e['mass'], 1e-4, '$id mass');
  final lc = _m(e['localCenter']);
  _near(s.hull.getLocalCenter().x, lc['x'], centerTol, '$id center.x');
  _near(s.hull.getLocalCenter().y, lc['y'], centerTol, '$id center.y');
  _nearRel(s.hull.getInertia(), e['inertia'], 1e-2, '$id inertia');
  expect(s.points.length, e['pointCount'], reason: id);
  _near(s.cellH, e['cellH'], 1e-6, '$id cellH');
  _near(s.holdArea, e['holdArea'], 1e-6, '$id holdArea');
  final hold = _l(e['hold']);
  expect(s.hold.length, hold.length, reason: id);
  for (var i = 0; i < hold.length; i++) {
    _near(s.hold[i].x, _m(hold[i])['x'], 1e-6, '$id hold[$i].x');
    _near(s.hold[i].y, _m(hold[i])['y'], 1e-6, '$id hold[$i].y');
  }
  _near(s.halfWidthAt(s.hh), e['halfWidthTop'], 1e-6, '$id halfWidthTop');
  _near(s.hh, e['hh'], 1e-6, '$id hh');

  final bricks = _m(e['bricks']);
  expect(s.bricks.length, bricks['total'], reason: '$id bricks');
  _near(
    s.bricks.fold<double>(0, (a, b) => a + b.body.mass),
    bricks['mass'],
    1e-5,
    '$id bricks mass',
  );
  final joints = <Object>{for (final b in s.bricks) ...b.joints};
  expect(joints.length, bricks['joints'], reason: '$id joints');
  final byTag = _m(bricks['byTag']);
  final tags = <String, int>{};
  final tagMass = <String, double>{};
  for (final b in s.bricks) {
    final t = b.tag ?? 'none';
    tags[t] = (tags[t] ?? 0) + 1;
    tagMass[t] = (tagMass[t] ?? 0) + b.body.mass;
  }
  expect(tags.keys.toSet(), byTag.keys.toSet(), reason: '$id tags');
  for (final t in byTag.keys) {
    expect(tags[t], _m(byTag[t])['count'], reason: '$id tag $t');
    _near(tagMass[t]!, _m(byTag[t])['mass'], 1e-5, '$id tag $t mass');
  }

  final masts = _l(e['masts']);
  expect(s.masts.length, masts.length, reason: id);
  for (var i = 0; i < masts.length; i++) {
    _near(s.masts[i].h, _m(masts[i])['h'], 1e-9, '$id mast h');
    expect(
      s.masts[i].sections.length,
      _m(masts[i])['sections'],
      reason: '$id mast sections',
    );
    expect(s.masts[i].lostFrom, 3);
    expect(
      s.masts[i].sections.every((b) => identical(b.mast, s.masts[i])),
      isTrue,
    );
  }
  expect(
    s.flagMast == null ? -1 : s.masts.indexOf(s.flagMast!),
    e['flagMast'],
    reason: id,
  );

  final guns = _l(e['cannons']);
  expect(s.cannons.length, guns.length, reason: id);
  for (var i = 0; i < guns.length; i++) {
    final g = _m(guns[i]), loc = _m(g['local']);
    _near(s.cannons[i].local.x, loc['x'], 1e-6, '$id gun.x');
    _near(s.cannons[i].local.y, loc['y'], 1e-6, '$id gun.y');
    _near(s.cannons[i].barrelRel, g['barrelRel'], 1e-9, '$id barrelRel');
  }
  final w = e['wheel'];
  if (w == null) {
    expect(s.wheel, isNull, reason: id);
  } else {
    final wm = _m(w), loc = _m(wm['local']);
    _near(s.wheel!.local.x, loc['x'], 1e-6, '$id wheel.x');
    _near(s.wheel!.local.y, loc['y'], 1e-6, '$id wheel.y');
    _near(s.wheel!.r, wm['r'], 1e-6, '$id wheel.r');
  }
  expect(s.menMax, e['menMax'], reason: id);
  _near(s.maxHp, e['maxHp'], 1e-9, '$id maxHp');
}

void main() {
  final data = loadGameData();
  final skip = _hasRef ? null : 'нет entities.json (таск 1)';
  final ref = _hasRef
      ? _m(jsonDecode(File(_refPath).readAsStringSync()))
      : <String, Object?>{};

  group('эталон веба (entities.json)', () {
    test('уровни: берег, крепость, вал, пушки', () {
      for (final lv in _l(ref['levels'])) {
        final e = _m(lv);
        final id = e['id']! as String;
        final cfg = buildConfig(data, data.levels.get(id)!, freshProfileMap());
        final en = _entities(cfg);
        final ground = en.createGround();
        expect(cfg.scene, e['scene'], reason: id);
        expect(ground.body.userData, same(ground));

        final gp = _l(e['groundPoints']);
        final pts = en.groundPoints();
        expect(pts.length, gp.length, reason: id);
        for (var i = 0; i < gp.length; i++) {
          _near(pts[i].x, _m(gp[i])['x'], 1e-6, '$id ground[$i].x');
          _near(pts[i].y, _m(gp[i])['y'], 1e-6, '$id ground[$i].y');
        }

        List<Brick> fortress = [];
        Rampart? rampart;
        PlayerCannon cannon;
        final fortGuns = <FortGun>[];
        final allies = <Ship>[];
        if (cfg.scene == 'harbour') {
          en.fortGunSpots = [];
          for (final a in cfg.allies) {
            allies.add(en.createShip(a.type, a.x, a.x, ShipOpts.fromAlly(a)));
          }
          final hostIdx = cfg.allies.indexWhere((a) => a.player == true);
          expect(hostIdx, isNot(-1));
          cannon = en.createPlayerCannon(allies[hostIdx]);
          final mounts = [
            for (var i = 0; i < allies.length; i++)
              if (cfg.allies[i].support == true) allies[i],
          ].take(cfg.fortGuns.count);
          for (final s in mounts) {
            fortGuns.add(en.createShipFortGun(s));
          }
        } else {
          fortress = en.createFortress(ground);
          rampart = en.createRampart();
          cannon = en.createPlayerCannon();
          for (final p in en.fortGunSpots) {
            fortGuns.add(en.createFortGun(p.x, p.y));
          }
        }

        final fort = _m(e['fortress']);
        expect(fortress.length, fort['bricks'], reason: '$id bricks');
        expect(
          en.physics.jointData.length,
          fort['jointsWithUserData'],
          reason: '$id joints',
        );
        _near(
          fortress.fold<double>(0, (a, b) => a + b.body.mass),
          fort['totalMass'],
          1e-4,
          '$id mass',
        );
        final home = _l(fort['home']);
        for (var i = 0; i < home.length; i++) {
          _near(fortress[i].home.x, _m(home[i])['x'], 1e-6, '$id home[$i].x');
          _near(fortress[i].home.y, _m(home[i])['y'], 1e-6, '$id home[$i].y');
        }

        final spots = _l(e['fortGunSpots']);
        expect(en.fortGunSpots.length, spots.length, reason: id);
        for (var i = 0; i < spots.length; i++) {
          _near(en.fortGunSpots[i].x, _m(spots[i])['x'], 1e-6, '$id spot.x');
          _near(en.fortGunSpots[i].y, _m(spots[i])['y'], 1e-6, '$id spot.y');
          expect(en.fortGunSpots[i].key, _m(spots[i])['key'], reason: id);
        }
        final fg = _l(e['fortGuns']);
        expect(fortGuns.length, fg.length, reason: id);
        for (var i = 0; i < fg.length; i++) {
          final g = _m(fg[i]),
              pos = _m(g['position']),
              pl = _m(g['pivotLocal']);
          _near(fortGuns[i].body.position.x, pos['x'], 1e-6, '$id fortGun.x');
          _near(fortGuns[i].body.position.y, pos['y'], 1e-6, '$id fortGun.y');
          _near(fortGuns[i].pivotLocal.x, pl['x'], 1e-9, '$id pivotLocal.x');
          _near(fortGuns[i].pivotLocal.y, pl['y'], 1e-9, '$id pivotLocal.y');
          expect(fortGuns[i].host?.name, g['host'], reason: id);
        }

        final r = e['rampart'];
        if (r == null) {
          expect(rampart, isNull, reason: id);
        } else {
          final rm = _m(r), rv = _l(rm['verts']);
          expect(rampart!.level, rm['level'], reason: id);
          expect(rampart.verts.length, rv.length, reason: id);
          for (var i = 0; i < rv.length; i++) {
            _near(rampart.verts[i].x, _m(rv[i])['x'], 1e-6, '$id rampart.x');
            _near(rampart.verts[i].y, _m(rv[i])['y'], 1e-6, '$id rampart.y');
          }
        }

        final c = _m(e['cannon']), pv = _m(c['pivot']);
        _near(cannon.pivot.x, pv['x'], 1e-6, '$id pivot.x');
        _near(cannon.pivot.y, pv['y'], 1e-6, '$id pivot.y');
        expect(cannon.angle, c['angle'], reason: id);
        expect(cannon.powder, c['powder'], reason: id);
        expect(cannon.host != null, c['host'], reason: id);

        final al = _l(e['allies']);
        expect(allies.length, al.length, reason: id);
        for (var i = 0; i < al.length; i++) {
          _checkShip(allies[i], _m(al[i]), '$id ally $i', centerTol: 1e-3);
        }
      }
    }, skip: skip);

    test('корабли всех типов', () {
      final cfg = buildConfig(
        data,
        data.levels.get('krasny-yar')!,
        freshProfileMap(),
      );
      final ships = _m(ref['ships']);
      expect(cfg.ships.types.keys.toSet(), ships.keys.toSet());
      for (final type in ships.keys) {
        final en = _entities(cfg);
        final facing = (type == 'aurora' || type == 'dvina') ? 1 : -1;
        final s = en.createShip(type, 30, 20, ShipOpts(facing: facing));
        _checkShip(s, _m(ships[type]), type);
      }
    }, skip: skip);

    test('ядра: масса, радиус, bullet, groupIndex', () {
      final cfg = buildConfig(
        data,
        data.levels.get('krasny-yar')!,
        freshProfileMap(),
      );
      final balls = _m(ref['balls']);
      expect(cfg.balls.keys.toSet(), balls.keys.toSet());
      for (final t in balls.keys) {
        final e = _m(balls[t]);
        final en = _entities(cfg);
        final shard = cfg.balls[t]!.shard == true;
        final b = en.createBall(
          t,
          'player',
          0,
          10,
          0,
          0,
          mass: shard ? 1 : null,
          born: 0,
        );
        final fix = b.body.fixtures.single;
        _near(b.body.mass, e['mass'], 1e-6, '$t mass');
        _near(cfg.balls[t]!.radius, e['radius'], 1e-12, '$t radius');
        expect(b.body.isBullet, e['bullet'], reason: t);
        expect(fix.filterData.groupIndex, e['filterGroupIndex'], reason: t);
      }
    }, skip: skip);
  });

  group('без эталона', () {
    test('createShipFortGun не пишет в physics.jointData', () {
      final cfg = buildConfig(
        data,
        data.levels.get('aurora-defence')!,
        freshProfileMap(),
      );
      final en = _entities(cfg);
      final ship = en.createShip(
        'aurora',
        20,
        20,
        ShipOpts.fromAlly(cfg.allies.first),
      );
      final before = en.physics.jointData.length;
      final worldBefore = en.physics.world.joints.length;
      final gun = en.createShipFortGun(ship);
      expect(en.physics.jointData.length, before);
      expect(en.physics.world.joints.length, worldBefore + 1);
      expect(identical(gun.host, ship), isTrue);
    });

    test('ShipOpts.fromFleet: Virago боя 2', () {
      final cfg = buildConfig(
        data,
        data.levels.get('steamer')!,
        freshProfileMap(),
      );
      final e = cfg.fleet.firstWhere((f) => f.name == 'Virago');
      final o = ShipOpts.fromFleet(e);
      final en = _entities(cfg);
      final s = en.createShip(e.type, 40, e.stopX, o);
      expect(s.flag, 'usa');
      expect(s.speedMul, 1.45);
      expect(s.maxHp, cfg.ships.types[e.type]!.hp * 1.4);
      expect(s.leaveAt, 75);
      expect(s.ally, isFalse);
      expect(s.facing, -1);
    });

    test('свои корабли: facing 1, ally, key', () {
      final cfg = buildConfig(
        data,
        data.levels.get('aurora-defence')!,
        freshProfileMap(),
      );
      final en = _entities(cfg);
      final a = cfg.allies.firstWhere((x) => x.key == true);
      final s = en.createShip(a.type, a.x, a.x, ShipOpts.fromAlly(a));
      expect(s.facing, 1);
      expect(s.mx, -1);
      expect(s.ally, isTrue);
      expect(s.key, isTrue);
    });

    test('createBall: осколок — квадрат, группа -7, born', () {
      final cfg = buildConfig(
        data,
        data.levels.get('krasny-yar')!,
        freshProfileMap(),
      );
      final en = _entities(cfg);
      final b = en.createBall(
        'shard',
        'player',
        0,
        10,
        5,
        0,
        mass: 0.2,
        born: 3.5,
      );
      expect(b.born, 3.5);
      expect(b.body.fixtures.single.filterData.groupIndex, -7);
      expect(b.body.mass, closeTo(0.2, 1e-6));
      expect(b.fuse, isFalse);
      final hot = en.createBall('hot', 'player', 0, 10, 0, 0, born: 0);
      expect(hot.heat, 1);
    });
  });
}
