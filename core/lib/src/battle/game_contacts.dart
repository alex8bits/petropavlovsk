part of 'game.dart';

/// Точка контакта (`contact.getWorldManifold(null)` в `js/main.js`): одна на все контакты — колбэки идут по очереди.
final WorldManifold _wm = WorldManifold();

/// Контакты и попадания (`js/main.js`, раздел «Попадания»). Мир в колбэках не меняется:
/// удары копятся в `impacts` и применяются в `processImpacts` после шага мира.
extension GameContacts on Game {
  // main.js: ballContact — разбор контакта: ядро и то, во что оно попало (фикстур пушки корабля или тело)
  ({Ball ball, Fixture fix, Body body})? ballContact(Contact contact) {
    final fa = contact.fixtureA, fb = contact.fixtureB;
    final da = fa.body.userData, db = fb.body.userData;
    if (da is Ball) return (ball: da, fix: fb, body: fb.body);
    if (db is Ball) return (ball: db, fix: fa, body: fa.body);
    return null;
  }

  // main.js: shipOf — корабль, которому принадлежит тело (корпус или доска надстройки)
  Ship? shipOf(Object? ud) {
    if (ud == null) return null;
    if (ud is Ship) return ud;
    if (ud is Brick && ud.owner is Ship) return ud.owner as Ship;
    return null;
  }

  // main.js: `ud.ship` — корабль пушки или колеса (у прочих целей поля нет)
  Ship? _partShip(Object? ud) => ud is ShipGun ? ud.ship : (ud is Wheel ? ud.ship : null);

  // main.js: ownHit
  // Своё ядро не задевает своих: ядро корабля — сам корабль (иначе кормовая пушка бьёт по носовой),
  // ядро пушки крепости — кладку крепости и наши пушки (ствол торчит над зубцами)
  bool ownHit(Ball ball, Object? ud) {
    if (ud == null) return false;
    // Ядро игрока и пушек поддержки не задевает свои корабли и пушки на них (бой у ковша)
    if (ball.owner == 'player') {
      final sh = shipOf(ud);
      if (sh != null && sh.ally) return true;
      if (ud is FortGun && ud.host != null) return true;
    }
    if (ball.fromFort) {
      return (ud is Brick && ud.owner == 'fortress') || ud is FortGun || ud is PlayerCannon || ud is Rampart;
    }
    return ball.owner != 'player' && identical(shipOf(ud), ball.owner);
  }

  // main.js: passesThin
  // Тонкие цели (мачта, пушки): ядро задевает их лишь с вероятностью *HitChance. Решение принимается
  // один раз для пары «ядро — цель» и держится, пока ядро пролетает сквозь неё (у мачты — все три секции одной мачты).
  bool passesThin(Ball ball, Object? ud) {
    if (ud == null) return false;
    Object key;
    double chance;
    if (ud is Brick && ud.tag == 'mast') {
      key = ud.mast!;
      chance = cfg.ships.mastHitChance;
    } else if (ud is ShipGun) {
      key = ud;
      chance = cfg.ships.gunHitChance;
    } else if (ud is FortGun) {
      key = ud;
      chance = cfg.fortGuns.hitChance;
    } else if (ud is Wheel) {
      if (identical(ball.holdShip, ud.ship)) return true; // ядро в трюме своё колесо не задевает (круг колеса перекрывает трюм)
      key = ud;
      chance = cfg.ships.wheelHitChance;
    } else {
      return false;
    }
    var pass = ball.rolls[key];
    if (pass == null) {
      pass = rng.nextDouble() >= chance;
      ball.rolls[key] = pass;
    }
    return pass;
  }

  // main.js: onPreSolve — отключить контакт (свои, тонкие цели, корабли друг с другом).
  // Forge2D, как planck, включает контакт заново в начале каждого Contact.update — отключение действует один шаг.
  void onPreSolve(Contact contact) {
    final bc = ballContact(contact);
    if (bc == null) {
      // Корабли проходят друг мимо друга (в глубине сцены они на разных линиях): разные корабли не сталкиваются
      final sa = shipOf(contact.fixtureA.body.userData);
      final sb = shipOf(contact.fixtureB.body.userData);
      if (sa != null && sb != null && !identical(sa, sb)) contact.isEnabled = false;
      return;
    }
    final ud = bc.body.userData, target = bc.fix.userData ?? ud;
    if (ownHit(bc.ball, ud) || passesThin(bc.ball, target) || heldElsewhere(bc.ball, ud, target)) {
      contact.isEnabled = false;
    }
  }

  // main.js: heldElsewhere
  // Ядро лежит в трюме корабля — с другими кораблями (корпус, доски, пушки, колесо) не сталкивается:
  // они в глубине сцены на других линиях (как корабли друг с другом)
  bool heldElsewhere(Ball ball, Object? ud, Object? target) {
    final s = shipOf(ud) ?? _partShip(target) ?? _partShip(ud);
    if (wreckPass(ball, s)) return true; // погибший корабль — новые ядра его не задевают
    final h = ball.holdShip;
    if (h == null) return false;
    return s != null && !identical(s, h);
  }

  // main.js: onContact — ядро ударило во что-то: удар в очередь impacts (мир не меняется)
  void onContact(Contact contact) {
    final bc = ballContact(contact);
    if (bc == null || !bc.ball.alive || bc.fix.isSensor) return;
    final ball = bc.ball, fix = bc.fix, otherBody = bc.body;
    final other = fix.userData ?? otherBody.userData;
    if (ownHit(ball, otherBody.userData) || passesThin(ball, other) || heldElsewhere(ball, otherBody.userData, other)) {
      return;
    }

    final Vector2 pt;
    if (contact.manifold.pointCount > 0) {
      contact.getWorldManifold(_wm);
      pt = _wm.points[0].clone();
    } else {
      pt = ball.body.position.clone();
    }
    final vb = ball.body.linearVelocity;
    final vo = otherBody.linearVelocityFromWorldPoint(pt);
    final rel = _hypot(vb.x - vo.x, vb.y - vo.y);
    // Каждый следующий отскок наносит меньше урона
    final hitFactor = math.pow(0.5, ball.hits).toDouble();
    ball.hits++;
    // Бомба: удар поджигает трубку — взрыв через cfg.blast.delay (в step), даже если потом упадёт в воду.
    // Упавшая сперва в воду рвётся только от удара о корабль (о дно и берег под водой — нет)
    if (ball.fuse &&
        ball.fuseTimer == null &&
        (!ball.wasWet || (other != null && (shipOf(other) != null || _partShip(other) != null)))) {
      ball.fuseTimer = cfg.blast.delay;
    }
    if (rel < cfg.brick.minImpactSpeed || other == null) return;
    final energy = 0.5 * ball.body.mass * rel * rel * hitFactor;
    impacts.add((ball: ball, target: other, energy: energy, x: pt.x, y: pt.y));
  }

  // main.js: processImpacts — урон от ударов, накопленных за шаг (после world.step: тут мир менять можно)
  void processImpacts() {
    for (final imp in impacts) {
      final ball = imp.ball, target = imp.target, x = imp.x, y = imp.y;
      // Точность игрока: ядро его пушки задело корабль (считается один раз на ядро)
      if (ball.owner == 'player' &&
          !ball.fromFort &&
          !ball.scored &&
          ball.B.shard != true &&
          (target is ShipGun || target is Wheel || shipOf(target) != null)) {
        ball.scored = true;
        hits++;
      }
      // Вражеские ядра бьют по кладке сильнее на cfg.ships.shellPower (по пушке — как раньше)
      final boost = ball.owner != 'player' && target is Brick;
      final energy = boost ? imp.energy * cfg.ships.shellPower : imp.energy;
      // Калёное ядро поджигает корабль, во что бы на нём ни попало (один раз на ядро)
      if (ball.heat > 0 && !ball.ignited) {
        final ship = shipOf(target) ?? _partShip(target);
        if (ship != null && ship.alive) {
          ball.ignited = true;
          ignite(ship, x, y, cfg.fire.ignite * ball.heat);
        }
      }
      impactSound(target, x, energy);
      if (target is Brick && target.alive) {
        damageBrick(target, energy * cfg.brick.damagePerJoule * ball.B.damage);
        shockwave(x, y, energy);
        particles.debris(x, y, brickColor(target), 5);
      } else if (target is ShipGun && target.alive && target.ship.alive && !ball.hitGun) {
        // Одно ядро повреждает не больше одной пушки
        ball.hitGun = true;
        target.hp -= energy * cfg.ships.gunDamagePerJoule * ball.B.damage;
        particles.debris(x, y, [70, 70, 70], 6);
        if (target.hp <= 0) destroyShipGun(target, x, y);
      } else if (target is Wheel && target.alive && target.ship.alive && !ball.hitGun) {
        ball.hitGun = true; // одно ядро — одна пушка или колесо
        target.hp -= energy * cfg.ships.gunDamagePerJoule * ball.B.damage;
        particles.debris(x, y, cfg.brick.wood.color, 8);
        if (target.hp <= 0) breakWheel(target, x, y);
      } else if (target is Ship && target.alive) {
        final dmg = energy * cfg.ships.damagePerJoule * ball.B.hullDamage;
        target.hp -= dmg;
        loseCrew(target, dmg, 'hit');
        tryLeak(ball, target, x, y, energy);
        shockwave(x, y, energy * 0.7);
        particles.debris(x, y, cfg.brick.wood.color, 5);
        particles.splinters(x, y, energy);
        if (target.hp <= 0) killShip(target);
      } else if (target is FortGun && target.alive && ball.owner != 'player') {
        destroyFortGun(target);
      } else if (target is PlayerCannon && target.owner == 'player' && ball.owner != 'player') {
        if (target.repair <= 0) {
          target.hp -= energy * 0.106; // 0,08 × 1,32 (см. powderSpeed)
          if (target.hp <= 0) breakPlayerCannon(target);
        }
        particles.debris(x, y, [80, 80, 80], 10);
      } else if (target is ShoreGround) {
        particles.debris(x, y, [190, 170, 120], 6);
      } else if (target is Rampart) {
        // Земля принимает ядро: только комья и пыль
        particles.debris(x, y, [122, 104, 70], 10);
        particles.smoke(x, y, 0, 1, 3);
      }
    }
    impacts.clear();
  }
}
