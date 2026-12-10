part of 'game.dart';

/// Урон: кирпичи, ударная волна, пушки и колесо, бомба и осколки (`js/main.js`).
extension GameDamage on Game {
  // main.js: explode — взрыв там, где бомба сейчас: доля k = 1 − d/R урона cfg.blast всему, что в радиусе R, и осколки
  void explode(Ball ball) {
    final X = cfg.blast, R = X.radius, bp = ball.body.position, x = bp.x, y = bp.y;
    final mass = ball.body.mass;
    // Под водой (не в трюме): осколки медленнее (вода тормозит) и столб брызг
    final surf = physics.waterY(x), under = y < surf && insideHull(Vector2(x, y), ball) == null;
    ball.alive = false;
    ball.fuse = false;
    physics.world.destroyBody(ball.body);
    shards(ball, x, y, mass, under);
    double share(double d) => math.max(0.0, 1 - d / R);
    var hurt = false;
    for (final s in ships) {
      if (!s.alive || (s.ally && ball.owner == 'player')) continue;
      // Расстояние — до корпуса (в трюме — 0) или ближайшей доски корабля (мачты, декор)
      var d = distToBody(s.hull, x, y);
      for (final b in s.bricks) {
        if (b.alive && d > 0) d = math.min(d, distToBody(b.body, x, y));
      }
      final k = share(d);
      if (k <= 0) continue;
      hurt = true;
      s.hp -= X.hull * k;
      loseCrew(s, X.hull * k, 'blast');
      // Пушки и колесо: осколки по каждой в радиусе (список — до урона, как parts в JS)
      final guns = [for (final g in s.cannons) if (g.alive) g];
      final w = s.wheel;
      final wheel = (w != null && w.alive) ? w : null;
      double kgAt(double px, double py) => share(math.max(0.0, _hypot(px - x, py - y) - 0.3));
      for (final g in guns) {
        final p = entities.cannonWorld(s, g);
        final kg = kgAt(p.x, p.y);
        if (kg <= 0) continue;
        g.hp -= X.gun * kg;
        if (g.hp <= 0) destroyShipGun(g, x, y);
      }
      if (wheel != null) {
        final p = s.hull.worldPoint(Vector2(wheel.local.x, wheel.local.y));
        final kg = kgAt(p.x, p.y);
        if (kg > 0) {
          wheel.hp -= X.gun * kg;
          if (wheel.hp <= 0) breakWheel(wheel, x, y);
        }
      }
      if (s.hp <= 0) killShip(s);
    }
    if (hurt && ball.owner == 'player' && !ball.fromFort && !ball.scored) {
      ball.scored = true;
      hits++;
    }
    // Доски и кирпичи: урон, разрыв соединений, толчок от центра
    for (final br in allBricks()) {
      if (!br.alive || br.tag == 'mast') continue;
      final o = br.owner;
      if (ball.owner == 'player' && o is Ship && o.ally) continue;
      final p = br.body.position, d = _hypot(p.x - x, p.y - y), k = share(d);
      if (k <= 0) continue;
      for (final j in br.joints.toList()) {
        if (rng.nextDouble() < k * X.joints) physics.breakJoint(j);
      }
      final nx = d > 0.01 ? (p.x - x) / d : 0.0, ny = d > 0.01 ? (p.y - y) / d : 1.0;
      br.body.applyLinearImpulse(
        Vector2(nx * X.impulse * k, (ny + 0.3) * X.impulse * k),
        point: p.clone(),
      );
      damageBrick(br, X.brick * k);
    }
    if (under) {
      particles.waterBlast(x, surf, surf - y);
      events.sound('blast', x: x, power: 0.7);
      events.sound('splash', x: x, power: 1);
    } else {
      events.sound('blast', x: x, power: 1);
      particles.blast(x, y);
    }
  }

  // main.js: shards — осколки: по одному на каждый угол cfg.blast.shardAngles вправо и столько же влево,
  // квадратики массой shardMass × массы бомбы. Это ядра типа shard — бьют всё, во что попадут, как обычные
  // (в точность игрока не идут)
  void shards(Ball bomb, double x, double y, double mass, bool under) {
    final X = cfg.blast, B = cfg.balls['shard']!, v = X.shardSpeed * (under ? X.shardSpeedWater : 1);
    final burst = Burst(); // общий для осколков одного взрыва (пробоина — один бросок на корабль)
    for (final side in const [1, -1]) {
      for (final deg in X.shardAngles) {
        final a = deg * math.pi / 180, dx = side * math.cos(a), dy = math.sin(a);
        final off = bomb.B.radius + B.radius;
        final s = entities.createBall('shard', bomb.owner, x + dx * off, y + dy * off, dx * v, dy * v,
            mass: mass * X.shardMass, born: time);
        s.fromFort = bomb.fromFort;
        s.burst = burst;
        if (under) {
          // уже в воде: без всплеска на вылете, бьёт слабее
          s.inWater = s.wasWet = true;
          s.hits = 2;
        }
        balls.add(s);
      }
    }
  }

  // main.js: fuseVisible — видна ли горящая трубка: подожжена ударом или ещё не бывала в воде; под водой искры не видно
  bool fuseVisible(Ball b) => b.fuse && !b.inWater && (b.fuseTimer != null || !b.wasWet);

  // main.js: distToBody — расстояние от точки до фигур тела (по их AABB), 0 — внутри
  double distToBody(Body body, double x, double y) {
    var best = double.infinity;
    for (final f in body.fixtures) {
      if (f.isSensor) continue;
      final a = f.getAABB(0);
      final dx = math.max(math.max(a.lowerBound.x - x, 0.0), x - a.upperBound.x);
      final dy = math.max(math.max(a.lowerBound.y - y, 0.0), y - a.upperBound.y);
      best = math.min(best, _hypot(dx, dy));
    }
    return best;
  }

  // main.js: `target.material.color` — у Brick нет цвета: камень у кладки, дерево у досок
  List<double> brickColor(Brick b) =>
      identical(b.material, physics.cfg.brick.stone) ? cfg.brick.stone.color : cfg.brick.wood.color;

  // main.js: impactSound — звук удара: по материалу цели, громкость — от энергии (≈ 400 Дж — полный заряд чугунным)
  void impactSound(Object target, double x, double energy) {
    final power = math.sqrt(energy / 400);
    if (power < 0.15) return; // ядро катается по трюму или палубе — не стучим
    final name = target is Brick
        ? (target.owner == 'fortress' ? 'stone' : 'wood')
        : target is Ship || target is Wheel
            ? 'wood'
            : target is ShipGun || target is PlayerCannon || target is FortGun
                ? 'metal'
                : target is ShoreGround || target is Rampart
                    ? 'earth'
                    : null;
    if (name != null) events.sound(name, x: x, power: power);
  }

  // main.js: destroyFortGun — пушка крепости разбита
  void destroyFortGun(FortGun gun) {
    if (!gun.alive) return;
    gun.alive = false;
    final p = gun.body.position;
    particles.debris(p.x, p.y, [60, 60, 60], 16);
    particles.debris(p.x, p.y, [107, 74, 43], 8);
    particles.smoke(p.x, p.y, 0, 1, 10);
    physics.world.destroyBody(gun.body);
  }

  // main.js: destroyShipGun — пушка корабля выведена из строя и уходит в ремонт
  void destroyShipGun(ShipGun gun, double x, double y) {
    gun.alive = false;
    gun.aimPending = null;
    gun.fixture.setSensor(true); // больше не мешает ядрам; масса корпуса не меняется
    // Команда чинит пушку: время ремонта = время перезарядки × repairMultiplier
    gun.repairTotal = gunReloadTime(gun.ship.T) * cfg.ships.repairMultiplier;
    gun.repair = gun.repairTotal;
    particles.debris(x, y, [60, 60, 60], 14);
    particles.smoke(x, y, 0, 1, 6);
  }

  // main.js: breakWheel — колесо разбито навсегда: больше не ловит ядра, пароход теряет треть хода
  void breakWheel(Wheel wheel, double x, double y) {
    wheel.alive = false;
    wheel.fixture.setSensor(true);
    events.sound('crash', x: x, power: 0.9);
    particles.debris(x, y, cfg.brick.wood.color, 16);
    particles.smoke(x, y, 0, 1, 10);
  }

  // main.js: gunReloadTime — время перезарядки корабельной пушки — середина интервала fireDelay
  double gunReloadTime(ShipTypeConfig T) => (T.fireDelay[0] + T.fireDelay[1]) / 2;

  // main.js: damageBrick
  void damageBrick(Brick brick, double dmg) {
    brick.hp -= dmg;
    if (brick.hp <= 0) destroyBrick(brick);
  }

  // main.js: destroyBrick
  void destroyBrick(Brick brick) {
    if (!brick.alive) return;
    brick.alive = false;
    final p = brick.body.position;
    particles.debris(p.x, p.y, brickColor(brick), 12);
    for (final j in brick.joints.toList()) {
      physics.breakJoint(j);
    }
    physics.world.destroyBody(brick.body);
  }

  // main.js: shockwave — удар расшатывает кладку вокруг: рвутся соединения в радиусе, зависящем от энергии
  void shockwave(double x, double y, double energy) {
    final W = cfg.brick.shockwave;
    final radius = math.min(W.maxRadius, math.sqrt(energy) * W.radiusPerSqrtJ);
    if (radius < 0.3) return;
    final all = allBricks();
    for (final br in all) {
      if (!br.alive) continue;
      if (br.tag == 'mast') continue; // мачту ломает только прямое попадание
      final p = br.body.position;
      final d = _hypot(p.x - x, p.y - y);
      if (d > radius) continue;
      final chance = 1 - d / radius;
      for (final j in br.joints.toList()) {
        if (rng.nextDouble() < chance * W.breakChance) physics.breakJoint(j);
      }
      // Небольшой урон соседям
      if (d > 0.3) damageBrick(br, energy * cfg.brick.damagePerJoule * 0.15 * chance);
    }
  }
}
