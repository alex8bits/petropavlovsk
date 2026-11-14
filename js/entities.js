// Игровые объекты: берег, крепость, пушка игрока, корабли, ядра, частицы.

const Entities = {
  // ---------- Берег и дно ----------
  // Вершины рельефа слева направо: из CFG.shore.profile или прежний берег (ровная часть, склон, дно)
  groundPoints() {
    const S = CFG.shore;
    if (S.profile) return S.profile.map(p => ({ x: p[0], y: p[1] }));
    const seabed = CFG.water.seabedY;
    return [{ x: -3, y: S.topY }, { x: S.edgeX, y: S.topY }, { x: S.slopeEndX, y: seabed }, { x: 90, y: seabed }];
  },

  // Высота рельефа в точке x (линейная интерполяция; за краями — высота крайней точки)
  groundY(x) {
    const pts = this.groundPoints();
    if (x <= pts[0].x) return pts[0].y;
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1], b = pts[i];
      if (x <= b.x) return b.x > a.x ? a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x) : b.y;
    }
    return pts[pts.length - 1].y;
  },

  createGround() {
    const body = Physics.world.createBody({ type: 'static' });
    const pts = this.groundPoints();
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1], b = pts[i];
      if (b.x > a.x) body.createFixture(new pl.Polygon([V(a.x, -10), V(b.x, -10), V(b.x, b.y), V(a.x, a.y)]), { friction: 0.9 });
    }
    body.setUserData({ kind: 'ground' });
    return body;
  },

  // ---------- Крепость ----------
  // Размеры берутся из CFG.fortress (у каждой батареи своя кладка)
  createFortress(ground) {
    const m = CFG.brick.stone, top = CFG.shore.topY, F = CFG.fortress;
    const rects = [];
    const x0 = F.x0;
    const addRow = (row, xFrom, cols, offset) => {
      const y = top + m.h / 2 + row * m.h;
      if (offset) {
        rects.push({ x: xFrom + m.w / 4, y, w: m.w / 2, h: m.h });
        for (let c = 0; c < cols - 1; c++) rects.push({ x: xFrom + m.w / 2 + c * m.w + m.w / 2, y, w: m.w, h: m.h });
        rects.push({ x: xFrom + cols * m.w - m.w / 4, y, w: m.w / 2, h: m.h });
      } else {
        for (let c = 0; c < cols; c++) rects.push({ x: xFrom + c * m.w + m.w / 2, y, w: m.w, h: m.h });
      }
    };
    // Основная стена с перевязкой
    const wallRows = F.wallRows, wallCols = F.wallCols;
    for (let r = 0; r < wallRows; r++) addRow(r, x0, wallCols, r % 2 === 1);
    // Зубцы стены (на чётных столбцах начиная со второго)
    for (let c = 2; c < wallCols; c += 2) {
      rects.push({ x: x0 + c * m.w + m.w / 2, y: top + m.h / 2 + wallRows * m.h, w: m.w, h: m.h });
    }
    // Башня слева
    const towerRows = F.towerRows, towerCols = F.towerCols;
    for (let r = 0; r < towerRows; r++) addRow(wallRows + r, x0, towerCols, r % 2 === 1);
    if (towerRows > 0) {
      // Зубцы башни
      const ty = top + m.h / 2 + (wallRows + towerRows) * m.h;
      rects.push({ x: x0 + m.w / 4, y: ty, w: m.w / 2, h: m.h });
      rects.push({ x: x0 + towerCols * m.w - m.w / 4, y: ty, w: m.w / 2, h: m.h });
    }

    // Места для автоматических пушек: стена (в последнем промежутке между зубцами) и верх башни.
    // Одна пушка при двух местах — там, где выбрал игрок (CFG.fortGuns.spot).
    let gap = wallCols - 1;
    if (gap % 2 === 0) gap--;
    const spots = [{ x: x0 + (gap + 0.5) * m.w, y: top + wallRows * m.h, key: 'wall' }];
    if (towerRows > 0) spots.push({ x: x0 + towerCols * m.w / 2, y: top + (wallRows + towerRows) * m.h, key: 'tower' });
    if (CFG.fortGuns.spot === 'tower') spots.reverse();
    this.fortGunSpots = spots.slice(0, CFG.fortGuns.count);

    return Physics.buildBricks({
      rects, material: m, frame: null, anchorBody: ground,
      onBase: r => Math.abs(r.y - r.h / 2 - top) < 0.01, owner: 'fortress',
    });
  },

  // ---------- Земляной вал ----------
  // Статичная насыпь вплотную к стене со стороны моря: тыл отвесный, гребень, откос к пушке игрока.
  // Высота — доля высоты стены по уровню прокачки; без прокачки вала нет (null).
  createRampart() {
    const R = CFG.rampart, F = CFG.fortress, m = CFG.brick.stone, top = CFG.shore.topY;
    const k = R.heights[R.level] || 0;
    if (k <= 0) return null;
    const xa = F.x0 + F.wallCols * m.w + 0.03;
    const xb = Math.min(xa + R.width, CFG.playerCannon.x - 0.75 - 0.15);
    const h = k * F.wallRows * m.h;
    const crest = xa + Math.max(0.2, (xb - xa) * 0.3);
    const verts = [{ x: xa, y: top }, { x: xb, y: top }, { x: crest, y: top + h }, { x: xa, y: top + h }];
    const body = Physics.world.createBody({ type: 'static' });
    body.createFixture(new pl.Polygon(verts.map(p => V(p.x, p.y))), { friction: 0.9, restitution: 0 });
    const rampart = { kind: 'rampart', body, verts, level: R.level };
    body.setUserData(rampart);
    return rampart;
  },

  // ---------- Автоматическая пушка на крепости ----------
  // Обычное тело, стоящее на кладке: рухнет кладка — пушка упадёт вместе с ней.
  createFortGun(x, baseY) {
    const hw = 0.33, hh = 0.17;
    const body = Physics.world.createBody({ type: 'dynamic', position: V(x, baseY + hh + 0.005), angularDamping: 0.5 });
    body.createFixture(new pl.Box(hw, hh), { density: 4, friction: 0.9, restitution: 0 });
    const gun = {
      kind: 'fortGun', body, alive: true, hw, hh,
      pivotLocal: { x: 0, y: hh + 0.12 },
      angle: 0.3, targetAngle: 0.3,           // мировой угол ствола, рад
      reload: 1 + Math.random() * 2, aimPending: null, recoil: 0,
      homeY: baseY + hh,
    };
    body.setUserData(gun);
    return gun;
  },

  fortGunPivot(gun) {
    return gun.body.getWorldPoint(V(gun.pivotLocal.x, gun.pivotLocal.y));
  },

  // Пушка поддержки на палубе своего корабля: сварена с корпусом, качается и тонет вместе с ним
  createShipFortGun(ship) {
    const T = ship.T, s = T.scale;
    const p = ship.hull.getWorldPoint(V(T.supportMount * s * ship.mx, ship.hh));
    const gun = this.createFortGun(p.x, p.y);
    gun.host = ship;
    Physics.world.createJoint(new pl.WeldJoint({}, ship.hull, gun.body, gun.body.getPosition()));
    return gun;
  },

  // ---------- Пушка игрока ----------
  // host — свой корабль (сцена harbour): пушка на его палубе, ось следует за корпусом
  createPlayerCannon(host) {
    const c = CFG.playerCannon;
    if (host) {
      const T = host.T, s = T.scale;
      const lx = T.playerMount * s * host.mx;
      const cannon = { kind: 'cannon', owner: 'player', body: host.hull, host,
        local: { x: lx, y: host.hh + 0.75 }, pivot: { x: 0, y: 0 },
        angle: 35, powder: 4, ballType: 'iron', reload: 0, hp: c.hp, maxHp: c.hp, recoil: 0, repair: 0, repairTotal: 0 };
      cannon.fixture = host.hull.createFixture(new pl.Box(0.6, 0.3, V(lx, host.hh + 0.3), 0), { density: 3, friction: 0.6, userData: cannon });
      this.updateCannonPivot(cannon);
      return cannon;
    }
    const top = CFG.shore.topY;
    const body = Physics.world.createBody({ type: 'static', position: V(c.x, top + 0.4) });
    body.createFixture(new pl.Box(0.75, 0.4), { friction: 0.8 });
    const cannon = {
      kind: 'cannon', owner: 'player', body,
      pivot: { x: c.x, y: top + 0.85 },
      angle: 25, powder: 2, ballType: 'iron',
      reload: 0, hp: c.hp, maxHp: c.hp, recoil: 0,
      repair: 0, repairTotal: 0, // > 0 — пушка разбита и её чинят
    };
    body.setUserData(cannon);
    return cannon;
  },

  // Ось пушки на корабле — мировая точка палубы (качка двигает ось, угол ствола остаётся мировым)
  updateCannonPivot(c) {
    if (!c.host) return;
    const p = c.host.hull.getWorldPoint(V(c.local.x, c.local.y));
    c.pivot.x = p.x; c.pivot.y = p.y;
  },

  // ---------- Корабль ----------
  // opts — из записи эскадры в уровне: name (историческое имя), flag ('uk' | 'france'),
  // speedMul, hpMul — множители скорости и прочности этого корабля, leaveAt — когда он уходит,
  // facing (1 — нос вправо, иначе влево), ally (свой корабль), key (его потеря — поражение),
  // aimWeight (вес при выборе цели врагом), lostMessage (текст поражения при его потере)
  createShip(typeKey, x, stopX, opts = {}) {
    const T = CFG.ships[typeKey], s = T.scale;
    // facing: -1 — нос влево (враги, по умолчанию), 1 — нос вправо (свои в ковше).
    // mx — множитель местных x палубы: у корабля носом вправо всё зеркально
    const facing = opts.facing === 1 ? 1 : -1, mx = facing === 1 ? -1 : 1;
    const hw = 3.5 * s, bw = 2.6 * s, hh = 0.85 * s; // высокие борта — запас от заливания на обычной волне
    const y = CFG.water.level + 0.15;
    const hull = Physics.world.createBody({ type: 'dynamic', position: V(x, y), angularDamping: 0.3 });
    const verts = [V(-bw, -hh), V(bw, -hh), V(hw, hh), V(-hw, hh)];
    // Корпус открыт сверху, как ванна: днище и два борта. Ядро, упавшее сверху, остаётся внутри.
    const W = y => bw + (hw - bw) * ((y + hh) / (2 * hh)); // полуширина корпуса на высоте y
    const t = 0.2 * s, y1 = -hh + t;
    const hullFix = { density: T.hullDensity, friction: 0.6 };
    hull.createFixture(new pl.Polygon([V(-bw, -hh), V(bw, -hh), V(W(y1), y1), V(-W(y1), y1)]), hullFix);
    hull.createFixture(new pl.Polygon([V(-W(y1), y1), V(-W(y1) + t, y1), V(-hw + t, hh), V(-hw, hh)]), hullFix);
    hull.createFixture(new pl.Polygon([V(W(y1) - t, y1), V(W(y1), y1), V(hw, hh), V(hw - t, hh)]), hullFix);

    // Точки плавучести: сетка внутри трапеции
    const rows = 5, cols = 12, cellH = (2 * hh) / rows;
    const points = [];
    for (let r = 0; r < rows; r++) {
      const ly = -hh + cellH * (r + 0.5);
      const halfW = bw + (hw - bw) * ((ly + hh) / (2 * hh));
      const cw = (2 * halfW) / cols;
      for (let c = 0; c < cols; c++) points.push({ x: -halfW + cw * (c + 0.5), y: ly, a: cw * cellH });
    }

    const ship = {
      kind: 'hull', type: typeKey, T, hull, points, cellH, verts, wall: t, hh, halfWidthAt: W,
      // Трюм (внутренний контур корпуса) и вода в нём, м²
      hold: [{ x: -W(y1) + t, y: y1 }, { x: W(y1) - t, y: y1 }, { x: W(hh) - t, y: hh }, { x: -W(hh) + t, y: hh }],
      water: 0, waterPoly: null,
      hp: T.hp * (opts.hpMul || 1), maxHp: T.hp * (opts.hpMul || 1), alive: true, deadTime: 0, stopX,
      name: opts.name || T.name, flag: opts.battleFlag || opts.flag || 'uk', speedMul: opts.speedMul || 1, retreat: false,
      routed: false, // отступает разбитым (CFG.ships.rout)
      leaveAt: opts.leaveAt ?? null, // с от начала боя: тогда корабль уходит (не потопили — бой проигран)
      cannons: [], bricks: [], removed: false,
      leaks: [], // пробоины у ватерлинии: { x, y } — место в координатах корпуса, left — с работы до заделки, flow — приток сейчас
      fires: [], // очаги пожара: { x, y } в координатах корпуса, power 0…1
      facing, mx,
      ally: !!opts.ally,          // свой корабль (бой у ковша): не цель игрока, не в счёт потопленных
      key: !!opts.key,            // свой корабль, потеря которого — поражение
      aimWeight: opts.aimWeight ?? 1, // вес при выборе цели врагом
      lostMessage: opts.lostMessage || null,
    };
    ship.holdArea = Physics.polyArea(ship.hold);
    hull.setUserData(ship);

    // Пушки: у каждой свой фикстур на корпусе — по нему ловим попадания
    T.cannons.forEach((cx, i) => {
      const gun = {
        kind: 'shipGun', ship, alive: true, hp: CFG.ships.gunHp, maxHp: CFG.ships.gunHp,
        local: { x: cx * s * mx, y: hh + 0.32 * s },
        barrelRel: mx === 1 ? Math.PI - 0.4 : 0.4,      // угол ствола относительно корпуса
        barrelTarget: mx === 1 ? Math.PI - 0.4 : 0.4,
        fireTimer: 2 + i * 1.5 + Math.random() * 2,
        aimPending: null, recoil: 0,
      };
      gun.fixture = hull.createFixture(new pl.Box(0.5 * s, 0.3 * s, V(gun.local.x, hh + 0.28 * s), 0), {
        density: 3, friction: 0.6, userData: gun,
      });
      ship.cannons.push(gun);
    });

    // Гребное колесо (пароход): свой фикстур на борту, как у пушки, — по нему ловим попадания
    if (T.wheel) {
      ship.wheel = { kind: 'wheel', ship, alive: true, hp: CFG.ships.wheelHp, maxHp: CFG.ships.wheelHp,
        local: { x: T.wheel.x * s * mx, y: T.wheel.y * s }, r: T.wheel.r * s, angle: 0 };
      ship.wheel.fixture = hull.createFixture(new pl.Circle(V(ship.wheel.local.x, ship.wheel.local.y), ship.wheel.r), {
        density: 0.5, friction: 0.6, userData: ship.wheel,
      });
    }

    // Надстройка из досок на корме (справа, корабль плывёт влево)
    const m = CFG.brick.wood;
    const rects = [];
    // Доски масштабируются вместе с кораблём
    const bw_ = m.w * s, bh_ = m.h * s;
    const deck = hh + bh_ / 2;
    // Щит учебной мишени — посередине плота
    if (T.shieldCols) {
      const x0 = -T.shieldCols * bw_ / 2;
      for (let r = 0; r < T.shieldRows; r++) {
        for (let c = 0; c < T.shieldCols; c++) rects.push({ x: x0 + bw_ * (c + 0.5), y: deck + r * bh_, w: bw_, h: bh_, tag: 'shield' });
      }
    }
    // Мачты: три тонкие секции друг на друге (нижняя мачта, стеньга, брам-стеньга), каждая приварена к нижней
    const C = CFG.ships;
    T.masts.forEach((M, mi) => {
      let y0 = hh, prev = -1;
      for (let j = 0; j < 3; j++) {
        const hj = M.h * s * C.mastSections[j];
        rects.push({ x: M.x * s * mx, y: y0 + hj / 2, w: C.mastWidth[j] * s, h: hj, tag: 'mast', mastIndex: mi, section: j,
          weld: prev >= 0 ? [prev] : undefined });
        prev = rects.length - 1;
        y0 += hj;
      }
    });
    // Декор: бушприт, кормовой фальшборт, шлюпка — разрушаемые доски на борту
    const decorRects = {
      bowsprit: { x: -hw - 0.55 * s, y: hh + 0.06 * s, w: 1.3 * s, h: 0.12 * s },
      taffrail: { x: hw - 0.12 * s, y: hh + 0.2 * s, w: 0.18 * s, h: 0.4 * s },
      boat: { x: hw - 1.1 * s, y: hh + 0.14 * s, w: 0.9 * s, h: 0.28 * s },
    };
    for (const key of T.decor) {
      const d = decorRects[key];
      rects.push({ ...d, x: d.x * mx, tag: 'decor', decor: key });
    }
    // Фальшборт у носовой пушки
    if (T.cannons.length) rects.push({ x: (Math.min(...T.cannons) * s - 0.75 * s) * mx, y: deck, w: 0.3 * s, h: bh_, tag: 'bulwark' });

    ship.bricks = Physics.buildBricks({
      rects, material: m, frame: hull, anchorBody: hull,
      onBase: r => Math.abs(r.y - r.h / 2 - hh) < 0.01, owner: ship,
    });
    // Мачты: секции и сустав каждой вниз (к нижней секции, у нижней — к корпусу)
    ship.masts = T.masts.map(M => ({ h: M.h, sections: [], lostFrom: 3 }));
    rects.forEach((r, i) => {
      const b = ship.bricks[i];
      if (r.decor) b.decor = r.decor;
      if (r.tag !== 'mast') return;
      const mast = ship.masts[r.mastIndex];
      b.mast = mast; b.section = r.section;
      mast.sections[r.section] = b;
      const below = r.section > 0 ? mast.sections[r.section - 1] : null;
      for (const j of b.joints) {
        const d = j.getUserData();
        if (below ? (d.a === below || d.b === below) : (d.b === null && d.a === b)) { b.downJoint = j; break; }
      }
    });
    // Флаг — на самой высокой мачте
    ship.flagMast = ship.masts.reduce((best, M) => (!best || M.h > best.h ? M : best), null);
    ship.sailFrac = 1;
    // Люди: от доли живых — скорость работ команды
    ship.menMax = T.crew || 0;
    ship.men = ship.menMax;
    ship.crew = 1;

    // Балласт: смещаем центр масс корпуса вниз и так, чтобы уравновесить надстройку
    let bm = 0, bx = 0;
    for (const b of ship.bricks) {
      const m = b.body.getMass();
      bm += m;
      bx += m * hull.getLocalPoint(b.body.getWorldCenter()).x;
    }
    const md = { mass: 0, center: V(0, 0), I: 0 };
    hull.getMassData(md);
    // Масса — как у сплошного корпуса (тяжёлый киль и трюм с грузом), иначе пустой корпус слишком лёгкий
    const mass = (hw + bw) * 2 * hh * T.hullDensity;
    const newC = V(-bx / mass, -hh * 0.55);
    // I в planck задаётся относительно начала координат тела
    const Ic = (md.I - md.mass * (md.center.x ** 2 + md.center.y ** 2)) * (mass / md.mass);
    hull.setMassData({ mass, center: newC, I: Ic + mass * (newC.x ** 2 + newC.y ** 2) });
    return ship;
  },

  cannonWorld(ship, gun) {
    const p = ship.hull.getWorldPoint(V(gun.local.x, gun.local.y));
    return { x: p.x, y: p.y, angle: ship.hull.getAngle() + gun.barrelRel };
  },

  // ---------- Ядро ----------
  // opts.mass — задать массу (осколок бомбы); осколок — квадрат, осколки друг с другом не сталкиваются
  createBall(typeKey, owner, x, y, vx, vy, opts = {}) {
    const B = CFG.balls[typeKey];
    const body = Physics.world.createBody({ type: 'dynamic', position: V(x, y), bullet: true });
    const shape = B.shard ? new pl.Box(B.radius, B.radius) : new pl.Circle(B.radius);
    const area = B.shard ? 4 * B.radius * B.radius : Math.PI * B.radius * B.radius;
    body.createFixture(shape, { density: opts.mass ? opts.mass / area : B.density, friction: 0.4, restitution: 0.25,
      filterGroupIndex: B.shard ? -7 : 0 });
    if (B.shard) body.setAngularVelocity((Math.random() - 0.5) * 30);
    body.setLinearVelocity(V(vx, vy));
    // heat — накал калёного ядра (1 — из печи, 0 — остыло; у остальных всегда 0)
    const ball = { kind: 'ball', type: typeKey, B, owner, body, hits: 0, age: 0, inWater: false, alive: true, heat: B.ignite ? 1 : 0, born: Game.time || 0,
      fuse: !!B.explosive }; // fuse — бомба ещё может взорваться; fuseTimer — подожжена ударом
    body.setUserData(ball);
    return ball;
  },
};

// ---------- Частицы (только визуальные) ----------
const Particles = {
  list: [],
  spawn(p) {
    const q = Object.assign({ life: 1, max: 1, g: -9.8, size: 0.1, alpha: 1 }, p);
    if (q.type === 'smoke') {
      // Клуб дыма: растёт от size до grow (постоянная tau), тянется к ветру и к скорости подъёма lift
      // (drag — 1/с), гаснет к концу жизни; peak — непрозрачность. Без явных значений — как прежний дым
      q.age = 0;
      q.grow ??= q.size + 0.5 * q.max;
      q.tau ??= q.max * 0.5;
      q.drag ??= 1.8;
      q.lift ??= q.g / 1.8;
      q.g = 0; // подъём задаёт lift, общая сила тяжести частиц к дыму не применяется
      q.peak ??= 0.5;
      q.ph = Math.random() * 6.28; q.f = 0.5 + Math.random();
      q.tex = Math.random() * 6 | 0;
    } else if (q.type === 'flame' || q.type === 'ember') {
      q.ph = Math.random() * 6.28; q.f = 0.5 + Math.random();
      q.tex = Math.random() * 6 | 0;
    }
    this.list.push(q);
  },
  // Пороховой дым выстрела: струя из ствола гаснет за полсекунды, потом облако висит 6–10 с и сносится ветром
  gunSmoke(x, y, dx, dy, powder) {
    const base = Math.atan2(dy, dx), k = 0.6 + powder * 0.1, n = 8 + powder * 2;
    for (let i = 0; i < n; i++) {
      const a = base + (Math.random() - 0.5) * 0.45, sp = (1.5 + Math.random() * 8) * k, life = 6 + Math.random() * 4;
      this.spawn({ type: 'smoke', x: x + dx * 0.2, y: y + dy * 0.2, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp,
        size: 0.2 + Math.random() * 0.2, grow: (1 + Math.random() * 1.1) * k, tau: 1.1 + Math.random(), life, max: life,
        peak: 0.4 + Math.random() * 0.25, drag: 2 + Math.random(), lift: 0.1 + Math.random() * 0.1, color: [228, 226, 218] });
    }
    this.sparks(x, y, dx, dy);
  },
  sparks(x, y, dirX, dirY) {
    for (let i = 0; i < 6; i++) {
      this.spawn({ type: 'spark', x, y, vx: dirX * (6 + Math.random() * 6) + (Math.random() - 0.5) * 3, vy: dirY * (6 + Math.random() * 6) + (Math.random() - 0.5) * 3,
        g: 0, size: 0.07, life: 0.15 + Math.random() * 0.1, max: 0.25, color: [255, 200, 90] });
    }
  },
  smoke(x, y, dirX, dirY, n = 12) {
    for (let i = 0; i < n; i++) {
      const sp = 1 + Math.random() * 3;
      this.spawn({ type: 'smoke', x, y, vx: dirX * sp + (Math.random() - 0.5), vy: dirY * sp + Math.random() * 0.8,
        g: 0.6, size: 0.25 + Math.random() * 0.35, life: 1.2 + Math.random(), max: 2.2, color: [220, 220, 215] });
    }
    this.sparks(x, y, dirX, dirY);
  },
  // Круги на воде: волновые пакеты бегут от точки удара в обе стороны и затухают. Только рисунок кромки
  // (Render.waterRipple), Physics.waterY не меняют. amp — начальная высота, м
  rings: [],
  RING_SPEED: 1.6, RING_LIFE: 4.5, RING_MAX: 24,
  ring(x, amp) {
    if (this.rings.length >= this.RING_MAX) this.rings.shift();
    this.rings.push({ x, amp, t0: Physics.time });
  },
  // Сумма кругов в точке x на момент t (м)
  ringHeight(x, t) {
    let h = 0;
    for (const r of this.rings) {
      const age = t - r.t0;
      if (age < 0 || age > this.RING_LIFE) continue;
      const u = x - r.x, fade = r.amp * Math.exp(-age / 1.5);
      if (Math.abs(u) > 1.2 + this.RING_SPEED * age) continue;
      // Яма на месте удара, затем два пакета: вправо и влево
      h -= r.amp * 1.4 * Math.exp(-u * u / 0.06 - age / 0.18);
      const sg = 0.22 + 0.35 * age, front = this.RING_SPEED * age;
      for (const d of [u - front, u + front]) h += fade * Math.cos(d * 7.5) * Math.exp(-d * d / (2 * sg * sg));
    }
    return h;
  },
  // Падение в воду: корона из капель, через миг — опадающий столб, водяная пыль, круги и пенное пятно.
  // (vx, vy) — скорость входа: от её величины — сила всплеска, от угла — его форма. Отвесное падение — высокий
  // ровный столб и корона в обе стороны; пологое — низкий столб, наклонённый по ходу ядра, корона и брызги летят
  // в основном вперёд, пена тянется полосой вперёд. Без скорости — как отвесное падение с силой power.
  // Если (x, y) не у поверхности (брызги из пробоины в борту) — только капли
  splash(x, y, power, vx = 0, vy = -power) {
    const surf = Physics.waterY(x), atSurface = Math.abs(y - surf) < 0.3;
    const speed = Math.hypot(vx, vy) || power, k = Math.min(1, speed / 14); // ядро входит в воду обычно на 6–16 м/с
    const steep = Math.min(1, Math.abs(vy) / (speed || 1));                  // 1 — отвесно, ~0,3 — под 17° к воде
    const flat = 1 - steep, dir = Math.sign(vx) || 1;
    // Корона: при отвесном падении поровну в обе стороны, при пологом — большей частью вперёд, ниже и дальше
    const n = Math.min(48, 10 + speed * 2);
    for (let i = 0; i < n; i++) {
      const fwd = Math.random() < 0.5 + 0.45 * flat, side = fwd ? dir : -dir, kk = fwd ? 1 : 1 - 0.6 * flat;
      this.spawn({ type: 'drop', x: x + side * Math.random() * 0.15, y,
        vx: side * (0.8 + Math.random() * (1.5 + 2 * k)) * kk * (fwd ? 1 + 1.5 * flat : 1),
        vy: (1.5 + Math.random() * (2.5 + 5 * k)) * kk * (1 - 0.35 * flat), size: 0.05 + Math.random() * 0.07,
        life: 0.5 + Math.random() * 0.6, max: 1.1, color: [225, 242, 255] });
    }
    if (!atSurface) return;
    // Пологий вход: веер брызг низко над водой по ходу ядра (вода «срезана» ядром)
    for (let i = 0; i < Math.round(20 * flat * k); i++) {
      this.spawn({ type: 'drop', x: x + dir * Math.random() * 0.3, y: surf + 0.02, vx: dir * (2 + Math.random() * 0.45 * Math.abs(vx)),
        vy: 0.8 + Math.random() * 2.2, size: 0.04 + Math.random() * 0.05, life: 0.6 + Math.random() * 0.4, max: 1, color: [232, 246, 255] });
    }
    // Столб высотой H, наклонён по ходу ядра на tilt (доля горизонтали к вертикали): чем положе вход, тем ниже и наклоннее
    const H = (1 + 2.6 * k) * (0.35 + 0.65 * steep), tilt = dir * 0.75 * flat, m = Math.round((14 + 30 * k) * (0.5 + 0.5 * steep));
    for (let i = 0; i < m; i++) {
      const h = H * (0.35 + 0.65 * Math.random()), up = Math.sqrt(2 * 9.8 * h);
      this.spawn({ type: 'drop', delay: 0.08 + Math.random() * 0.12, x: x + (Math.random() - 0.5) * 0.3, y: surf,
        vx: (Math.random() - 0.5) * 0.8 + tilt * up, vy: up, size: 0.08 + Math.random() * 0.09,
        life: 2 * Math.sqrt(2 * h / 9.8) + 0.3, max: 2 * Math.sqrt(2 * H / 9.8) + 0.3, color: [238, 248, 255] });
    }
    // Водяная пыль вдоль столба: появляется по мере подъёма, висит и тает
    const nm = Math.round(3 + 6 * k);
    for (let i = 0; i < nm; i++) {
      const f = (i + Math.random()) / nm;
      this.spawn({ type: 'smoke', delay: 0.1 + f * 0.35, x: x + (Math.random() - 0.5) * 0.4 + tilt * H * f * 0.85, y: surf + H * f * 0.85,
        vx: (Math.random() - 0.5) * 0.3 + dir * flat * 0.6, vy: 0, size: 0.2, grow: 0.4 + 0.5 * k, tau: 0.35, life: 1.3 + Math.random() * 0.9, max: 2.2,
        peak: 0.65, drag: 2, lift: -0.1, color: [242, 246, 250] });
    }
    // Круги — от вертикальной части удара; пена смещена и вытянута по ходу ядра
    this.ring(x, (0.1 + 0.15 * k) * (0.55 + 0.45 * steep));
    this.spawn({ type: 'foam', x: x + dir * flat * (0.4 + 0.6 * k), y: surf, g: 0, size: 0.25 + 0.25 * k,
      grow: (0.8 + 1.0 * k) * (1 + 0.8 * flat), life: 4 + 2 * k, max: 4 + 2 * k });
  },
  // Капля упала обратно в воду: короткий белый штрих на поверхности
  fleck(x) {
    this.spawn({ type: 'foam', x, y: Physics.waterY(x), g: 0, size: 0.05, grow: 0.18, life: 0.5, max: 0.5, fleck: true });
  },
  debris(x, y, color, n = 8) {
    for (let i = 0; i < n; i++) {
      this.spawn({ type: 'chip', x, y, vx: (Math.random() - 0.5) * 6, vy: Math.random() * 6,
        size: 0.06 + Math.random() * 0.1, life: 0.8 + Math.random() * 0.8, max: 1.6, color, rot: Math.random() * 6 });
    }
    for (let i = 0; i < 4; i++) {
      this.spawn({ type: 'smoke', x, y, vx: (Math.random() - 0.5) * 1.5, vy: Math.random(), g: 0.3,
        size: 0.2 + Math.random() * 0.3, life: 0.8 + Math.random() * 0.6, max: 1.4, color: [180, 170, 155] });
    }
  },
  // Щепа от удара в корпус: часть плавает на волне, часть тонет
  splinters(x, y, energy) {
    const S = CFG.splinters;
    let alive = 0;
    for (const p of this.list) if (p.type === 'splinter') alive++;
    const n = Math.min(6, 2 + Math.floor(energy / 150), S.max - alive);
    for (let i = 0; i < n; i++) {
      const float = Math.random() < S.floatShare, life = S.life[0] + Math.random() * (S.life[1] - S.life[0]);
      const k = 0.8 + Math.random() * 0.4, w = CFG.brick.wood.color;
      this.spawn({ type: 'splinter', float, x, y, vx: (Math.random() - 0.5) * 6, vy: 1 + Math.random() * 4,
        size: 0.06 + Math.random() * 0.08, rot: Math.random() * 6, spin: (Math.random() - 0.5) * 16,
        drift: (Math.random() - 0.5) * 0.4, life, max: life,
        color: float ? [w[0] * k, w[1] * k, w[2] * k] : [62, 50, 38] });
    }
  },
  // Подводный взрыв бомбы на глубине depth под поверхностью y: столб воды и пена — выше и шире, чем от падения ядра
  // Сначала белёсый купол вспученной воды, через 0,2 с — столб
  waterBlast(x, y, depth) {
    const k = Math.max(0.5, 1 - depth / 3); // чем глубже, тем ниже столб
    this.spawn({ type: 'dome', x, y, g: 0, size: 0.9 + 1.4 * k, life: 0.5, max: 0.5 });
    this.ring(x, 0.35 * k);
    this.spawn({ type: 'foam', x, y, g: 0, size: 0.6, grow: 2.0, life: 7, max: 7 });
    for (let i = 0; i < 160; i++) {
      const spread = (Math.random() - 0.5) * 2;
      this.spawn({ type: 'drop', delay: 0.15 + Math.random() * 0.15, x: x + spread * 0.8, y, vx: spread * 2.5 + (Math.random() - 0.5) * 1.5,
        vy: (7 + Math.random() * 7) * k * (1 - Math.abs(spread) * 0.45), size: 0.06 + Math.random() * 0.1,
        life: 1.6 + Math.random() * 1.0, max: 2.6, color: [220, 240, 255] });
    }
    // Белая пена и водяная пыль над столбом
    for (let i = 0; i < 24; i++) {
      this.spawn({ type: 'smoke', delay: 0.2, x: x + (Math.random() - 0.5) * 1.6, y: y + Math.random() * 3 * k, vx: (Math.random() - 0.5) * 1.2,
        vy: 1 + Math.random() * 3 * k, g: 0.4, size: 0.35 + Math.random() * 0.5, life: 1.4 + Math.random(), max: 2.4, color: [235, 242, 248] });
    }
  },
  // Взрыв бомбы: вспышка огня, искры-осколки во все стороны, клуб тёмного дыма
  blast(x, y) {
    for (let i = 0; i < 26; i++) {
      const a = Math.random() * Math.PI * 2, sp = 1 + Math.random() * 3.5;
      this.spawn({ type: 'flame', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp + 0.8, g: 0,
        size: 0.2 + Math.random() * 0.3, life: 0.2 + Math.random() * 0.25, max: 0.45, color: [255, 170 + Math.random() * 70 | 0, 60] });
    }
    for (let i = 0; i < 18; i++) {
      const a = Math.random() * Math.PI * 2, sp = 6 + Math.random() * 9;
      this.spawn({ type: 'spark', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, g: -9.8,
        size: 0.06, life: 0.25 + Math.random() * 0.25, max: 0.5, color: [255, 210, 110] });
    }
    for (let i = 0; i < 16; i++) {
      this.spawn({ type: 'smoke', x: x + (Math.random() - 0.5) * 0.8, y: y + (Math.random() - 0.3) * 0.8,
        vx: (Math.random() - 0.5) * 3, vy: 0.4 + Math.random() * 1.5, g: 0.4, size: 0.35 + Math.random() * 0.4,
        grow: 1.1 + Math.random(), tau: 1, life: 4 + Math.random() * 3, max: 7, peak: 0.7, drag: 2, lift: 0.3, color: [75, 70, 64] });
    }
  },
  // Щепа на воде: плавучая держится на поверхности и сносится, тяжёлая тонет. true — частица уже обновлена
  updateSplinter(p, dt) {
    const surf = Physics.waterY(p.x);
    if (!p.wet && p.y > surf) { p.rot += p.spin * dt; return false; } // ещё летит — общая физика
    if (!p.wet) { p.wet = true; p.vx *= 0.2; p.vy = 0; p.spin = 0; }
    p.life -= dt;
    if (p.float) {
      p.x += (p.vx + p.drift) * dt; p.vx *= 0.98;
      p.y = surf;
      // наклон по волне: разность высоты воды в двух точках рядом
      p.rot = Math.atan2(Physics.waterY(p.x + 0.1) - Physics.waterY(p.x - 0.1), 0.2);
    } else {
      p.x += p.vx * dt; p.vx *= 0.95;
      p.y -= CFG.splinters.sinkSpeed * dt;
      p.rot += 0.5 * dt;
    }
    return true;
  },
  update(dt) {
    const t = Physics.time;
    if (this.rings.length && t - this.rings[0].t0 > this.RING_LIFE) this.rings = this.rings.filter(r => t - r.t0 <= this.RING_LIFE);
    let flecks = 0;
    for (const p of this.list) {
      if (p.delay > 0) { p.delay -= dt; continue; } // ещё не появилась: не движется, не стареет, не рисуется
      if (p.type === 'splinter' && this.updateSplinter(p, dt)) continue;
      if (p.type === 'bubble') {
        // Пузырь всплывает, покачиваясь, и лопается у поверхности
        p.x += Math.sin(t * 6 + p.ph) * 0.15 * dt; p.y += p.vy * dt; p.life -= dt;
        if (p.y >= Physics.waterY(p.x)) p.life = 0;
        continue;
      }
      if (p.type === 'foam' || p.type === 'dome') {
        // Пена держится на поверхности и сносится ветром; купол стоит на месте
        p.age = (p.age || 0) + dt;
        if (p.type === 'foam') { p.x += (CFG.weather.wind || 0) * 0.15 * dt; p.y = Physics.waterY(p.x); }
        p.life -= dt;
        continue;
      }
      p.vy += p.g * dt;
      if (p.type === 'smoke') {
        const k = Math.min(1, p.drag * dt), t = Physics.time;
        p.age += dt;
        p.vx += ((CFG.weather.wind || 0) - p.vx) * k + Math.sin(t * p.f + p.ph) * 0.3 * dt;
        p.vy += (p.lift - p.vy) * k + Math.cos(t * p.f * 1.3 + p.ph) * 0.2 * dt;
        p.x += p.vx * dt; p.y += p.vy * dt;
        p.life -= dt;
        continue;
      }
      if (p.type === 'ember') {
        // Искра пожара: тянется к ветру и к подъёму 0,8 м/с, петляет в восходящем потоке
        const t = Physics.time;
        p.vx += ((CFG.weather.wind || 0) - p.vx) * Math.min(1, 1.2 * dt) + Math.sin(t * 3 * p.f + p.ph) * 1.5 * dt;
        p.vy += (0.8 - p.vy) * Math.min(1, 0.8 * dt);
        p.x += p.vx * dt; p.y += p.vy * dt;
        p.life -= dt;
        continue;
      }
      p.x += p.vx * dt; p.y += p.vy * dt;
      p.life -= dt;
      if (p.type === 'drop' && p.vy < 0 && p.y < Physics.waterY(p.x)) {
        p.life = 0;
        if (p.size > 0.08 && flecks < 6 && p.y > Physics.waterY(p.x) - 0.3) { flecks++; this.fleck(p.x); }
      }
    }
    this.list = this.list.filter(p => p.life > 0);
  },
};
