part of 'game.dart';

/// ИИ пушек крепости и кораблей (`js/main.js`). Порядок и число бросков `rng` — как у `Math.random`.
extension GameAi on Game {
  // main.js: fortGunAI — автоматическая пушка крепости (или на палубе своего корабля)
  void fortGunAI(FortGun g, double dt) {
    final F = cfg.fortGuns;
    // Упала вместе с кладкой — разбилась
    final a = g.body.angle, p = g.body.position;
    if (a.abs() > F.fallTilt * math.pi / 180 || p.y < g.homeY - F.fallDrop) {
      destroyFortGun(g);
      return;
    }

    g.angle += (g.targetAngle - g.angle) * math.min(1.0, dt * 4);
    g.recoil = math.max(0.0, g.recoil - dt * 3);
    g.reload -= dt;
    if (state != 'play') return;

    final pending = g.aimPending;
    if (pending != null) {
      final t = pending.t - dt;
      g.aimPending = (t: t, powder: pending.powder);
      if (t > 0) return;
      final pv = entities.fortGunPivot(g);
      // бросок 1: ошибка наводки
      final ang = g.angle + (rng.nextDouble() - 0.5) * 2 * F.aimError * math.pi / 180;
      final L = F.barrelLength;
      final ball = fireBall('player', F.ball, pv.x + math.cos(ang) * L, pv.y + math.sin(ang) * L, ang, pending.powder,
          (angle: 1.0, speed: 1.0), 'support');
      ball.fromFort = true;
      events.sound('fortShot', x: pv.x, power: 0.8);
      g.recoil = 1;
      g.aimPending = null;
      g.reload = F.reload;
      return;
    }
    if (g.reload > 0) return;

    // Цель — ближайший живой неразбитый корабль в пределах экрана; разбитый — если других нет
    Ship? target, spare;
    for (final s in ships) {
      if (!s.alive || s.ally) continue;
      final sp = s.hull.position;
      if (sp.x > cfg.world.width - 1) continue;
      if (sp.x - g.body.position.x > cfg.fortGuns.maxRange) continue; // далеко — не достанем
      if (s.routed) {
        if (spare == null || sp.x < spare.hull.position.x) spare = s;
      } else if (target == null || sp.x < target.hull.position.x) {
        target = s;
      }
    }
    target ??= spare;
    if (target == null) {
      g.reload = 0.5;
      return;
    }

    final pv0 = entities.fortGunPivot(g);
    final pv = (x: pv0.x, y: pv0.y);
    final sp = target.hull.position, sv = target.hull.linearVelocity;
    // Подходящие заряды; берём случайный. Упреждение на ход корабля — по настройке.
    // Бой у ковша: дуги через сопку (оба корня), без упреждения
    final options = <({int powder, double th})>[];
    final k = dragK('support', F.ball);
    if (cfg.scene == 'harbour') {
      for (final o in ballistics.aimOptions(pv, F.barrelLength, 1, (x: sp.x, y: sp.y + 0.2),
          (pw) => cfg.powderSpeed[pw] * cfg.balls[F.ball]!.speedMul, 0.05, cfg.ships.highArcMax, k)) {
        options.add((powder: o.powder, th: o.th));
      }
    } else {
      for (var powder = 1; powder <= maxPowder; powder++) {
        final v = cfg.powderSpeed[powder];
        final aim = (x: sp.x, y: sp.y + 0.2);
        var r = ballistics.solveShot(pv, F.barrelLength, 1, aim, v, false, k);
        if (r != null && F.leadTarget) {
          r = ballistics.solveShot(pv, F.barrelLength, 1, (x: sp.x + sv.x * r.t, y: aim.y), v, false, k);
        }
        final th = r?.th;
        if (th != null && th > -0.25 && th < 1.1) options.add((powder: powder, th: th));
      }
    }
    if (options.isNotEmpty) {
      // бросок 2: выбор варианта
      final pick = options[(rng.nextDouble() * options.length).toInt()];
      g.targetAngle = pick.th;
      g.aimPending = (t: F.aimTime, powder: pick.powder);
      return;
    }
    g.reload = 0.5; // не достаёт
  }

  // main.js: shipAI — наводка и стрельба пушек корабля
  void shipAI(Ship s, double dt) {
    for (final gun in s.cannons) {
      if (!gun.alive) repairGun(s, gun, dt);
    }
    // Отходит (разбит, ушёл по сроку или бой кончен) — не стреляет; ремонт идёт
    if (s.retreat) {
      for (final gun in s.cannons) {
        gun.aimPending = null;
      }
      return;
    }
    if (s.hull.position.x > cfg.world.width - 2) return; // ещё за краем экрана
    for (final gun in s.cannons) {
      if (gun.alive) gunAI(s, gun, dt);
    }
  }

  // main.js: gunAI — одна пушка корабля
  void gunAI(Ship ship, ShipGun gun, double dt) {
    final T = ship.T;
    // Плавно поворачиваем ствол к нужному углу (относительно корпуса)
    gun.barrelRel += (gun.barrelTarget - gun.barrelRel) * math.min(1.0, dt * 3);
    gun.recoil = math.max(0.0, gun.recoil - dt * 2);

    final pending = gun.aimPending;
    if (pending != null) {
      final t = pending.t - dt;
      gun.aimPending = (t: t, powder: pending.powder);
      if (t <= 0) {
        // Стреляем под тем углом к корпусу, что выставили — но корпус уже качнулся
        final cw = entities.cannonWorld(ship, gun);
        // бросок 1: ошибка наводки
        final err = (rng.nextDouble() - 0.5) * 2 * T.aimError * math.pi / 180;
        final a = cw.angle + err;
        final L = 1.0 * T.scale;
        fireBall(ship, 'iron', cw.x + math.cos(a) * L, cw.y + math.sin(a) * L, a, pending.powder);
        events.sound('enemyShot', x: cw.x, power: 0.6 + 0.4 * pending.powder / maxPowder);
        gun.recoil = 1;
        gun.aimPending = null;
        // бросок (после двух в fireBall): таймер до следующего выстрела
        gun.fireTimer = T.fireDelay[0] + rng.nextDouble() * (T.fireDelay[1] - T.fireDelay[0]);
      }
      return;
    }

    gun.fireTimer -= dt;
    if (gun.fireTimer > 0) return;

    final k = dragK('enemy', 'iron');
    if (cfg.scene == 'harbour') {
      // Цель — свой корабль по весам aimWeight, точка — палуба со случайным сдвигом вдоль корпуса
      final alive = allies.where((s) => s.alive).toList();
      if (alive.isEmpty) {
        gun.fireTimer = 1;
        return;
      }
      // бросок 1: выбор своего корабля по весам
      var r = rng.nextDouble() * alive.fold<double>(0, (acc, s) => acc + s.aimWeight);
      var pickShip = alive[0];
      for (final s in alive) {
        r -= s.aimWeight;
        if (r <= 0) {
          pickShip = s;
          break;
        }
      }
      final half = pickShip.halfWidthAt(pickShip.hh);
      // бросок 2: сдвиг точки вдоль корпуса
      final tp = pickShip.hull.worldPoint(Vector2((rng.nextDouble() * 2 - 1) * 0.6 * half, pickShip.hh));
      final cw = entities.cannonWorld(ship, gun);
      final L = 1.0 * T.scale;
      final options = ballistics.aimOptions((x: cw.x, y: cw.y), L, -1, (x: tp.x, y: tp.y),
          (p) => cfg.powderSpeed[p], 0.05, cfg.ships.highArcMax, k);
      if (options.isEmpty) {
        gun.fireTimer = 1;
        return;
      }
      // бросок 3: выбор варианта
      final pick = options[(rng.nextDouble() * options.length).toInt()];
      gun.barrelTarget = (math.pi - pick.th) - ship.hull.angle;
      gun.aimPending = (t: cfg.ships.aimToFire, powder: pick.powder);
      return;
    }

    // Выбор цели: пушка игрока, пушка крепости или случайный кирпич крепости
    Vec target;
    final standing = fortress.where((b) => b.alive).toList();
    final fgs = fortGuns.where((g) => g.alive).toList();
    // бросок 1: кого бьём
    final roll = rng.nextDouble();
    if (roll < 0.4 || standing.isEmpty) {
      target = (x: cannon!.pivot.x, y: cannon!.pivot.y - 0.2);
    } else if (roll < 0.6 && fgs.isNotEmpty) {
      // бросок 2 (если выбрана пушка): индекс пушки крепости
      final g = fgs[(rng.nextDouble() * fgs.length).toInt()].body.position;
      target = (x: g.x, y: g.y);
    } else {
      // бросок 2 (если выбран кирпич): индекс кирпича
      final b = standing[(rng.nextDouble() * standing.length).toInt()].body.position;
      target = (x: b.x, y: b.y);
    }

    final cw = entities.cannonWorld(ship, gun);
    final cwv = (x: cw.x, y: cw.y);
    final L = 1.0 * T.scale; // ядро вылетает из дула, а не из оси пушки
    // Подходящие заряды; враг предпочитает самые сильные (настильный, мощный выстрел)
    final options = <({int powder, double th})>[];
    for (var powder = 1; powder <= maxPowder; powder++) {
      final th = ballistics.solveFromMuzzle(cwv, L, -1, target, cfg.powderSpeed[powder], false, k);
      if (th != null && th > 0.05 && th < 1.1) options.add((powder: powder, th: th));
    }
    if (options.isNotEmpty) {
      final top = options.length > 2 ? options.sublist(options.length - 2) : options;
      // бросок 3: выбор из двух сильнейших
      final pick = top[(rng.nextDouble() * top.length).toInt()];
      gun.barrelTarget = (math.pi - pick.th) - ship.hull.angle;
      gun.aimPending = (t: cfg.ships.aimToFire, powder: pick.powder);
      return;
    }
    gun.fireTimer = 1; // не достаёт — подождём, пока подплывёт
  }
}
