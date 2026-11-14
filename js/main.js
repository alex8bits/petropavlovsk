// Игровой цикл, ввод, обработка попаданий, ИИ кораблей, условия победы и поражения.

// Наибольший заряд — по числу скоростей в CFG.powderSpeed
const MAX_POWDER = CFG.powderSpeed.length - 1;

const Game = {
  state: 'play', // play | win | lose
  active: false, // идёт ли бой (false — меню и прочие экраны)
  paused: false,
  level: null,   // данные текущего уровня (см. js/levels.js)
  onEnd: null,   // вызывается с итогами боя, когда бой кончился и прошла пауза endDelay
  onAmmoSpent: null, // (type) — выпущено купленное ядро (не выданное уровнем); App списывает его из профиля
  endDelay: 2.5, // с: дать досмотреть, как тонет последний корабль
  time: 0,
  ground: null, rampart: null, fortress: [], cannon: null, fortGuns: [], allies: [], ships: [], balls: [], looseBricks: [],
  ammo: {},      // запас покупных ядер на этот бой: тип → штук (чугунное — без счёта)
  spawnIndex: 0, sunk: 0, impacts: [], message: '',
  keys: {},

  // Начать бой: собрать конфигурацию из базы, уровня и профиля и построить мир заново
  start(level, profile = Profile.data) {
    this.level = level;
    CFG = Levels.buildConfig(level, profile);
    this.reset();
    this.active = true;
    this.paused = false;
    Tutorial.start(level);
  },

  // Уничтожить бой целиком: ничего не переходит в следующий
  stop() {
    this.active = false;
    this.paused = false;
    this.level = null;
    this.onEnd = null;
    this.onAmmoSpent = null;
    Physics.world = null;
    Particles.list = []; Particles.rings = [];
    this.ground = null; this.cannon = null; this.rampart = null; this.ammo = {};
    this.fortress = []; this.fortGuns = []; this.allies = []; this.ships = []; this.balls = []; this.impacts = [];
    this.keys = {};
    Tutorial.stop();
  },

  reset() {
    Physics.create();
    Particles.list = []; Particles.rings = [];
    this.state = 'play';
    this.time = 0;
    this.ships = [];
    this.balls = [];
    this.impacts = [];
    this.spawnIndex = 0;
    this.sunk = 0;
    this.keyLost = null;
    this.sunkTypes = {};   // потоплено по типам кораблей — для награды в казну
    this.ammo = { ...CFG.ammo };
    this.ammoGift = { ...(CFG.ammoGift || {}) }; // из них выдано уровнем — тратится первым
    this.routed = 0;      // кораблей, ушедших разбитыми (CFG.ships.rout) — побеждены, как потопленные
    this.routedTypes = {}; // по типам — для награды в казну
    this.escaped = 0;     // кораблей, ушедших живыми (запись эскадры с leaveAt)
    this.endTimer = 0;
    this.endReported = false;
    this.shots = 0;        // выстрелов игрока
    this.hits = 0;         // из них попало в корабль (корпус, надстройка, пушка)
    this.powderSpent = 0;  // мешков
    this.powder = CFG.powderStore.start; // мешков на складе
    this.powderTimer = 0;                  // сколько прошло с последнего подвоза
    this.ground = Entities.createGround();
    this.allies = [];
    if (CFG.scene === 'harbour') {
      this.fortress = [];
      this.rampart = null;
      Entities.fortGunSpots = [];
      for (const A of CFG.allies) {
        const s = Entities.createShip(A.type, A.x, A.x, { ...A, facing: A.facing ?? 1, ally: true });
        this.ships.push(s);
        this.allies.push(s);
      }
      const hostIdx = CFG.allies.findIndex(A => A.player);
      if (hostIdx === -1) throw new Error('Сцена harbour: нет своего корабля с player');
      this.cannon = Entities.createPlayerCannon(this.allies[hostIdx]);
      const mounts = this.allies.filter((s, i) => CFG.allies[i].support).slice(0, CFG.fortGuns.count);
      this.fortGuns = mounts.map(s => Entities.createShipFortGun(s));
    } else {
      this.fortress = Entities.createFortress(this.ground);
      this.rampart = Entities.createRampart();
      this.cannon = Entities.createPlayerCannon();
      this.fortGuns = Entities.fortGunSpots.map(p => Entities.createFortGun(p.x, p.y));
    }
    Physics.world.on('begin-contact', c => this.onContact(c));
    Physics.world.on('pre-solve', c => this.onPreSolve(c));
  },

  // ---------- Попадания ----------
  // Разбор контакта: ядро и то, во что оно попало (фикстур пушки корабля или тело)
  ballContact(contact) {
    const fa = contact.getFixtureA(), fb = contact.getFixtureB();
    const da = fa.getBody().getUserData(), db = fb.getBody().getUserData();
    if (da && da.kind === 'ball') return { ball: da, fix: fb, body: fb.getBody() };
    if (db && db.kind === 'ball') return { ball: db, fix: fa, body: fa.getBody() };
    return null;
  },

  // Корабль, которому принадлежит тело (корпус или доска надстройки)
  shipOf(ud) {
    if (!ud) return null;
    if (ud.kind === 'hull') return ud;
    if (ud.kind === 'brick' && ud.owner && ud.owner.kind === 'hull') return ud.owner;
    return null;
  },

  // Своё ядро не задевает своих: ядро корабля — сам корабль (иначе кормовая пушка бьёт по носовой),
  // ядро пушки крепости — кладку крепости и наши пушки (ствол торчит над зубцами)
  ownHit(ball, ud) {
    if (!ud) return false;
    // Ядро игрока и пушек поддержки не задевает свои корабли и пушки на них (бой у ковша)
    if (ball.owner === 'player') {
      const sh = this.shipOf(ud);
      if (sh && sh.ally) return true;
      if (ud.kind === 'fortGun' && ud.host) return true;
    }
    if (ball.fromFort) return (ud.kind === 'brick' && ud.owner === 'fortress') || ud.kind === 'fortGun' || ud.kind === 'cannon' || ud.kind === 'rampart';
    return ball.owner !== 'player' && this.shipOf(ud) === ball.owner;
  },

  // Тонкие цели (мачта, пушки): ядро задевает их лишь с вероятностью *HitChance. Решение принимается
  // один раз для пары «ядро — цель» и держится, пока ядро пролетает сквозь неё (у мачты — все три секции одной мачты).
  passesThin(ball, ud) {
    if (!ud) return false;
    let key, chance;
    if (ud.kind === 'brick' && ud.tag === 'mast') { key = ud.mast; chance = CFG.ships.mastHitChance; }
    else if (ud.kind === 'shipGun') { key = ud; chance = CFG.ships.gunHitChance; }
    else if (ud.kind === 'fortGun') { key = ud; chance = CFG.fortGuns.hitChance; }
    else if (ud.kind === 'wheel') {
      if (ball.holdShip === ud.ship) return true; // ядро в трюме своё колесо не задевает (круг колеса перекрывает трюм)
      key = ud; chance = CFG.ships.wheelHitChance;
    }
    else return false;
    if (!ball.rolls) ball.rolls = new Map();
    let pass = ball.rolls.get(key);
    if (pass === undefined) {
      pass = Math.random() >= chance;
      ball.rolls.set(key, pass);
    }
    return pass;
  },

  onPreSolve(contact) {
    const bc = this.ballContact(contact);
    if (!bc) {
      // Корабли проходят друг мимо друга (в глубине сцены они на разных линиях): разные корабли не сталкиваются
      const sa = this.shipOf(contact.getFixtureA().getBody().getUserData());
      const sb = this.shipOf(contact.getFixtureB().getBody().getUserData());
      if (sa && sb && sa !== sb) contact.setEnabled(false);
      return;
    }
    const ud = bc.body.getUserData(), target = bc.fix.getUserData() || ud;
    if (this.ownHit(bc.ball, ud) || this.passesThin(bc.ball, target) || this.heldElsewhere(bc.ball, ud, target)) contact.setEnabled(false);
  },

  // Ядро лежит в трюме корабля — с другими кораблями (корпус, доски, пушки, колесо) не сталкивается:
  // они в глубине сцены на других линиях (как корабли друг с другом)
  heldElsewhere(ball, ud, target) {
    const s = this.shipOf(ud) || (target && target.ship) || (ud && ud.ship);
    if (this.wreckPass(ball, s)) return true; // погибший корабль — новые ядра его не задевают
    const h = ball.holdShip;
    if (!h) return false;
    return !!s && s !== h;
  },

  onContact(contact) {
    const bc = this.ballContact(contact);
    if (!bc || !bc.ball.alive || bc.fix.isSensor()) return;
    const { ball, fix, body: otherBody } = bc;
    const other = fix.getUserData() || otherBody.getUserData();
    if (this.ownHit(ball, otherBody.getUserData()) || this.passesThin(ball, other) ||
        this.heldElsewhere(ball, otherBody.getUserData(), other)) return;

    const wm = contact.getWorldManifold(null);
    const pt = wm && wm.points && wm.points[0] ? wm.points[0] : ball.body.getPosition();
    const vb = ball.body.getLinearVelocity();
    const vo = otherBody.getLinearVelocityFromWorldPoint(pt);
    const rel = Math.hypot(vb.x - vo.x, vb.y - vo.y);
    // Каждый следующий отскок наносит меньше урона
    const hitFactor = Math.pow(0.5, ball.hits);
    ball.hits++;
    // Бомба: удар поджигает трубку — взрыв через CFG.blast.delay (в Game.step), даже если потом упадёт в воду.
    // Упавшая сперва в воду рвётся только от удара о корабль (о дно и берег под водой — нет)
    if (ball.fuse && ball.fuseTimer == null && (!ball.wasWet || (other && (this.shipOf(other) || other.ship))))
      ball.fuseTimer = CFG.blast.delay;
    if (rel < CFG.brick.minImpactSpeed || !other) return;
    const energy = 0.5 * ball.body.getMass() * rel * rel * hitFactor;
    this.impacts.push({ ball, target: other, energy, x: pt.x, y: pt.y });
  },

  processImpacts() {
    for (const imp of this.impacts) {
      const { ball, target, x, y } = imp;
      // Точность игрока: ядро его пушки задело корабль (считается один раз на ядро)
      if (ball.owner === 'player' && !ball.fromFort && !ball.scored &&
          !ball.B.shard && (target.kind === 'shipGun' || target.kind === 'wheel' || this.shipOf(target))) { ball.scored = true; this.hits++; }
      // Вражеские ядра бьют по кладке сильнее на CFG.ships.shellPower (по пушке — как раньше)
      const boost = ball.owner !== 'player' && target.kind === 'brick';
      const energy = boost ? imp.energy * CFG.ships.shellPower : imp.energy;
      // Калёное ядро поджигает корабль, во что бы на нём ни попало (один раз на ядро)
      if (ball.heat > 0 && !ball.ignited) {
        const ship = this.shipOf(target) || target.ship;
        if (ship && ship.alive) { ball.ignited = true; this.ignite(ship, x, y, CFG.fire.ignite * ball.heat); }
      }
      this.impactSound(target, x, energy);
      if (target.kind === 'brick' && target.alive) {
        this.damageBrick(target, energy * CFG.brick.damagePerJoule * ball.B.damage);
        this.shockwave(x, y, energy);
        Particles.debris(x, y, target.material.color, 5);
      } else if (target.kind === 'shipGun' && target.alive && target.ship.alive && !ball.hitGun) {
        // Одно ядро повреждает не больше одной пушки
        ball.hitGun = true;
        target.hp -= energy * CFG.ships.gunDamagePerJoule * ball.B.damage;
        Particles.debris(x, y, [70, 70, 70], 6);
        if (target.hp <= 0) this.destroyShipGun(target, x, y);
      } else if (target.kind === 'wheel' && target.alive && target.ship.alive && !ball.hitGun) {
        ball.hitGun = true; // одно ядро — одна пушка или колесо
        target.hp -= energy * CFG.ships.gunDamagePerJoule * ball.B.damage;
        Particles.debris(x, y, CFG.brick.wood.color, 8);
        if (target.hp <= 0) this.breakWheel(target, x, y);
      } else if (target.kind === 'hull' && target.alive) {
        const dmg = energy * CFG.ships.damagePerJoule * ball.B.hullDamage;
        target.hp -= dmg;
        this.loseCrew(target, dmg, 'hit');
        this.tryLeak(ball, target, x, y, energy);
        this.shockwave(x, y, energy * 0.7);
        Particles.debris(x, y, CFG.brick.wood.color, 5);
        Particles.splinters(x, y, energy);
        if (target.hp <= 0) this.killShip(target);
      } else if (target.kind === 'fortGun' && target.alive && ball.owner !== 'player') {
        this.destroyFortGun(target);
      } else if (target.kind === 'cannon' && target.owner === 'player' && ball.owner !== 'player') {
        if (target.repair <= 0) {
          target.hp -= energy * 0.106; // 0,08 × 1,32 (см. powderSpeed)
          if (target.hp <= 0) this.breakPlayerCannon(target);
        }
        Particles.debris(x, y, [80, 80, 80], 10);
      } else if (target.kind === 'ground') {
        Particles.debris(x, y, [190, 170, 120], 6);
      } else if (target.kind === 'rampart') {
        // Земля принимает ядро: только комья и пыль
        Particles.debris(x, y, [122, 104, 70], 10);
        Particles.smoke(x, y, 0, 1, 3);
      }
    }
    this.impacts.length = 0;
  },

  // ---------- Бомба ----------
  // Взрыв там, где бомба сейчас: доля k = 1 − d/R урона CFG.blast всему, что в радиусе R, и осколки
  explode(ball) {
    const X = CFG.blast, R = X.radius, bp = ball.body.getPosition(), x = bp.x, y = bp.y;
    const mass = ball.body.getMass();
    // Под водой (не в трюме): осколки медленнее (вода тормозит) и столб брызг
    const surf = Physics.waterY(x), under = y < surf && !this.insideHull({ x, y }, ball);
    ball.alive = false; ball.fuse = false;
    Physics.world.destroyBody(ball.body);
    this.shards(ball, x, y, mass, under);
    const share = d => Math.max(0, 1 - d / R);
    let hurt = false;
    for (const s of this.ships) {
      if (!s.alive || (s.ally && ball.owner === 'player')) continue;
      // Расстояние — до корпуса (в трюме — 0) или ближайшей доски корабля (мачты, декор)
      let d = this.distToBody(s.hull, x, y);
      for (const b of s.bricks) if (b.alive && d > 0) d = Math.min(d, this.distToBody(b.body, x, y));
      const k = share(d);
      if (k <= 0) continue;
      hurt = true;
      s.hp -= X.hull * k;
      this.loseCrew(s, X.hull * k, 'blast');
      // Пушки и колесо: осколки по каждой в радиусе
      const parts = s.cannons.filter(g => g.alive).map(g => ({ g, p: Entities.cannonWorld(s, g), kill: () => this.destroyShipGun(g, x, y) }));
      if (s.wheel && s.wheel.alive) parts.push({ g: s.wheel, p: s.hull.getWorldPoint(V(s.wheel.local.x, s.wheel.local.y)), kill: () => this.breakWheel(s.wheel, x, y) });
      for (const { g, p, kill } of parts) {
        const kg = share(Math.max(0, Math.hypot(p.x - x, p.y - y) - 0.3));
        if (kg <= 0) continue;
        g.hp -= X.gun * kg;
        if (g.hp <= 0) kill();
      }
      if (s.hp <= 0) this.killShip(s);
    }
    if (hurt && ball.owner === 'player' && !ball.fromFort && !ball.scored) { ball.scored = true; this.hits++; }
    // Доски и кирпичи: урон, разрыв соединений, толчок от центра
    for (const br of this.allBricks()) {
      if (!br.alive || br.tag === 'mast') continue;
      if (ball.owner === 'player' && br.owner && br.owner.ally) continue;
      const p = br.body.getPosition(), d = Math.hypot(p.x - x, p.y - y), k = share(d);
      if (k <= 0) continue;
      for (const j of [...br.joints]) if (Math.random() < k * X.joints) Physics.breakJoint(j);
      const n = d > 0.01 ? { x: (p.x - x) / d, y: (p.y - y) / d } : { x: 0, y: 1 };
      br.body.applyLinearImpulse(V(n.x * X.impulse * k, (n.y + 0.3) * X.impulse * k), p, true);
      this.damageBrick(br, X.brick * k);
    }
    if (under) {
      Particles.waterBlast(x, surf, surf - y);
      Sound.event('blast', { x, power: 0.7 });
      Sound.event('splash', { x, power: 1 });
    } else {
      Sound.event('blast', { x, power: 1 });
      Particles.blast(x, y);
    }
  },

  // Осколки: по одному на каждый угол CFG.blast.shardAngles вправо и столько же влево, квадратики массой shardMass × массы бомбы.
  // Это ядра типа shard — бьют всё, во что попадут, как обычные (в точность игрока не идут)
  shards(bomb, x, y, mass, under) {
    const X = CFG.blast, B = CFG.balls.shard, v = X.shardSpeed * (under ? X.shardSpeedWater : 1);
    const burst = { rolled: new Set() }; // общий для осколков одного взрыва (пробоина — один бросок на корабль)
    for (const side of [1, -1]) for (const deg of X.shardAngles) {
      const a = deg * Math.PI / 180, dx = side * Math.cos(a), dy = Math.sin(a);
      const off = bomb.B.radius + B.radius;
      const s = Entities.createBall('shard', bomb.owner, x + dx * off, y + dy * off, dx * v, dy * v,
        { mass: mass * X.shardMass });
      s.fromFort = bomb.fromFort;
      s.burst = burst;
      if (under) { s.inWater = s.wasWet = true; s.hits = 2; } // уже в воде: без всплеска на вылете, бьёт слабее
      this.balls.push(s);
    }
  },

  // Видна ли горящая трубка: подожжена ударом или ещё не бывала в воде; под водой искры не видно
  fuseVisible(b) {
    return b.fuse && !b.inWater && (b.fuseTimer != null || !b.wasWet);
  },

  // Расстояние от точки до фигур тела (по их AABB), 0 — внутри
  distToBody(body, x, y) {
    let best = Infinity;
    for (let f = body.getFixtureList(); f; f = f.getNext()) {
      if (f.isSensor()) continue;
      const a = f.getAABB(0);
      const dx = Math.max(a.lowerBound.x - x, 0, x - a.upperBound.x), dy = Math.max(a.lowerBound.y - y, 0, y - a.upperBound.y);
      best = Math.min(best, Math.hypot(dx, dy));
    }
    return best;
  },

  // Звук удара: по материалу цели, громкость — от энергии (≈ 400 Дж — полный заряд чугунным)
  impactSound(target, x, energy) {
    const k = target.kind, power = Math.sqrt(energy / 400);
    if (power < 0.15) return; // ядро катается по трюму или палубе — не стучим
    const name = k === 'brick' ? (target.owner === 'fortress' ? 'stone' : 'wood')
      : k === 'hull' || k === 'wheel' ? 'wood'
      : k === 'shipGun' || k === 'cannon' || k === 'fortGun' ? 'metal'
      : k === 'ground' || k === 'rampart' ? 'earth' : null;
    if (name) Sound.event(name, { x, power });
  },

  // ---------- Пушки крепости ----------
  destroyFortGun(gun) {
    if (!gun.alive) return;
    gun.alive = false;
    const p = gun.body.getPosition();
    Particles.debris(p.x, p.y, [60, 60, 60], 16);
    Particles.debris(p.x, p.y, [107, 74, 43], 8);
    Particles.smoke(p.x, p.y, 0, 1, 10);
    Physics.world.destroyBody(gun.body);
  },

  fortGunAI(gun, dt) {
    const F = CFG.fortGuns;
    // Упала вместе с кладкой — разбилась
    const a = gun.body.getAngle(), p = gun.body.getPosition();
    if (Math.abs(a) > F.fallTilt * Math.PI / 180 || p.y < gun.homeY - F.fallDrop) { this.destroyFortGun(gun); return; }

    gun.angle += (gun.targetAngle - gun.angle) * Math.min(1, dt * 4);
    gun.recoil = Math.max(0, gun.recoil - dt * 3);
    gun.reload -= dt;
    if (this.state !== 'play') return;

    if (gun.aimPending) {
      gun.aimPending.t -= dt;
      if (gun.aimPending.t > 0) return;
      const pv = Entities.fortGunPivot(gun);
      const ang = gun.angle + (Math.random() - 0.5) * 2 * F.aimError * Math.PI / 180;
      const L = F.barrelLength;
      const ball = this.fireBall('player', F.ball, pv.x + Math.cos(ang) * L, pv.y + Math.sin(ang) * L, ang, gun.aimPending.powder, undefined, 'support');
      ball.fromFort = true;
      Sound.event('fortShot', { x: pv.x, power: 0.8 });
      gun.recoil = 1;
      gun.aimPending = null;
      gun.reload = F.reload;
      return;
    }
    if (gun.reload > 0) return;

    // Цель — ближайший живой неразбитый корабль в пределах экрана; разбитый — если других нет
    let target = null, spare = null;
    for (const s of this.ships) {
      if (!s.alive || s.ally) continue;
      const sp = s.hull.getPosition();
      if (sp.x > CFG.world.width - 1) continue;
      if (sp.x - gun.body.getPosition().x > CFG.fortGuns.maxRange) continue; // далеко — не достанем
      if (s.routed) { if (!spare || sp.x < spare.hull.getPosition().x) spare = s; }
      else if (!target || sp.x < target.hull.getPosition().x) target = s;
    }
    target = target || spare;
    if (!target) { gun.reload = 0.5; return; }

    const pv = Entities.fortGunPivot(gun);
    const sp = target.hull.getPosition(), sv = target.hull.getLinearVelocity();
    // Подходящие заряды; берём случайный. Упреждение на ход корабля — по настройке.
    // Бой у ковша: дуги через сопку (оба корня), без упреждения
    let options = [];
    const k = this.dragK('support', F.ball);
    if (CFG.scene === 'harbour') options = this.aimOptions(pv, F.barrelLength, 1, { x: sp.x, y: sp.y + 0.2 },
      p => CFG.powderSpeed[p] * CFG.balls[F.ball].speedMul, 0.05, CFG.ships.highArcMax, k);
    else for (let powder = 1; powder <= MAX_POWDER; powder++) {
      const v = CFG.powderSpeed[powder];
      const aim = { x: sp.x, y: sp.y + 0.2 };
      let r = this.solveShot(pv, F.barrelLength, 1, aim, v, false, k);
      if (r && F.leadTarget) r = this.solveShot(pv, F.barrelLength, 1, { x: sp.x + sv.x * r.t, y: aim.y }, v, false, k);
      const th = r ? r.th : null;
      if (th !== null && th > -0.25 && th < 1.1) options.push({ powder, th });
    }
    if (options.length) {
      const pick = options[(Math.random() * options.length) | 0];
      gun.targetAngle = pick.th;
      gun.aimPending = { t: F.aimTime, powder: pick.powder };
      return;
    }
    gun.reload = 0.5; // не достаёт
  },

  // Пушка корабля выведена из строя и уходит в ремонт.
  destroyShipGun(gun, x, y) {
    gun.alive = false;
    gun.aimPending = null;
    gun.fixture.setSensor(true); // больше не мешает ядрам; масса корпуса не меняется
    // Команда чинит пушку: время ремонта = время перезарядки × repairMultiplier
    gun.repairTotal = this.gunReloadTime(gun.ship.T) * CFG.ships.repairMultiplier;
    gun.repair = gun.repairTotal;
    Particles.debris(x, y, [60, 60, 60], 14);
    Particles.smoke(x, y, 0, 1, 6);
  },

  // Колесо разбито навсегда: больше не ловит ядра, пароход теряет треть хода
  breakWheel(wheel, x, y) {
    wheel.alive = false;
    wheel.fixture.setSensor(true);
    Sound.event('crash', { x, power: 0.9 });
    Particles.debris(x, y, CFG.brick.wood.color, 16);
    Particles.smoke(x, y, 0, 1, 10);
  },

  // Колесо крутится по ходу корабля, из трубы идёт дым (пока колесо цело — машина работает)
  steamerEffects(s, dt) {
    const w = s.wheel, T = s.T;
    if (w.alive) w.angle += s.hull.getLinearVelocity().x / w.r * dt;
    if (!w.alive || Math.random() > dt * 5) return;
    const k = T.scale, top = s.hull.getWorldPoint(V(T.funnel.x * k, s.hh + T.funnel.h * k));
    Particles.spawn({ type: 'smoke', x: top.x, y: top.y, vx: 0.6 + Math.random() * 0.4, vy: 0.8 + Math.random() * 0.5,
      g: 0.2, size: 0.15 + Math.random() * 0.15, grow: 0.8 + Math.random() * 0.5, tau: 2, life: 4 + Math.random() * 1.5, max: 5.5,
      drag: 0.8, lift: 0.25, color: [105, 102, 98] });
  },

  // Корабль в воде (только частицы): пенный след за кормой и брызги у носа на ходу, взбитая вода у колеса,
  // пузыри и пена над тонущим. «Нос» — по направлению движения (разбитый уходит кормой вперёд)
  waterEffects(s, dt) {
    const pos = s.hull.getPosition(), v = s.hull.getLinearVelocity(), sp = Math.abs(v.x), dir = Math.sign(v.x) || 1;
    const half = s.halfWidthAt(0);
    if (s.alive && sp > 0.12) {
      // След: пена позади, у ватерлинии; остаётся на месте и тает
      if (Math.random() < dt * 18 * sp) {
        const x = pos.x - dir * (half + 0.1 + Math.random() * 0.3);
        Particles.spawn({ type: 'foam', x, y: Physics.waterY(x), g: 0, size: 0.1, grow: 0.35 + 0.3 * sp + Math.random() * 0.25,
          life: 2.5 + Math.random() * 2, max: 4.5, wake: true });
      }
      // Брызги у носа
      if (Math.random() < dt * 28 * sp) {
        const x = pos.x + dir * (half + 0.05);
        Particles.spawn({ type: 'drop', x, y: Physics.waterY(x) + 0.03, vx: dir * (0.4 + Math.random() * 0.8) + v.x,
          vy: 1 + Math.random() * 2 * sp, size: 0.05 + Math.random() * 0.05, life: 0.7, max: 0.7, color: [235, 247, 255] });
      }
    }
    // Колесо парохода: бьёт по воде, пока цело и машина работает
    const w = s.wheel;
    if (s.alive && w && w.alive && sp > 0.05) {
      const c = s.hull.getWorldPoint(V(w.local.x, w.local.y)), bottom = c.y - w.r, surf = Physics.waterY(c.x);
      if (bottom < surf + 0.35 && Math.random() < dt * 45 * Math.min(1, sp + 0.3)) { // лопасти достают до воды
        const x = c.x + (Math.random() - 0.5) * w.r * 1.2;
        Particles.spawn({ type: 'drop', x, y: surf + 0.02, vx: -dir * (0.5 + Math.random() * 1.5) + v.x,
          vy: 1.5 + Math.random() * 2.5, size: 0.05 + Math.random() * 0.06, life: 0.8, max: 0.8, color: [238, 248, 255] });
      }
      if (Math.random() < dt * 7) {
        const x = c.x - dir * Math.random() * w.r * 1.5;
        Particles.spawn({ type: 'foam', x, y: Physics.waterY(x), g: 0, size: 0.15, grow: 0.4 + Math.random() * 0.3,
          life: 2 + Math.random() * 1.5, max: 3.5, wake: true });
      }
    }
    // Тонущий: пузыри поднимаются из корпуса, сверху — пена; первые ~12 с
    if (!s.alive && s.deadTime < 12) {
      const k = Math.max(0, 1 - s.deadTime / 12);
      if (Math.random() < dt * 25 * k) {
        const x = pos.x + (Math.random() - 0.5) * 2 * half, surf = Physics.waterY(x);
        const y = Math.min(surf - 0.05, pos.y + (Math.random() - 0.3) * s.hh);
        Particles.spawn({ type: 'bubble', x, y, g: 0, vx: 0, vy: 0.5 + Math.random() * 0.6, size: 0.03 + Math.random() * 0.05,
          life: 4, max: 4, ph: Math.random() * 6.28 });
      }
      if (Math.random() < dt * 7 * k) {
        const x = pos.x + (Math.random() - 0.5) * 2.4 * half;
        Particles.spawn({ type: 'foam', x, y: Physics.waterY(x), g: 0, size: 0.2, grow: 0.5 + Math.random() * 0.5,
          life: 3 + Math.random() * 2, max: 5, wake: true });
      }
    }
  },

  // ---------- Пожар ----------
  // Очаг в точке (x, y) мира: рядом с существующим — усиливает его, иначе новый (не больше maxFires)
  ignite(ship, x, y, power) {
    const F = CFG.fire, l = ship.hull.getLocalPoint(V(x, y));
    const p = { x: Math.max(-ship.halfWidthAt(ship.hh), Math.min(ship.halfWidthAt(ship.hh), l.x)),
      y: Math.max(-ship.hh * 0.5, Math.min(ship.hh + 0.3, l.y)) };
    let near = null, best = Infinity;
    for (const f of ship.fires) { const d = Math.hypot(f.x - p.x, f.y - p.y); if (d < best) { best = d; near = f; } }
    if (near && (best < 1 || ship.fires.length >= F.maxFires)) near.power = Math.min(1, near.power + power);
    else {
      ship.fires.push({ x: p.x, y: p.y, power: Math.min(1, power) });
      Sound.event('ignite', { x, power: 0.8 });
    }
  },

  // Огонь растёт, команда тушит; горят корпус и доски рядом. Под водой очаг гаснет.
  updateFire(s, dt) {
    if (!s.fires.length) return;
    const F = CFG.fire;
    for (const f of s.fires) {
      const w = s.hull.getWorldPoint(V(f.x, f.y));
      if (w.y < Physics.waterY(w.x)) { f.power = 0; Particles.smoke(w.x, w.y + 0.2, 0, 1, 3); continue; }
      if (s.alive) {
        f.power = Math.min(1, f.power + (F.growth - F.extinguish * s.crew) * dt);
        if (f.power <= 0) continue;
        const burn = F.burnDps * f.power * dt;
        s.hp -= burn;
        this.loseCrew(s, burn, 'fire');
        for (const b of s.bricks) {
          if (!b.alive) continue;
          const bp = b.body.getPosition();
          if (Math.hypot(bp.x - w.x, bp.y - w.y) < F.radius) this.damageBrick(b, F.burnBrick * f.power * dt);
        }
      } else f.power -= dt * 0.08; // мёртвый корабль догорает, пока не уйдёт под воду
      this.flameParticles(w, f.power, dt);
    }
    s.fires = s.fires.filter(f => f.power > 0);
    if (s.alive && s.hp <= 0) this.killShip(s);
  },

  // Пожар: языки пламени (чем сильнее очаг, тем чаще, крупнее и шире), искры и дым; клонится по ветру
  flameParticles(w, power, dt) {
    const wind = CFG.weather.wind || 0;
    if (Math.random() < dt * 40 * power) Particles.spawn({ type: 'flame', x: w.x + (Math.random() - 0.5) * 0.6 * (0.6 + power), y: w.y - 0.05,
      vx: wind * 0.5 + (Math.random() - 0.5) * 0.4, vy: 1 + Math.random() * 1.2 * (0.5 + power), g: 0,
      size: (0.14 + Math.random() * 0.12) * (0.6 + power * 0.8), life: 0.35 + Math.random() * 0.35, max: 0.7 });
    if (Math.random() < dt * 6 * power) Particles.spawn({ type: 'ember', x: w.x + (Math.random() - 0.5) * 0.6, y: w.y + 0.3,
      vx: wind * 0.6 + (Math.random() - 0.5), vy: 1.5 + Math.random() * 2, g: 0, size: 0.035 + Math.random() * 0.03,
      life: 1 + Math.random() * 1.2, max: 2.2 });
    if (Math.random() < dt * 8 * power) Particles.spawn({ type: 'smoke', x: w.x, y: w.y + 0.5, vx: 0.3 + Math.random() * 0.4,
      vy: 0.8 + Math.random() * 0.6, g: 0.2, size: 0.2 + Math.random() * 0.25, grow: (0.9 + Math.random() * 0.5) * (0.7 + power * 0.5), tau: 1.5,
      life: 3 + Math.random() * 1.5, max: 4.5, drag: 1, lift: 0.35, color: [60, 55, 50] });
  },

  // Доля скорости корабля с учётом повреждений движителей
  speedFactor(s) {
    const C = CFG.ships;
    if (!s.wheel) return C.mastBrokenSpeed + (1 - C.mastBrokenSpeed) * s.sailFrac;
    return 1 - C.propulsionLoss * ((1 - s.sailFrac) + (s.wheel.alive ? 0 : 1));
  },

  // Время перезарядки корабельной пушки — середина интервала fireDelay
  gunReloadTime(T) {
    return (T.fireDelay[0] + T.fireDelay[1]) / 2;
  },

  repairGun(ship, gun, dt) {
    gun.repair -= dt * ship.crew; // меньше команды — дольше чинят
    if (gun.repair > 0) {
      // Искры от работы ремонтников
      if (Math.random() < dt * 7) {
        const cw = Entities.cannonWorld(ship, gun);
        Particles.spawn({ type: 'spark', x: cw.x + (Math.random() - 0.5) * 0.4, y: cw.y, vx: (Math.random() - 0.5) * 2,
          vy: 1 + Math.random() * 2, g: -9.8, size: 0.05, life: 0.3, max: 0.3, color: [255, 210, 120] });
      }
      return;
    }
    gun.alive = true;
    gun.hp = gun.maxHp;
    gun.repair = 0;
    gun.fixture.setSensor(false);
    gun.fireTimer = 1 + Math.random(); // сразу после ремонта — короткая пауза и снова в бой
  },

  damageBrick(brick, dmg) {
    brick.hp -= dmg;
    if (brick.hp <= 0) this.destroyBrick(brick);
  },

  destroyBrick(brick) {
    if (!brick.alive) return;
    brick.alive = false;
    const p = brick.body.getPosition();
    Particles.debris(p.x, p.y, brick.material.color, 12);
    for (const j of [...brick.joints]) Physics.breakJoint(j);
    Physics.world.destroyBody(brick.body);
  },

  // Удар расшатывает кладку вокруг: рвутся соединения в радиусе, зависящем от энергии
  shockwave(x, y, energy) {
    const W = CFG.brick.shockwave;
    const radius = Math.min(W.maxRadius, Math.sqrt(energy) * W.radiusPerSqrtJ);
    if (radius < 0.3) return;
    const all = this.allBricks();
    for (const br of all) {
      if (!br.alive) continue;
      if (br.tag === 'mast') continue; // мачту ломает только прямое попадание
      const p = br.body.getPosition();
      const d = Math.hypot(p.x - x, p.y - y);
      if (d > radius) continue;
      const chance = 1 - d / radius;
      for (const j of [...br.joints]) if (Math.random() < chance * W.breakChance) Physics.breakJoint(j);
      // Небольшой урон соседям
      if (d > 0.3) this.damageBrick(br, energy * CFG.brick.damagePerJoule * 0.15 * chance);
    }
  },

  allBricks() {
    const out = this.fortress.slice();
    for (const s of this.ships) out.push(...s.bricks);
    return out;
  },

  killShip(ship) {
    if (!ship.alive) return;
    ship.alive = false;
    ship.hp = 0;
    ship.deadTime = 0;
    ship.deadAt = this.time;
    // Разбитый корпус даёт течь в днище — её уже не заделают (людей у борта нет)
    const n = CFG.flood.wreck.holes, bw = ship.halfWidthAt(-ship.hh);
    for (let k = 0; k < n; k++) {
      const lx = n > 1 ? bw * 0.7 * (2 * k / (n - 1) - 1) : 0;
      ship.leaks.push({ x: lx, y: -ship.hh + 0.05, left: Infinity, flow: 0, mul: CFG.flood.wreck.flowMul, wreck: true });
    }
    if (ship.ally) {
      if (ship.key && !this.keyLost) this.keyLost = ship;
    } else {
      this.sunk++;
      this.sunkTypes[ship.type] = (this.sunkTypes[ship.type] || 0) + 1;
    }
    Sound.event('sink', { x: ship.hull.getPosition().x });
    // Надстройка разваливается
    for (const br of ship.bricks) for (const j of [...br.joints]) if (Math.random() < 0.5) Physics.breakJoint(j);
  },

  // ---------- Стрельба ----------
  // acc — множители разброса { angle, speed } (у пушки игрока — от прокачки точности)
  // side — чьё сопротивление воздуха (CFG.airDrag): 'player' | 'support' | 'enemy'
  fireBall(owner, typeKey, x, y, angle, powder, acc = { angle: 1, speed: 1 }, side = owner === 'player' ? 'player' : 'enemy') {
    const B = CFG.balls[typeKey];
    // Разброс: ядро неровное, порох горит неодинаково. Сумма двух случайных — чаще ближе к центру.
    const r = () => Math.random() + Math.random() - 1; // от -1 до 1
    angle += r() * B.spread * acc.angle * Math.PI / 180;
    const v = CFG.powderSpeed[powder] * B.speedMul * (1 + r() * B.speedSpread * acc.speed);
    const dx = Math.cos(angle), dy = Math.sin(angle);
    const ball = Entities.createBall(typeKey, owner, x, y, dx * v, dy * v);
    ball.drag = this.dragK(side, typeKey);
    this.balls.push(ball);
    Particles.gunSmoke(x, y, dx, dy, powder);
    return ball;
  },

  // Пушка игрока разбита: не стреляет, пока расчёт её не починит
  breakPlayerCannon(c) {
    c.hp = 0;
    c.repairTotal = CFG.playerCannon.repairTime ?? CFG.balls.iron.reload * CFG.ships.repairMultiplier;
    c.repair = c.repairTotal;
    Particles.smoke(c.pivot.x, c.pivot.y, 0, 1, 12);
  },

  // Хватает ли пороха на выстрел с выбранным зарядом
  canAffordShot() {
    return this.powder >= this.cannon.powder;
  },

  // Разброс пушки игрока: прокачка задаёт его для чугунного ядра, остальные — в той же пропорции
  playerAccuracy() {
    const pc = CFG.playerCannon, I = CFG.balls.iron;
    return { angle: pc.spread / I.spread, speed: pc.speedSpread / I.speedSpread };
  },

  // Сколько ядер этого типа можно выпустить (Infinity — чугунное)
  ammoLeft(type) {
    return type === 'iron' ? Infinity : this.ammo[type] || 0;
  },

  // Типы ядер, которыми можно стрелять сейчас: чугунное и покупные, пока не кончились
  ballTypes() {
    return ['iron', ...Object.keys(AMMO).filter(t => this.ammoLeft(t) > 0)];
  },

  // Следующий тип ядра (Q): по кругу среди доступных
  cycleBall() {
    const list = this.ballTypes(), c = this.cannon;
    c.ballType = list[(list.indexOf(c.ballType) + 1) % list.length];
  },

  playerFire() {
    const c = this.cannon;
    if (this.state !== 'play' || c.reload > 0 || c.hp <= 0) return;
    if (!this.canAffordShot()) { Sound.event('empty'); return; } // мало пороха — не стреляем, заряд не урезаем
    if (this.ammoLeft(c.ballType) <= 0) c.ballType = 'iron';
    this.powder -= c.powder;
    this.powderSpent += c.powder;
    this.shots++;
    const a = c.angle * Math.PI / 180;
    const L = CFG.playerCannon.barrelLength;
    const type = c.ballType;
    this.fireBall('player', type, c.pivot.x + Math.cos(a) * L, c.pivot.y + Math.sin(a) * L, a, c.powder, this.playerAccuracy());
    Sound.event('shot', { x: c.pivot.x, power: c.powder / MAX_POWDER });
    if (type !== 'iron') {
      this.ammo[type]--;
      if (this.ammoGift[type] > 0) this.ammoGift[type]--;
      else if (this.onAmmoSpent) this.onAmmoSpent(type);
      if (this.ammo[type] <= 0) c.ballType = 'iron'; // кончились — дальше чугунными
    }
    c.reload = CFG.balls[type].reload;
    c.recoil = 1;
  },

  // Коэффициент сопротивления воздуха (1/м) для стороны ('player' | 'support' | 'enemy') и типа ядра
  dragK(side, typeKey) {
    const type = CFG.balls[typeKey];
    if (!type) return 0;
    return (CFG.airDrag?.[side] || 0) * (type.dragMul ?? 1);
  },

  // Полёт ядра с сопротивлением воздуха a = −k·|v|·v (k, 1/м; k = 0 — парабола): шаг CFG.world.step,
  // порядок как у planck — сила от скорости в начале шага, затем скорость → позиция.
  // visit(x, y, vx, vy, t) после каждого шага; вернул true — стоп. Возвращает последнее состояние
  flyArc(x, y, vx, vy, k, visit, maxT = 8) {
    const dt = CFG.world.step, g = CFG.world.gravity;
    let t = 0;
    while (t < maxT) {
      const s = Math.hypot(vx, vy);
      vx -= k * s * vx * dt;
      vy -= (g + k * s * vy) * dt;
      x += vx * dt; y += vy * dt; t += dt;
      if (visit(x, y, vx, vy, t)) break;
    }
    return { x, y, vx, vy, t };
  },

  // Угол возвышения и время полёта от дула до x цели: { th, t } или null (не достаёт).
  // Баллистика с сопротивлением воздуха (k, 1/м); k = 0 — парабола (аналитика solveFromMuzzle).
  // При k > 0 — численно: h(θ) — высота ядра на x цели минус высота цели. Перебор θ от −0,5 до 1,5 рад
  // шагом 0,05 находит угол наибольшей дальности θm (наибольшее h); корень ищется бисекцией (12 итераций)
  // между соседними узлами со сменой знака на своей ветви: низкий — левее θm, навесной — правее,
  // так корни не перескакивают друг на друга у предела дальности. «Не долетело» считается как h < 0
  solveShot(pivot, L, dir, target, v, high = false, k = 0) {
    if (k === 0) {
      const th = this.solveFromMuzzle(pivot, L, dir, target, v, high);
      if (th === null) return null;
      const mx = pivot.x + dir * Math.cos(th) * L;
      return { th, t: dir * (target.x - mx) / (v * Math.cos(th)) };
    }
    const seabed = CFG.water.seabedY;
    // Полёт из дула под углом th: { h, t } или null (упало ниже дна или кончилось время до x цели)
    const err = th => {
      const c = Math.cos(th), sn = Math.sin(th);
      const x0 = pivot.x + dir * c * L, y0 = pivot.y + sn * L;
      if (dir * (x0 - target.x) >= 0) return { h: y0 - target.y, t: 0 };
      let px = x0, py = y0, pt = 0, res = null;
      this.flyArc(x0, y0, dir * c * v, sn * v, k, (x, y, vx, vy, t) => {
        if (dir * (x - target.x) >= 0) {
          const f = (target.x - px) / (x - px);
          res = { h: py + (y - py) * f - target.y, t: pt + (t - pt) * f };
          return true;
        }
        if (y < seabed) return true;
        px = x; py = y; pt = t;
        return false;
      });
      return res;
    };
    const TH0 = -0.5, STEP = 0.05, N = 40;
    const nodes = [];
    let im = -1;
    for (let i = 0; i <= N; i++) {
      const r = err(TH0 + i * STEP);
      nodes.push(r);
      if (r && (im < 0 || r.h > nodes[im].h)) im = i;
    }
    if (im < 0 || nodes[im].h < 0) return null;
    const neg = r => !r || r.h < 0;
    // Ближайший к θm узел своей ветви с h < 0; пара (a — h < 0, b — h ≥ 0)
    let a = -1, b = -1;
    if (!high) {
      for (let i = im - 1; i >= 0; i--) if (neg(nodes[i])) { a = i; b = i + 1; break; }
    } else {
      for (let i = im + 1; i <= N; i++) if (neg(nodes[i])) { a = i; b = i - 1; break; }
    }
    if (a < 0) return null;
    let ta = TH0 + a * STEP, tb = TH0 + b * STEP, rb = nodes[b];
    for (let it = 0; it < 12; it++) {
      const tm = (ta + tb) / 2, r = err(tm);
      if (neg(r)) ta = tm; else { tb = tm; rb = r; }
    }
    // Последняя точка с h ≥ 0 — ближе всего к корню сверху; уточняем серединой отрезка
    const tm = (ta + tb) / 2, r = err(tm);
    return r ? { th: tm, t: r.t } : { th: tb, t: rb.t };
  },

  // Решение баллистической задачи: угол возвышения для попадания в цель
  // (по умолчанию — низкая траектория, high — навесная).
  // Угол возвышения с учётом того, что ядро стартует из дула (на расстоянии L от оси).
  // dir: +1 — стрельба вправо, -1 — влево. Несколько итераций сходятся быстро.
  // Баллистика с сопротивлением воздуха (k, 1/м); k = 0 — парабола (k > 0 — численно, solveShot)
  solveFromMuzzle(pivot, L, dir, target, v, high = false, k = 0) {
    if (k > 0) return this.solveShot(pivot, L, dir, target, v, high, k)?.th ?? null;
    let th = this.solveAngle(dir * (target.x - pivot.x), target.y - pivot.y, v, high);
    for (let i = 0; i < 4 && th !== null; i++) {
      const mx = pivot.x + dir * Math.cos(th) * L, my = pivot.y + Math.sin(th) * L;
      th = this.solveAngle(dir * (target.x - mx), target.y - my, v, high);
    }
    return th;
  },

  solveAngle(dx, dy, v, high = false) {
    const g = CFG.world.gravity;
    const v2 = v * v;
    const disc = v2 * v2 - g * (g * dx * dx + 2 * dy * v2);
    if (disc < 0) return null;
    return Math.atan2(v2 + (high ? 1 : -1) * Math.sqrt(disc), g * dx);
  },

  // Дуга из дула (угол th, скорость v, dir ±1) проходит над рельефом до цели: точки через 0,25 м по x
  // выше земли на clear м (вода не мешает — ядро падает в неё только у цели).
  // Баллистика с сопротивлением воздуха (k, 1/м); k = 0 — парабола, k > 0 — точки шагов flyArc
  arcClears(pivot, L, dir, th, v, target, clear = 0.3, k = 0) {
    const g = CFG.world.gravity, c = Math.cos(th), t = Math.tan(th);
    const x0 = pivot.x + dir * c * L, y0 = pivot.y + Math.sin(th) * L;
    const span = dir * (target.x - x0);
    if (k > 0) {
      let ok = false;
      this.flyArc(x0, y0, dir * c * v, Math.sin(th) * v, k, (x, y) => {
        if (dir * (x - x0) >= span - 0.5) { ok = true; return true; }
        return y < Entities.groundY(x) + clear;
      });
      return ok;
    }
    for (let d = 0.25; d < span - 0.5; d += 0.25) {
      const y = y0 + t * d - g * d * d / (2 * v * v * c * c);
      if (y < Entities.groundY(x0 + dir * d) + clear) return false;
    }
    return true;
  },

  // Все годные дуги на цель: заряды 1…MAX_POWDER, оба корня; угол в (minTh, maxTh), дуга над рельефом.
  // speed(p) — скорость ядра на заряде p; t — время полёта от дула до x цели.
  // Баллистика с сопротивлением воздуха (k, 1/м); k = 0 — парабола
  aimOptions(pivot, L, dir, target, speed, minTh, maxTh, k = 0) {
    const out = [];
    for (let p = 1; p <= MAX_POWDER; p++) {
      const v = speed(p);
      for (const high of [false, true]) {
        const sol = this.solveShot(pivot, L, dir, target, v, high, k);
        if (!sol) continue;
        const th = sol.th;
        if (th <= minTh || th >= maxTh) continue;
        if (out.some(o => o.powder === p && Math.abs(o.th - th) < 0.01)) continue; // корни совпали
        if (this.arcClears(pivot, L, dir, th, v, target, 0.3, k)) out.push({ powder: p, th, high, t: sol.t });
      }
    }
    return out;
  },

  shipAI(ship, dt) {
    for (const gun of ship.cannons) if (!gun.alive) this.repairGun(ship, gun, dt);
    // Отходит (разбит, ушёл по сроку или бой кончен) — не стреляет; ремонт идёт
    if (ship.retreat) { for (const gun of ship.cannons) gun.aimPending = null; return; }
    if (ship.hull.getPosition().x > CFG.world.width - 2) return; // ещё за краем экрана
    for (const gun of ship.cannons) if (gun.alive) this.gunAI(ship, gun, dt);
  },

  gunAI(ship, gun, dt) {
    const T = ship.T;
    // Плавно поворачиваем ствол к нужному углу (относительно корпуса)
    gun.barrelRel += (gun.barrelTarget - gun.barrelRel) * Math.min(1, dt * 3);
    gun.recoil = Math.max(0, gun.recoil - dt * 2);

    if (gun.aimPending) {
      gun.aimPending.t -= dt;
      if (gun.aimPending.t <= 0) {
        // Стреляем под тем углом к корпусу, что выставили — но корпус уже качнулся
        const cw = Entities.cannonWorld(ship, gun);
        const err = (Math.random() - 0.5) * 2 * T.aimError * Math.PI / 180;
        const a = cw.angle + err;
        const L = 1.0 * T.scale;
        this.fireBall(ship, 'iron', cw.x + Math.cos(a) * L, cw.y + Math.sin(a) * L, a, gun.aimPending.powder);
        Sound.event('enemyShot', { x: cw.x, power: 0.6 + 0.4 * gun.aimPending.powder / MAX_POWDER });
        gun.recoil = 1;
        gun.aimPending = null;
        gun.fireTimer = T.fireDelay[0] + Math.random() * (T.fireDelay[1] - T.fireDelay[0]);
      }
      return;
    }

    gun.fireTimer -= dt;
    if (gun.fireTimer > 0) return;

    const k = this.dragK('enemy', 'iron');
    if (CFG.scene === 'harbour') {
      // Цель — свой корабль по весам aimWeight, точка — палуба со случайным сдвигом вдоль корпуса
      const alive = this.allies.filter(s => s.alive);
      if (!alive.length) { gun.fireTimer = 1; return; }
      let r = Math.random() * alive.reduce((a, s) => a + s.aimWeight, 0), pickShip = alive[0];
      for (const s of alive) { r -= s.aimWeight; if (r <= 0) { pickShip = s; break; } }
      const half = pickShip.halfWidthAt(pickShip.hh);
      const tp = pickShip.hull.getWorldPoint(V((Math.random() * 2 - 1) * 0.6 * half, pickShip.hh));
      const cw = Entities.cannonWorld(ship, gun), L = 1.0 * T.scale;
      const options = this.aimOptions(cw, L, -1, { x: tp.x, y: tp.y }, p => CFG.powderSpeed[p], 0.05, CFG.ships.highArcMax, k);
      if (!options.length) { gun.fireTimer = 1; return; }
      const pick = options[(Math.random() * options.length) | 0];
      gun.barrelTarget = (Math.PI - pick.th) - ship.hull.getAngle();
      gun.aimPending = { t: CFG.ships.aimToFire, powder: pick.powder };
      return;
    }

    // Выбор цели: пушка игрока, пушка крепости или случайный кирпич крепости
    let target;
    const standing = this.fortress.filter(b => b.alive);
    const fortGuns = this.fortGuns.filter(g => g.alive);
    const roll = Math.random();
    if (roll < 0.4 || standing.length === 0) target = { x: this.cannon.pivot.x, y: this.cannon.pivot.y - 0.2 };
    else if (roll < 0.6 && fortGuns.length) { const g = fortGuns[(Math.random() * fortGuns.length) | 0].body.getPosition(); target = { x: g.x, y: g.y }; }
    else { const b = standing[(Math.random() * standing.length) | 0].body.getPosition(); target = { x: b.x, y: b.y }; }

    const cw = Entities.cannonWorld(ship, gun);
    const L = 1.0 * T.scale; // ядро вылетает из дула, а не из оси пушки
    // Подходящие заряды; враг предпочитает самые сильные (настильный, мощный выстрел)
    const options = [];
    for (let powder = 1; powder <= MAX_POWDER; powder++) {
      const th = this.solveFromMuzzle(cw, L, -1, target, CFG.powderSpeed[powder], false, k);
      if (th !== null && th > 0.05 && th < 1.1) options.push({ powder, th });
    }
    if (options.length) {
      const top = options.slice(-2);
      const pick = top[(Math.random() * top.length) | 0];
      gun.barrelTarget = (Math.PI - pick.th) - ship.hull.getAngle();
      gun.aimPending = { t: CFG.ships.aimToFire, powder: pick.powder };
      return;
    }
    gun.fireTimer = 1; // не достаёт — подождём, пока подплывёт
  },

  // ---------- Обновление ----------
  step(dt) {
    if (this.state === 'play') this.time += dt;
    Physics.time += dt;

    // Появление кораблей
    const lvl = CFG.fleet;
    while (this.spawnIndex < lvl.length && this.time >= lvl[this.spawnIndex].t) {
      const e = lvl[this.spawnIndex++];
      this.ships.push(Entities.createShip(e.type, e.x0 ?? CFG.world.width + 6, e.stopX, e));
    }

    // Пушка игрока
    const c = this.cannon, pc = CFG.playerCannon;
    Entities.updateCannonPivot(c);
    if (this.state === 'play' && c.hp > 0) {
      if (this.keys.ArrowUp || this.keys.KeyW) c.angle = Math.min(pc.maxAngle, c.angle + pc.turnSpeed * dt);
      if (this.keys.ArrowDown || this.keys.KeyS) c.angle = Math.max(pc.minAngle, c.angle - pc.turnSpeed * dt);
    }
    c.reload = Math.max(0, c.reload - dt);
    c.recoil = Math.max(0, c.recoil - dt * 3);
    if (c.repair > 0) {
      c.repair -= dt;
      if (Math.random() < dt * 5) Particles.spawn({ type: 'spark', x: c.pivot.x + (Math.random() - 0.5) * 0.8, y: c.pivot.y,
        vx: (Math.random() - 0.5) * 2, vy: 1 + Math.random() * 2, g: -9.8, size: 0.06, life: 0.3, max: 0.3, color: [255, 210, 120] });
      if (c.repair <= 0) { c.repair = 0; c.hp = c.maxHp; Sound.event('repaired'); }
    }

    // Подвоз пороха: 1 мешок раз в resupplyEvery секунд, пока склад не полон
    const PS = CFG.powderStore;
    if (PS.resupply !== false && this.powder < PS.capacity) {
      this.powderTimer += dt;
      if (this.powderTimer >= PS.resupplyEvery) { this.powderTimer -= PS.resupplyEvery; this.powder++; }
    } else this.powderTimer = 0;

    // Пушки крепости
    for (const g of this.fortGuns) if (g.alive) this.fortGunAI(g, dt);

    // Корабли: плавучесть, ход, ИИ
    for (const s of this.ships) {
      if (s.removed) continue;
      let mul = 1;
      if (!s.alive) {
        s.deadTime += dt; // тонет от воды в трюме (течь в днище — killShip), плавучесть не урезается
      } else {
        mul = 0.85 + 0.15 * (s.hp / s.maxHp); // пробоины — корабль садится ниже
      }
      if (s.alive) this.updateShipDamage(s);
      if (s.alive && s.wheel) this.steamerEffects(s, dt);
      this.waterEffects(s, dt);
      this.updateFire(s, dt);
      const sub = Physics.applyBuoyancyPoints(s.hull, s.points, s.cellH, mul);
      this.updateFlooding(s, dt);
      if (s.alive && sub > 0) {
        const v = s.hull.getLinearVelocity();
        const x = s.hull.getPosition().x;
        const speed = s.T.speed * s.speedMul * this.speedFactor(s);
        // Отход — разбит, вышел срок (leaveAt) или бой на удержание кончен
        const targetV = s.ally ? Math.max(-0.3, Math.min(0.3, (s.stopX - x) * 0.5))
          : s.retreat ? speed : x > s.stopX ? -speed : 0;
        // Тяга: компенсируем сопротивление воды на целевой скорости + подруливаем к ней
        const dragAtTarget = targetV * CFG.water.dragX * sub * CFG.water.density;
        s.hull.applyForceToCenter(V((targetV - v.x) * s.hull.getMass() * 3 + dragAtTarget, 0), true);
        if (this.state === 'play') this.shipAI(s, dt);
      }
      // Время корабля вышло (leaveAt) — разворачивается и уходит
      if (s.alive && s.leaveAt !== null && this.time >= s.leaveAt && this.state === 'play') s.retreat = true;
      if (s.retreat && s.alive && this.shipLeftEdge(s) > CFG.world.width) { // скрылся за правым краем целиком
        if (s.routed) { this.routed++; this.routedTypes[s.type] = (this.routedTypes[s.type] || 0) + 1; }
        else if (this.state === 'play') this.escaped++;
        this.removeShip(s);
      }
      // Убираем, когда лёг на дно (тонет ~25–30 с); 45 с — на случай, если сел на склон
      if (!s.alive && (s.deadTime > 45 || s.hull.getPosition().y < CFG.water.seabedY + 1.2 && s.deadTime > 6)) {
        this.removeShip(s);
      }
    }

    // Плавучесть и уборка кирпичей
    for (const br of this.allBricks()) {
      if (!br.alive) continue;
      if (this.insideHull(br.body.getPosition())) continue; // лежит в трюме — сухо
      const inWater = Physics.applyBuoyancySimple(br.body, br.w * br.h, br.h / 2);
      if (inWater) {
        br.wet = (br.wet || 0) + dt;
        const p = br.body.getPosition();
        if ((br.wet > 8 && p.y < CFG.water.level - 2) || br.wet > 25) this.destroyBrickQuiet(br);
      }
      if (br.body.getPosition().y < CFG.water.seabedY - 3) this.destroyBrickQuiet(br);
    }

    // Ядра
    for (const b of this.balls) {
      if (!b.alive) continue;
      b.age += dt;
      const p = b.body.getPosition(), v = b.body.getLinearVelocity();
      const surf = Physics.waterY(p.x);
      // Ядро в трюме корабля — сухое и остаётся там (утяжеляет корабль)
      // Трюм «свой» держится, пока ядро в нём: проходящий корабль, перекрывший этот, его не перехватывает
      const inHold = (b.holdShip && !b.holdShip.removed && this.inHullOf(b.holdShip, p)) ? b.holdShip : this.insideHull(p, b);
      b.holdShip = inHold;
      const inWater = !inHold && p.y < surf;
      if (inWater && !b.inWater) {
        if (!b.wasWet) b.hits += 2; // в воде ядро теряет силу
        b.wasWet = true;
        Particles.splash(p.x, surf, Math.abs(v.y), v.x, v.y);
        Sound.event('splash', { x: p.x, power: Math.abs(v.y) / 14 });
        if (b.heat > 0) { b.heat = 0; Particles.smoke(p.x, surf, 0, 1, 5); } // калёное шипит и гаснет
      }
      // Пузырьковый след ядра под водой (только частицы)
      if (inWater && Math.random() < dt * 14 * Math.min(1, Math.hypot(v.x, v.y) / 2)) Particles.spawn({ type: 'bubble',
        x: p.x + (Math.random() - 0.5) * b.B.radius, y: p.y + b.B.radius, g: 0, vx: 0, vy: 0.4 + Math.random() * 0.4,
        size: 0.025 + Math.random() * 0.03, life: 3, max: 3, ph: Math.random() * 6.28 });
      if (b.heat > 0) {
        b.heat = Math.max(0, b.heat - dt / CFG.fire.heatTime);
        // Калёное ядро в трюме поджигает корабль изнутри, пока не остынет
        if (inHold && inHold.alive) this.ignite(inHold, p.x, p.y, CFG.fire.holdFeed * b.heat * dt);
      }
      // Трубка подожжена ударом — бомба рвётся, где окажется через delay (если не упала в воду)
      if (b.fuse && b.fuseTimer != null && (b.fuseTimer -= dt) <= 0) { this.explode(b); continue; }
      if (this.fuseVisible(b) && Math.random() < dt * 20) Particles.spawn({ type: 'spark', x: p.x, y: p.y + b.B.radius, vx: (Math.random() - 0.5) * 1.5,
        vy: 0.5 + Math.random(), g: -4, size: 0.04, life: 0.2, max: 0.2, color: [255, 200, 90] });
      // Команда выбрасывает ядра из трюма: работа идёт × доля команды; последние fade с масса плавно падает (без рывка корпуса), потом ядро исчезает
      if (inHold && inHold.alive) b.jettison = (b.jettison || 0) + dt * inHold.crew;
      const J = CFG.ships.jettison;
      if (b.jettison != null && b.jettison >= J.time - J.fade) {
        if (b.jettison >= J.time) {
          b.alive = false;
          Physics.world.destroyBody(b.body);
          continue;
        }
        if (!b.baseMass) {
          const md = { mass: 0, center: V(0, 0), I: 0 };
          b.body.getMassData(md);
          b.baseMass = { mass: md.mass, center: V(md.center.x, md.center.y), I: md.I };
        }
        const k = Math.max(J.minMass, (J.time - b.jettison) / J.fade);
        b.fade = k;
        b.body.setMassData({ mass: b.baseMass.mass * k, center: b.baseMass.center, I: b.baseMass.I * k });
      }
      b.inWater = inWater;
      // Сопротивление воздуха: a = −k·|v|·v (k — ball.drag); в воде и в трюме — нет
      if (b.drag && !inWater && !inHold) {
        const sp = Math.hypot(v.x, v.y), f = b.drag * sp * b.body.getMass();
        b.body.applyForceToCenter(V(-f * v.x, -f * v.y), true);
      }
      if (inWater) Physics.applyBuoyancySimple(b.body, Math.PI * b.B.radius * b.B.radius, b.B.radius);
      const resting = !inHold && ((b.age > 3 && Math.hypot(v.x, v.y) < 0.3) || b.age > 12);
      if (resting || p.y < CFG.water.seabedY + 0.4 || p.x > CFG.world.width + 15 || p.x < -5) {
        b.alive = false;
        Physics.world.destroyBody(b.body);
      }
    }
    this.balls = this.balls.filter(b => b.alive);

    Physics.world.step(dt, 8, 3);
    Physics.checkJointStress(1 / dt);
    this.processImpacts();
    Particles.update(dt);
    this.checkEnd();
    Tutorial.update(this, dt);
    if (this.state !== 'play' && this.endTimer === 0) Sound.event(this.state);
    if (this.state !== 'play' && !this.endReported) {
      this.endTimer += dt;
      if (this.endTimer >= this.endDelay) {
        this.endReported = true;
        if (this.onEnd) this.onEnd(this.results());
      }
    }
  },

  // Доска щита или декора потеряна: уничтожена или сбита со своего места на корпусе
  brickLost(s, b) {
    if (!b.alive) return true;
    const l = s.hull.getLocalPoint(b.body.getPosition());
    return Math.hypot(l.x - b.localHome.x, l.y - b.localHome.y) > CFG.ships.lostOffset;
  },

  // Урон корпусу dmg HP убивает людей: в среднем menMax × dmg / maxHp × crewLoss[source],
  // дробная часть — с её вероятностью (у частого мелкого урона от огня люди гибнут по одному)
  loseCrew(ship, dmg, source) {
    if (!ship.menMax || !ship.alive || !(dmg > 0)) return;
    const e = ship.menMax * dmg / ship.maxHp * CFG.ships.crewLoss[source];
    let n = Math.floor(e);
    if (Math.random() < e - n) n++;
    if (n > 0) ship.men = Math.max(0, ship.men - n);
  },

  // Секция мачты потеряна, если уничтожена или порвана её сварка вниз; всё выше неё падает.
  // Команда — по доле живых людей. Разбитый (CFG.ships.rout) — отступает.
  updateShipDamage(s) {
    for (const M of s.masts) {
      let lost = 3;
      for (let j = 0; j < 3; j++) {
        const sec = M.sections[j];
        if (!sec.alive || !sec.downJoint || sec.downJoint.getUserData().broken) { lost = j; break; }
      }
      if (lost < M.lostFrom) {
        M.lostFrom = lost;
        Sound.event('crash', { x: s.hull.getPosition().x });
      }
    }
    s.sailFrac = s.masts.length ? s.masts.reduce((a, M) => a + M.lostFrom, 0) / (3 * s.masts.length) : 1;
    const C = CFG.ships.crewMin;
    s.crew = s.menMax ? C + (1 - C) * s.men / s.menMax : 1;
    // Разбит — выходит из боя (решение необратимо): молчит и уходит к правому краю
    const R = CFG.ships.rout;
    if (!s.routed && s.T.rout !== false &&
        (s.hp <= s.maxHp * R.hp || (s.menMax && s.men <= s.menMax * R.men))) {
      s.routed = true;
      s.retreat = true;
    }
  },

  // Пробоина у ватерлинии: удар снаружи в полосу не выше leak.band над морем. Ядро — бросок leakChance своего типа;
  // осколки бомбы — один бросок chance на взрыв и корабль (решает первый осколок, попавший в полосу).
  // Ядро бросает один раз — при первом сильном ударе в корпус: в борт снаружи или в днище, упав в трюм
  // (корпус открыт сверху — так в игре выглядит ядро, пробившее палубу). Ядро, которое катается в трюме, пробоин не делает.
  tryLeak(ball, ship, x, y, energy) {
    const L = CFG.flood.leak;
    if (!ship.alive || ball.leakRolled || Math.sqrt(energy / 400) < 0.15) return;
    if (!ball.B.shard) ball.leakRolled = true;
    if (y > Physics.waterY(x) + L.band) return;
    let chance;
    if (ball.B.shard) {
      if (!ball.burst || ball.burst.rolled.has(ship)) return;
      ball.burst.rolled.add(ship);
      chance = L.chance;
    } else chance = ball.B.leakChance || 0;
    if (Math.random() < chance) this.holeHull(ship, x, y);
  },

  // Борт пробит в точке (x, y): вода идёт в трюм, пока пробоина под водой и команда её не заделала
  holeHull(ship, x, y) {
    const L = CFG.flood.leak, l = ship.hull.getLocalPoint(V(x, y));
    const h = { x: l.x, y: l.y, left: L.patchTime, flow: 0 };
    if (ship.leaks.length < L.max) ship.leaks.push(h);
    else ship.leaks[ship.leaks.length - 1] = h; // больше не помещается — новая на месте последней
    Particles.splash(x, y, 4);
  },

  // Вода в трюме: заливается через борт, ушедший под воду, команда её откачивает.
  // Вода переливается к нижнему борту (центр тяжести — у реального многоугольника воды).
  updateFlooding(s, dt) {
    const F = CFG.flood, hull = s.hull;
    // Сколько кромки борта (палубы) под водой и насколько глубоко; слой мельче deck.shed стекает с палубы за борт
    const D = F.deck || { open: 1, shed: 0 };
    const half = s.halfWidthAt(s.hh), N = 14, seg = (2 * half) / N;
    let inflow = 0;
    for (let k = 0; k < N; k++) {
      const p = hull.getWorldPoint(V(-half + seg * (k + 0.5), s.hh));
      const depth = Physics.waterY(p.x) - p.y - D.shed;
      if (depth > 0) inflow += depth * seg;
    }
    // Корабль с палубой: вода идёт через люки и порты (доля deck.open), а не через весь борт — приток не больше maxInflow трюма в секунду
    s.inflow = Math.min(inflow * F.inflowRate * D.open, s.holdArea * F.maxInflow);
    s.water += s.inflow * dt;
    // Пробоины: каждая льёт, пока под водой, по напору — от моря до пробоины или до воды в трюме, если та выше.
    // Команда заделывает по одной (сначала ту, что льёт сильнее; × доля команды) и, пока льёт хоть одна, не откачивает
    let flowing = false;
    // без людей (учебный щит) и на погибшем корабле пробоины не заделывают и воду не откачивают
    const hands = s.alive && s.menMax ? s.crew : 0;
    if (s.leaks.length) {
      const L = F.leak;
      let inner = -Infinity; // уровень воды в трюме (с прошлого шага)
      if (s.waterPoly) for (const v of s.waterPoly) inner = Math.max(inner, v.y);
      for (const h of s.leaks) {
        const w = hull.getWorldPoint(V(h.x, h.y));
        const head = Physics.waterY(w.x) - Math.max(w.y, inner);
        h.flow = head > 0 ? s.holdArea * L.inflow * (h.mul || 1) * Math.min(L.maxMul, Math.sqrt(head / L.refDepth)) : 0;
        s.water += h.flow * dt;
        if (h.flow > 0) flowing = true;
      }
      if (hands > 0) {
        let cur = s.leaks[0];
        for (const h of s.leaks) if (h.flow > cur.flow) cur = h;
        cur.left -= dt * hands;
        s.leaks = s.leaks.filter(h => h.left > 0);
      }
    }
    if (hands > 0 && !flowing) s.water -= s.holdArea * F.pumpFraction * hands * dt; // откачивает оставшаяся команда
    s.water = Math.max(0, Math.min(s.holdArea, s.water));

    const poly = s.hold.map(v => hull.getWorldPoint(V(v.x, v.y)));
    s.waterPoly = Physics.fillVessel(poly, s.water);
    if (s.waterPoly) {
      // Палубы и переборки не дают всей воде скатиться к нижнему борту: смещение центра воды от оси × slosh
      const lc = hull.getLocalPoint(Physics.polyCentroid(s.waterPoly));
      const c = hull.getWorldPoint(V(lc.x * F.slosh, lc.y));
      hull.applyForce(V(0, -CFG.water.density * CFG.world.gravity * s.water), c, true);
    }
    if (s.alive && s.water >= s.holdArea * F.sinkFraction) { s.floodSunk = true; this.killShip(s); }
  },

  // Корабль, в трюме (внутри корпуса) которого находится точка, или null
  // ball — для ядра: погибший корабль, которого ядро не видит (wreckPass), не в счёт
  insideHull(p, ball = null) {
    for (const s of this.ships) {
      if (!s.removed && !(ball && this.wreckPass(ball, s)) && this.inHullOf(s, p)) return s;
    }
    return null;
  },

  // Ядро, выпущенное после гибели корабля, проходит сквозь его обломки (корпус, доски, пушки, колесо)
  wreckPass(ball, s) {
    return !!s && !s.alive && s.deadAt !== undefined && ball.born >= s.deadAt;
  },

  inHullOf(s, p) {
    const l = s.hull.getLocalPoint(p);
    return l.y > -s.hh && l.y < s.hh + 0.05 && Math.abs(l.x) < s.halfWidthAt(Math.min(l.y, s.hh));
  },

  destroyBrickQuiet(br) {
    if (!br.alive) return;
    br.alive = false;
    for (const j of [...br.joints]) Physics.breakJoint(j);
    Physics.world.destroyBody(br.body);
  },

  // Левый край корабля на экране: корпус и доски рядом с ним (бушприт, мачты; отплывшие обломки не в счёт)
  shipLeftEdge(s) {
    const c = s.hull.getPosition().x, reach = s.halfWidthAt(s.hh) * 1.8;
    let min = Infinity;
    for (let f = s.hull.getFixtureList(); f; f = f.getNext()) min = Math.min(min, f.getAABB(0).lowerBound.x);
    for (const br of s.bricks) {
      if (!br.alive) continue;
      const x = br.body.getFixtureList().getAABB(0).lowerBound.x;
      if (c - x < reach) min = Math.min(min, x);
    }
    return min;
  },

  removeShip(s) {
    s.removed = true;
    for (const br of s.bricks) this.destroyBrickQuiet(br);
    Physics.world.destroyBody(s.hull);
    this.ships = this.ships.filter(x => x !== s);
  },

  fortressIntegrity() {
    let ok = 0;
    for (const b of this.fortress) {
      if (!b.alive) continue;
      const p = b.body.getPosition();
      if (Math.hypot(p.x - b.home.x, p.y - b.home.y) < 0.6) ok++;
    }
    return ok / this.fortress.length;
  },

  checkEnd() {
    if (this.state !== 'play') return;
    if (this.keyLost) { this.state = 'lose'; this.message = this.keyLost.lostMessage || `Потерян корабль «${this.keyLost.name}»`; return; }
    if (CFG.scene !== 'harbour' && this.fortressIntegrity() < CFG.lose.fortressMinIntegrity) { this.state = 'lose'; this.message = 'Крепость разрушена'; return; }
    if (this.escaped > 0 && this.spawnIndex >= CFG.fleet.length && this.sunk + this.routed + this.escaped >= CFG.fleet.length) {
      this.state = 'lose'; this.message = this.escaped > 1 ? 'Корабли ушли' : 'Корабль ушёл';
      return;
    }
    if (this.spawnIndex >= CFG.fleet.length && this.sunk + this.routed >= CFG.fleet.length) {
      this.state = 'win';
      this.message = this.routed ? `Неприятель отбит: потоплено ${this.sunk}, отступило ${this.routed}` : 'Все корабли потоплены!';
      return;
    }
    // Бой на удержание: батарея продержалась до отхода эскадры
    if (CFG.win.type === 'survive' && this.time >= CFG.win.time) {
      this.state = 'win'; this.message = CFG.win.message || 'Батарея выстояла — эскадра отходит';
      for (const s of this.ships) if (s.alive && !s.ally) s.retreat = true;
    }
  },

  // Сколько секунд осталось продержаться (только в бою на удержание), иначе null
  surviveLeft() {
    return CFG.win.type === 'survive' ? Math.max(0, CFG.win.time - this.time) : null;
  },

  // Через сколько секунд уйдёт ближайший корабль со сроком (leaveAt), иначе null
  leaveLeft() {
    let left = null;
    for (const s of this.ships) {
      if (!s.alive || s.ally || s.retreat || s.leaveAt === null) continue;
      const l = Math.max(0, s.leaveAt - this.time);
      if (left === null || l < left) left = l;
    }
    return left;
  },

  // Итоги боя и звёзды: 1 — победа, 2 — крепость цела больше чем на stars.fortress,
  // 3 — пороха потрачено не больше stars.powder. Без победы звёзд нет.
  // В бою со stars.allies вторая звезда — все свои корабли на плаву.
  results() {
    const S = this.level.stars, win = this.state === 'win';
    const integrity = CFG.scene === 'harbour' ? null : this.fortressIntegrity();
    return {
      win, message: this.message,
      sunk: this.sunk, total: CFG.fleet.length, sunkTypes: { ...this.sunkTypes },
      routed: this.routed, routedTypes: { ...this.routedTypes },
      shots: this.shots, hits: this.hits,
      accuracy: this.shots ? this.hits / this.shots : 0,
      powderSpent: this.powderSpent, integrity, time: this.time,
      alliesAfloat: this.allies.filter(s => s.alive).length, alliesTotal: this.allies.length,
      stars: [win, win && (S.allies ? this.allies.every(s => s.alive) : integrity > S.fortress), win && this.powderSpent <= S.powder],
    };
  },
};
