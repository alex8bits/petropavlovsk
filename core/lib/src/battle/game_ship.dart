part of 'game.dart';

/// Корабль: пожар, затопление, пробоины, люди, выброс ядер, гибель, трюм, удаление (`js/main.js`).
/// Случайность логики — `rng`; частицы (вид) — только `fx` и только при `particles.enabled`,
/// чтобы исход боя не зависел от эффектов.
extension GameShip on Game {
  // main.js: loseCrew — урон корпусу dmg HP убивает людей: в среднем menMax × dmg / maxHp × crewLoss[source],
  // дробная часть — с её вероятностью (у частого мелкого урона от огня люди гибнут по одному)
  void loseCrew(Ship ship, double dmg, String source) {
    if (ship.menMax == 0 || !ship.alive || !(dmg > 0)) return;
    final L = cfg.ships.crewLoss;
    final loss = switch (source) {
      'hit' => L.hit,
      'blast' => L.blast,
      'fire' => L.fire,
      _ => throw ArgumentError.value(source, 'source'),
    };
    final e = ship.menMax * dmg / ship.maxHp * loss;
    var n = e.floor();
    if (rng.nextDouble() < e - n) n++;
    if (n > 0) ship.men = math.max(0, ship.men - n);
  }

  // main.js: updateShipDamage — секция мачты потеряна, если уничтожена или порвана её сварка вниз; всё выше неё падает.
  // Команда — по доле живых людей. Разбитый (cfg.ships.rout) — отступает.
  void updateShipDamage(Ship s) {
    for (final M in s.masts) {
      var lost = 3;
      for (var j = 0; j < 3; j++) {
        final sec = M.sections[j];
        final dj = sec.downJoint;
        // Разорванное соединение Physics.breakJoint убирает из jointData — нет записи, значит порвано
        if (!sec.alive || dj == null || (physics.jointData[dj]?.broken ?? true)) {
          lost = j;
          break;
        }
      }
      if (lost < M.lostFrom) {
        M.lostFrom = lost;
        events.sound('crash', x: s.hull.position.x);
      }
    }
    s.sailFrac = s.masts.isNotEmpty ? s.masts.fold<int>(0, (a, M) => a + M.lostFrom) / (3 * s.masts.length) : 1;
    final C = cfg.ships.crewMin;
    s.crew = s.menMax != 0 ? C + (1 - C) * s.men / s.menMax : 1;
    // Разбит — выходит из боя (решение необратимо): молчит и уходит к правому краю
    final R = cfg.ships.rout;
    if (!s.routed && s.T.rout != false && (s.hp <= s.maxHp * R.hp || (s.menMax != 0 && s.men <= s.menMax * R.men))) {
      s.routed = true;
      s.retreat = true;
    }
  }

  // main.js: tryLeak — пробоина у ватерлинии: удар снаружи в полосу не выше leak.band над морем. Ядро — бросок
  // leakChance своего типа; осколки бомбы — один бросок chance на взрыв и корабль (решает первый осколок,
  // попавший в полосу). Ядро бросает один раз — при первом сильном ударе в корпус.
  void tryLeak(Ball ball, Ship ship, double x, double y, double energy) {
    final L = cfg.flood.leak;
    if (!ship.alive || ball.leakRolled || math.sqrt(energy / 400) < 0.15) return;
    final shard = ball.B.shard == true;
    if (!shard) ball.leakRolled = true;
    if (y > physics.waterY(x) + L.band) return;
    double chance;
    if (shard) {
      final burst = ball.burst;
      if (burst == null || burst.rolled.contains(ship)) return;
      burst.rolled.add(ship);
      chance = L.chance;
    } else {
      chance = ball.B.leakChance ?? 0;
    }
    if (rng.nextDouble() < chance) holeHull(ship, x, y);
  }

  // main.js: holeHull — борт пробит в точке (x, y): вода идёт в трюм, пока пробоина под водой и команда её не заделала
  void holeHull(Ship ship, double x, double y) {
    final L = cfg.flood.leak, l = ship.hull.localPoint(Vector2(x, y));
    final h = Leak(x: l.x, y: l.y, left: L.patchTime, flow: 0);
    if (ship.leaks.length < L.max) {
      ship.leaks.add(h);
    } else {
      ship.leaks[ship.leaks.length - 1] = h; // больше не помещается — новая на месте последней
    }
    particles.splash(x, y, 4);
  }

  // main.js: updateFlooding — вода в трюме: заливается через борт, ушедший под воду, и через пробоины,
  // команда заделывает и откачивает. Вода переливается к нижнему борту (центр тяжести — у многоугольника воды).
  void updateFlooding(Ship s, double dt) {
    final F = cfg.flood, hull = s.hull;
    // Сколько кромки борта (палубы) под водой и насколько глубоко; слой мельче deck.shed стекает с палубы за борт
    final D = F.deck;
    const N = 14;
    final half = s.halfWidthAt(s.hh), seg = (2 * half) / N;
    double inflow = 0;
    for (var k = 0; k < N; k++) {
      final p = hull.worldPoint(Vector2(-half + seg * (k + 0.5), s.hh));
      final depth = physics.waterY(p.x) - p.y - D.shed;
      if (depth > 0) inflow += depth * seg;
    }
    // Корабль с палубой: вода идёт через люки и порты (доля deck.open) — приток не больше maxInflow трюма в секунду
    s.inflow = math.min(inflow * F.inflowRate * D.open, s.holdArea * F.maxInflow);
    s.water += s.inflow * dt;
    // Пробоины: каждая льёт, пока под водой, по напору — от моря до пробоины или до воды в трюме, если та выше.
    // Команда заделывает по одной (сначала ту, что льёт сильнее; × доля команды) и, пока льёт хоть одна, не откачивает
    var flowing = false;
    // без людей (учебный щит) и на погибшем корабле пробоины не заделывают и воду не откачивают
    final hands = s.alive && s.menMax != 0 ? s.crew : 0.0;
    if (s.leaks.isNotEmpty) {
      final L = F.leak;
      var inner = double.negativeInfinity; // уровень воды в трюме (с прошлого шага)
      final wp = s.waterPoly;
      if (wp != null) {
        for (final v in wp) {
          inner = math.max(inner, v.y);
        }
      }
      for (final h in s.leaks) {
        final w = hull.worldPoint(Vector2(h.x, h.y));
        final head = physics.waterY(w.x) - math.max(w.y, inner);
        h.flow = head > 0 ? s.holdArea * L.inflow * h.mul * math.min(L.maxMul, math.sqrt(head / L.refDepth)) : 0;
        s.water += h.flow * dt;
        if (h.flow > 0) flowing = true;
      }
      if (hands > 0) {
        var cur = s.leaks[0];
        for (final h in s.leaks) {
          if (h.flow > cur.flow) cur = h;
        }
        cur.left -= dt * hands;
        s.leaks = s.leaks.where((h) => h.left > 0).toList();
      }
    }
    if (hands > 0 && !flowing) s.water -= s.holdArea * F.pumpFraction * hands * dt; // откачивает оставшаяся команда
    s.water = math.max(0.0, math.min(s.holdArea, s.water));

    final poly = [for (final v in s.hold) _pt(hull.worldPoint(Vector2(v.x, v.y)))];
    final wp = Physics.fillVessel(poly, s.water);
    s.waterPoly = wp;
    if (wp != null) {
      // Палубы и переборки не дают всей воде скатиться к нижнему борту: смещение центра воды от оси × slosh
      final wc = Physics.polyCentroid(wp);
      final lc = hull.localPoint(Vector2(wc.x, wc.y));
      final c = hull.worldPoint(Vector2(lc.x * F.slosh, lc.y));
      hull.applyForce(Vector2(0, -cfg.water.density * cfg.world.gravity * s.water), point: c);
    }
    if (s.alive && s.water >= s.holdArea * F.sinkFraction) {
      s.floodSunk = true;
      killShip(s);
    }
  }

  // main.js: steamerEffects — колесо крутится по ходу корабля, из трубы идёт дым (пока колесо цело — машина работает).
  // Угол колеса — всегда (его рисует приложение), дым — только при включённых частицах
  void steamerEffects(Ship s, double dt) {
    final w = s.wheel!, T = s.T;
    if (w.alive) w.angle += s.hull.linearVelocity.x / w.r * dt;
    if (!w.alive || !particles.enabled || fx.nextDouble() > dt * 5) return;
    final funnel = T.funnel;
    if (funnel == null) return; // в JS у парохода труба есть всегда; без неё дыма нет
    final k = T.scale, top = s.hull.worldPoint(Vector2(funnel.x * k, s.hh + funnel.h * k));
    particles.spawn(
      Particle(
        type: 'smoke',
        x: top.x,
        y: top.y,
        vx: 0.6 + fx.nextDouble() * 0.4,
        vy: 0.8 + fx.nextDouble() * 0.5,
        g: 0.2,
        size: 0.15 + fx.nextDouble() * 0.15,
        grow: 0.8 + fx.nextDouble() * 0.5,
        tau: 2,
        life: 4 + fx.nextDouble() * 1.5,
        max: 5.5,
        drag: 0.8,
        lift: 0.25,
        color: [105, 102, 98],
      ),
    );
  }

  // render.js: drawShip (:510-516, :538-547) — всплески над пробоиной и струи через борт (только частицы).
  // В вебе — из Render.drawShip, раз за кадр; здесь — раз за шаг 1/60.
  void pourEffects(Ship s) {
    if (!particles.enabled || !s.alive || s.removed) return;
    double r() => fx.nextDouble();
    // Пробоина под водой бурлит: пузыри на поверхности над ней, тем чаще, чем сильнее льёт
    for (final h in s.leaks) {
      if (!(h.flow > 0) || r() > math.min(0.9, 8 * h.flow / s.holdArea)) continue;
      final w = s.hull.worldPoint(Vector2(h.x, h.y));
      final bx = w.x + (r() - 0.5) * 0.5;
      particles.spawn(
        Particle(
          type: 'pour',
          x: bx,
          y: physics.waterY(bx) + 0.02,
          vx: (r() - 0.5) * 0.6,
          vy: 0.6 + r() * 0.8,
          g: -6,
          size: 0.05 + r() * 0.05,
          life: 0.35,
          max: 0.35,
          color: [225, 240, 250],
        ),
      );
    }
    // Струи через борт: только пока кромка чуть ниже поверхности моря (переливается)
    if (s.inflow > 0.02 && s.water < s.holdArea * 0.999) {
      final half = s.halfWidthAt(s.hh);
      for (var k = 0; k < 2; k++) {
        final lx = (r() * 2 - 1) * half;
        final wp = s.hull.worldPoint(Vector2(lx, s.hh));
        final surf = physics.waterY(wp.x), depth = surf - wp.y;
        if (depth > 0 && depth < 0.15) {
          particles.spawn(
            Particle(
              type: 'pour',
              x: wp.x,
              y: surf + 0.02,
              vx: r() - 0.5,
              vy: -1,
              g: -9.8,
              size: 0.07,
              life: 0.25,
              max: 0.25,
              color: [200, 230, 255],
            ),
          );
        }
      }
    }
  }

  // main.js: waterEffects — корабль в воде (только частицы): пенный след за кормой и брызги у носа на ходу,
  // взбитая вода у колеса, пузыри и пена над тонущим. «Нос» — по направлению движения
  void waterEffects(Ship s, double dt) {
    if (!particles.enabled) return;
    double r() => fx.nextDouble();
    final pos = s.hull.position, v = s.hull.linearVelocity, sp = v.x.abs();
    final double dir = v.x > 0 ? 1 : (v.x < 0 ? -1 : 1);
    final half = s.halfWidthAt(0);
    if (s.alive && sp > 0.12) {
      // След: пена позади, у ватерлинии; остаётся на месте и тает
      if (r() < dt * 18 * sp) {
        final x = pos.x - dir * (half + 0.1 + r() * 0.3);
        particles.spawn(
          Particle(
            type: 'foam',
            x: x,
            y: physics.waterY(x),
            g: 0,
            size: 0.1,
            grow: 0.35 + 0.3 * sp + r() * 0.25,
            life: 2.5 + r() * 2,
            max: 4.5,
            wake: true,
          ),
        );
      }
      // Брызги у носа
      if (r() < dt * 28 * sp) {
        final x = pos.x + dir * (half + 0.05);
        particles.spawn(
          Particle(
            type: 'drop',
            x: x,
            y: physics.waterY(x) + 0.03,
            vx: dir * (0.4 + r() * 0.8) + v.x,
            vy: 1 + r() * 2 * sp,
            size: 0.05 + r() * 0.05,
            life: 0.7,
            max: 0.7,
            color: [235, 247, 255],
          ),
        );
      }
    }
    // Колесо парохода: бьёт по воде, пока цело и машина работает
    final w = s.wheel;
    if (s.alive && w != null && w.alive && sp > 0.05) {
      final c = s.hull.worldPoint(Vector2(w.local.x, w.local.y)), bottom = c.y - w.r, surf = physics.waterY(c.x);
      if (bottom < surf + 0.35 && r() < dt * 45 * math.min(1.0, sp + 0.3)) {
        // лопасти достают до воды
        final x = c.x + (r() - 0.5) * w.r * 1.2;
        particles.spawn(
          Particle(
            type: 'drop',
            x: x,
            y: surf + 0.02,
            vx: -dir * (0.5 + r() * 1.5) + v.x,
            vy: 1.5 + r() * 2.5,
            size: 0.05 + r() * 0.06,
            life: 0.8,
            max: 0.8,
            color: [238, 248, 255],
          ),
        );
      }
      if (r() < dt * 7) {
        final x = c.x - dir * r() * w.r * 1.5;
        particles.spawn(
          Particle(
            type: 'foam',
            x: x,
            y: physics.waterY(x),
            g: 0,
            size: 0.15,
            grow: 0.4 + r() * 0.3,
            life: 2 + r() * 1.5,
            max: 3.5,
            wake: true,
          ),
        );
      }
    }
    // Тонущий: пузыри поднимаются из корпуса, сверху — пена; первые ~12 с
    if (!s.alive && s.deadTime < 12) {
      final k = math.max(0.0, 1 - s.deadTime / 12);
      if (r() < dt * 25 * k) {
        final x = pos.x + (r() - 0.5) * 2 * half, surf = physics.waterY(x);
        final y = math.min(surf - 0.05, pos.y + (r() - 0.3) * s.hh);
        particles.spawn(
          Particle(
            type: 'bubble',
            x: x,
            y: y,
            g: 0,
            vx: 0,
            vy: 0.5 + r() * 0.6,
            size: 0.03 + r() * 0.05,
            life: 4,
            max: 4,
            ph: r() * 6.28,
          ),
        );
      }
      if (r() < dt * 7 * k) {
        final x = pos.x + (r() - 0.5) * 2.4 * half;
        particles.spawn(
          Particle(
            type: 'foam',
            x: x,
            y: physics.waterY(x),
            g: 0,
            size: 0.2,
            grow: 0.5 + r() * 0.5,
            life: 3 + r() * 2,
            max: 5,
            wake: true,
          ),
        );
      }
    }
  }

  // ---------- Пожар ----------
  // main.js: ignite — очаг в точке (x, y) мира: рядом с существующим — усиливает его, иначе новый (не больше maxFires)
  void ignite(Ship ship, double x, double y, double power) {
    final F = cfg.fire, l = ship.hull.localPoint(Vector2(x, y));
    final hw = ship.halfWidthAt(ship.hh);
    final px = math.max(-hw, math.min(hw, l.x));
    final py = math.max(-ship.hh * 0.5, math.min(ship.hh + 0.3, l.y));
    Fire? near;
    var best = double.infinity;
    for (final f in ship.fires) {
      final d = _hypot(f.x - px, f.y - py);
      if (d < best) {
        best = d;
        near = f;
      }
    }
    if (near != null && (best < 1 || ship.fires.length >= F.maxFires)) {
      near.power = math.min(1.0, near.power + power);
    } else {
      ship.fires.add(Fire(x: px, y: py, power: math.min(1.0, power)));
      events.sound('ignite', x: x, power: 0.8);
    }
  }

  // main.js: updateFire — огонь растёт, команда тушит; горят корпус и доски рядом. Под водой очаг гаснет.
  void updateFire(Ship s, double dt) {
    if (s.fires.isEmpty) return;
    final F = cfg.fire;
    for (final f in s.fires) {
      final w = s.hull.worldPoint(Vector2(f.x, f.y));
      if (w.y < physics.waterY(w.x)) {
        f.power = 0;
        particles.smoke(w.x, w.y + 0.2, 0, 1, 3);
        continue;
      }
      if (s.alive) {
        f.power = math.min(1.0, f.power + (F.growth - F.extinguish * s.crew) * dt);
        if (f.power <= 0) continue;
        final burn = F.burnDps * f.power * dt;
        s.hp -= burn;
        loseCrew(s, burn, 'fire');
        for (final b in s.bricks) {
          if (!b.alive) continue;
          final bp = b.body.position;
          if (_hypot(bp.x - w.x, bp.y - w.y) < F.radius) damageBrick(b, F.burnBrick * f.power * dt);
        }
      } else {
        f.power -= dt * 0.08; // мёртвый корабль догорает, пока не уйдёт под воду
      }
      flameParticles(w, f.power, dt);
    }
    s.fires = s.fires.where((f) => f.power > 0).toList();
    if (s.alive && s.hp <= 0) killShip(s);
  }

  // main.js: flameParticles — языки пламени (чем сильнее очаг, тем чаще, крупнее и шире), искры и дым; клонится по ветру
  void flameParticles(Vector2 w, double power, double dt) {
    if (!particles.enabled) return;
    double r() => fx.nextDouble();
    final wind = cfg.weather.wind;
    if (r() < dt * 40 * power) {
      particles.spawn(
        Particle(
          type: 'flame',
          x: w.x + (r() - 0.5) * 0.6 * (0.6 + power),
          y: w.y - 0.05,
          vx: wind * 0.5 + (r() - 0.5) * 0.4,
          vy: 1 + r() * 1.2 * (0.5 + power),
          g: 0,
          size: (0.14 + r() * 0.12) * (0.6 + power * 0.8),
          life: 0.35 + r() * 0.35,
          max: 0.7,
        ),
      );
    }
    if (r() < dt * 6 * power) {
      particles.spawn(
        Particle(
          type: 'ember',
          x: w.x + (r() - 0.5) * 0.6,
          y: w.y + 0.3,
          vx: wind * 0.6 + (r() - 0.5),
          vy: 1.5 + r() * 2,
          g: 0,
          size: 0.035 + r() * 0.03,
          life: 1 + r() * 1.2,
          max: 2.2,
        ),
      );
    }
    if (r() < dt * 8 * power) {
      particles.spawn(
        Particle(
          type: 'smoke',
          x: w.x,
          y: w.y + 0.5,
          vx: 0.3 + r() * 0.4,
          vy: 0.8 + r() * 0.6,
          g: 0.2,
          size: 0.2 + r() * 0.25,
          grow: (0.9 + r() * 0.5) * (0.7 + power * 0.5),
          tau: 1.5,
          life: 3 + r() * 1.5,
          max: 4.5,
          drag: 1,
          lift: 0.35,
          color: [60, 55, 50],
        ),
      );
    }
  }

  // main.js: step (ядра) — калёное ядро в трюме поджигает корабль изнутри, пока не остынет
  void feedHoldFire(Ship s, Ball b, double dt) {
    final p = b.body.position;
    ignite(s, p.x, p.y, cfg.fire.holdFeed * b.heat * dt);
  }

  // main.js: step (ядра) — команда выбрасывает ядро из трюма: работа идёт × доля команды,
  // последние fade с масса плавно падает (без рывка корпуса), потом ядро исчезает. true — ядро удалено (в шаге — continue).
  bool updateJettison(Ball b, Ship? inHold, double dt) {
    if (inHold != null && inHold.alive) b.jettison = (b.jettison ?? 0) + dt * inHold.crew;
    final J = cfg.ships.jettison, jt = b.jettison;
    if (jt != null && jt >= J.time - J.fade) {
      if (jt >= J.time) {
        b.alive = false;
        physics.world.destroyBody(b.body);
        return true;
      }
      // planck getMassData: I — относительно начала тела (I_центр + m·|c|²). В forge2d 0.14.2+1 getMassData
      // удваивает инерцию, а getInertia() даёт ровно это: inertia + m·|localCenter|²; setMassData
      // обоих движков вычитает m·|c|² обратно — поведение то же, что в planck
      final bm = b.baseMass ??= (mass: b.body.mass, center: b.body.getLocalCenter().clone(), I: b.body.getInertia());
      final k = math.max(J.minMass, (J.time - jt) / J.fade);
      b.fade = k;
      b.body.setMassData(
        MassData()
          ..mass = bm.mass * k
          ..center.setFrom(bm.center)
          ..I = bm.I * k,
      );
    }
    return false;
  }

  // main.js: killShip — корабль погиб: течь в днище (не заделывают), счёт, надстройка разваливается
  void killShip(Ship ship) {
    if (!ship.alive) return;
    ship.alive = false;
    ship.hp = 0;
    ship.deadTime = 0;
    ship.deadAt = time;
    // Разбитый корпус даёт течь в днище — её уже не заделают (людей у борта нет)
    final W = cfg.flood.wreck, n = W.holes, bw = ship.halfWidthAt(-ship.hh);
    for (var k = 0; k < n; k++) {
      final lx = n > 1 ? bw * 0.7 * (2 * k / (n - 1) - 1) : 0.0;
      ship.leaks.add(Leak(x: lx, y: -ship.hh + 0.05, left: double.infinity, flow: 0, mul: W.flowMul, wreck: true));
    }
    if (ship.ally) {
      if (ship.key && keyLost == null) keyLost = ship;
    } else {
      sunk++;
      sunkTypes[ship.type] = (sunkTypes[ship.type] ?? 0) + 1;
    }
    events.sound('sink', x: ship.hull.position.x);
    // Надстройка разваливается
    for (final br in ship.bricks) {
      for (final j in br.joints.toList()) {
        if (rng.nextDouble() < 0.5) physics.breakJoint(j);
      }
    }
  }

  // main.js: repairGun — команда чинит выбитую пушку (× доля команды), потом короткая пауза и снова в бой
  void repairGun(Ship ship, ShipGun gun, double dt) {
    gun.repair -= dt * ship.crew; // меньше команды — дольше чинят
    if (gun.repair > 0) {
      // Искры от работы ремонтников
      if (particles.enabled && fx.nextDouble() < dt * 7) {
        final cw = entities.cannonWorld(ship, gun);
        particles.spawn(
          Particle(
            type: 'spark',
            x: cw.x + (fx.nextDouble() - 0.5) * 0.4,
            y: cw.y,
            vx: (fx.nextDouble() - 0.5) * 2,
            vy: 1 + fx.nextDouble() * 2,
            g: -9.8,
            size: 0.05,
            life: 0.3,
            max: 0.3,
            color: [255, 210, 120],
          ),
        );
      }
      return;
    }
    gun.alive = true;
    gun.hp = gun.maxHp;
    gun.repair = 0;
    gun.fixture.setSensor(false);
    gun.fireTimer = 1 + rng.nextDouble(); // сразу после ремонта — короткая пауза и снова в бой
  }

  // main.js: speedFactor — доля скорости корабля с учётом повреждений движителей
  double speedFactor(Ship s) {
    final c = cfg.ships;
    final w = s.wheel;
    if (w == null) return c.mastBrokenSpeed + (1 - c.mastBrokenSpeed) * s.sailFrac;
    return 1 - c.propulsionLoss * ((1 - s.sailFrac) + (w.alive ? 0 : 1));
  }

  // main.js: insideHull — корабль, в трюме (внутри корпуса) которого находится точка, или null.
  // ball — для ядра: погибший корабль, которого ядро не видит (wreckPass), не в счёт
  Ship? insideHull(Vector2 p, [Ball? ball]) {
    for (final s in ships) {
      if (!s.removed && !(ball != null && wreckPass(ball, s)) && inHullOf(s, p)) return s;
    }
    return null;
  }

  // main.js: wreckPass — ядро, выпущенное после гибели корабля, проходит сквозь его обломки
  bool wreckPass(Ball ball, Ship? s) => s != null && !s.alive && s.deadAt != null && ball.born >= s.deadAt!;

  // main.js: inHullOf
  bool inHullOf(Ship s, Vector2 p) {
    final l = s.hull.localPoint(p);
    return l.y > -s.hh && l.y < s.hh + 0.05 && l.x.abs() < s.halfWidthAt(math.min(l.y, s.hh));
  }

  // main.js: destroyBrickQuiet
  void destroyBrickQuiet(Brick br) {
    if (!br.alive) return;
    br.alive = false;
    for (final j in br.joints.toList()) {
      physics.breakJoint(j);
    }
    physics.world.destroyBody(br.body);
  }

  // main.js: shipLeftEdge — левый край корабля на экране: корпус и доски рядом с ним (отплывшие обломки не в счёт)
  double shipLeftEdge(Ship s) {
    final c = s.hull.position.x, reach = s.halfWidthAt(s.hh) * 1.8;
    var min = double.infinity;
    for (final f in s.hull.fixtures) {
      min = math.min(min, f.getAABB(0).lowerBound.x);
    }
    for (final br in s.bricks) {
      if (!br.alive) continue;
      final x = br.body.fixtures.first.getAABB(0).lowerBound.x;
      if (c - x < reach) min = math.min(min, x);
    }
    return min;
  }

  // main.js: removeShip
  void removeShip(Ship s) {
    s.removed = true;
    for (final br in s.bricks) {
      destroyBrickQuiet(br);
    }
    physics.world.destroyBody(s.hull);
    ships = ships.where((x) => !identical(x, s)).toList();
  }
}

/// Мировая точка forge2d → [Pt].
Pt _pt(Vector2 v) => Pt(v.x, v.y);
