// Эталон planck для пробы физики (этап 0 переноса на Flutter): сценарии S1–S5, те же, что в
// core/lib/src/probe/scenarios.dart (Forge2D). Строит их настоящими Physics/Entities веб-игры,
// шагает в порядке шага боя веб-игры и возвращает JSON того же формата, что `dart run bin/probe.dart --json`.
//
// Как запускать:
//   1. Открыть веб-игру (node server.js в репозитории игры, http://localhost:8080) на экране меню.
//   2. Вставить этот файл в консоль страницы.
//   3. Выполнить: copy(JSON.stringify(PlanckProbe.runAll()))
//   4. Вставить буфер обмена в core/tool/reference/planck_results.json.
//   5. Нажать F5 (скрипт подменяет физический мир и время волн меню).
// S5 и 10 прогонов S2 занимают 10–30 с — вкладка в это время не отвечает.
// Один сценарий: PlanckProbe.runScenario('S1').
//
// Скрипт не запускает бой веб-игры и не трогает сохранение: свои слушатели контактов,
// свой шаг, свой урон по кирпичам. Глобальный CFG подменяется на время сценария и возвращается.
(function () {
  const V = (x, y) => new planck.Vec2(x, y);
  const DT = 1 / 60;
  const HOLD_BOTTOM = -0.585 + 0.17 + 0.01; // дно трюма фрегата + радиус ядра + зазор (локально)

  // ---------- Замер времени ----------
  function makeTimings() {
    const T = { forces: 0, world: 0, joints: 0, total: 0, count: 0, buf: [] };
    T.reset = function () { T.forces = T.world = T.joints = T.total = 0; T.count = 0; T.buf = []; };
    T.add = function (f, w, j, tot) {
      T.forces += f; T.world += w; T.joints += j; T.total += tot; T.count++;
      T.buf.push(tot);
      if (T.buf.length > 600) T.buf.shift();
    };
    T.meanMs = () => (T.count ? T.total / T.count : 0);
    T.p95Ms = () => {
      if (!T.buf.length) return 0;
      const s = T.buf.slice().sort((a, b) => a - b);
      return s[Math.min(s.length - 1, Math.ceil(0.95 * s.length) - 1)];
    };
    T.forcesMs = () => (T.count ? T.forces / T.count : 0);
    T.worldMs = () => (T.count ? T.world / T.count : 0);
    T.jointsMs = () => (T.count ? T.joints / T.count : 0);
    return T;
  }

  // ---------- Сцена ----------
  function makeScene() {
    const scene = {
      time: 0, fortress: [], ships: [], balls: [], impacts: [],
      jointsTotal: 0, bricksDestroyed: 0, ground: null, timings: makeTimings(),
    };

    const shipOf = ud => {
      if (!ud) return null;
      if (ud.kind === 'hull') return ud;
      if (ud.kind === 'brick' && ud.owner && ud.owner.kind === 'hull') return ud.owner;
      return null;
    };
    const ballContact = contact => {
      const fa = contact.getFixtureA(), fb = contact.getFixtureB();
      const da = fa.getBody().getUserData(), db = fb.getBody().getUserData();
      if (da && da.kind === 'ball') return { ball: da, fix: fb, body: fb.getBody() };
      if (db && db.kind === 'ball') return { ball: db, fix: fa, body: fa.getBody() };
      return null;
    };

    // Число соединений кладки и надстроек (у всех — userData из Physics.buildBricks)
    scene.jointsAlive = function () {
      let n = 0;
      for (let j = Physics.world.getJointList(); j; j = j.getNext()) if (j.getUserData()) n++;
      return n;
    };

    // ---------- Постройка ----------
    scene.addShore = function () {
      Physics.create();
      Physics.world.on('begin-contact', c => onBegin(c));
      Physics.world.on('pre-solve', c => onPreSolve(c));
      scene.ground = Entities.createGround();
    };

    scene.addFortress = function () {
      scene.fortress = Entities.createFortress(scene.ground);
      scene.jointsTotal = scene.jointsAlive();
    };

    scene.addFrigate = function (x, targetV = 0) {
      const ship = Entities.createShip('frigate', x, x, {});
      ship.targetV = targetV;
      scene.ships.push(ship);
      scene.jointsTotal = scene.jointsAlive();
      return ship;
    };

    scene.fire = function (x, y, vx, vy) {
      const ball = Entities.createBall('iron', 'player', x, y, vx, vy);
      ball.drag = CFG.airDrag.player * CFG.balls.iron.dragMul;
      scene.balls.push(ball);
      return ball;
    };

    scene.dropInHold = function (ship, localX) {
      const p = ship.hull.getWorldPoint(V(localX, HOLD_BOTTOM));
      const ball = Entities.createBall('iron', 'player', p.x, p.y, 0, 0);
      ball.held = true;
      scene.balls.push(ball);
      return ball;
    };

    scene.setHoldWater = function (ship, f) { ship.water = f * ship.holdArea; };

    // ---------- Контакты (js/main.js: pre-solve и begin-contact) ----------
    function onPreSolve(contact) {
      if (ballContact(contact)) return; // правила ядер в пробе не нужны
      const sa = shipOf(contact.getFixtureA().getBody().getUserData());
      const sb = shipOf(contact.getFixtureB().getBody().getUserData());
      if (sa && sb && sa !== sb) contact.setEnabled(false);
    }

    function onBegin(contact) {
      const bc = ballContact(contact);
      if (!bc || !bc.ball.alive || bc.fix.isSensor()) return;
      const { ball, fix, body: otherBody } = bc;
      const other = fix.getUserData() || otherBody.getUserData();
      const wm = contact.getWorldManifold(null);
      const pt = wm && wm.points && wm.points[0] ? wm.points[0] : ball.body.getPosition();
      const vb = ball.body.getLinearVelocity();
      const vo = otherBody.getLinearVelocityFromWorldPoint(pt);
      const rel = Math.hypot(vb.x - vo.x, vb.y - vo.y);
      const hitFactor = Math.pow(0.5, ball.hits);
      ball.hits++;
      if (rel < CFG.brick.minImpactSpeed || !other) return;
      const energy = 0.5 * ball.body.getMass() * rel * rel * hitFactor;
      scene.impacts.push({ ball, target: other, energy, x: pt.x, y: pt.y });
    }

    // ---------- Урон по кладке (js/main.js damageBrick / destroyBrick / shockwave) ----------
    function allBricks() {
      const out = scene.fortress.slice();
      for (const s of scene.ships) out.push(...s.bricks);
      return out;
    }
    function destroyBrick(brick) {
      if (!brick.alive) return;
      brick.alive = false;
      scene.bricksDestroyed++;
      for (const j of [...brick.joints]) Physics.breakJoint(j);
      Physics.world.destroyBody(brick.body);
    }
    function destroyBrickQuiet(brick) { // намокший или упавший на дно: не удар, в счёт не идёт
      if (!brick.alive) return;
      brick.alive = false;
      for (const j of [...brick.joints]) Physics.breakJoint(j);
      Physics.world.destroyBody(brick.body);
    }
    function damageBrick(brick, dmg) {
      brick.hp -= dmg;
      if (brick.hp <= 0) destroyBrick(brick);
    }
    function shockwave(x, y, energy) {
      const W = CFG.brick.shockwave;
      const radius = Math.min(W.maxRadius, Math.sqrt(energy) * W.radiusPerSqrtJ);
      if (radius < 0.3) return;
      for (const br of allBricks()) {
        if (!br.alive) continue;
        if (br.tag === 'mast') continue;
        const p = br.body.getPosition();
        const d = Math.hypot(p.x - x, p.y - y);
        if (d > radius) continue;
        const chance = 1 - d / radius;
        for (const j of [...br.joints]) if (Math.random() < chance * W.breakChance) Physics.breakJoint(j);
        if (d > 0.3) damageBrick(br, energy * CFG.brick.damagePerJoule * 0.15 * chance);
      }
    }
    function processImpacts() {
      const list = scene.impacts;
      scene.impacts = [];
      for (const imp of list) {
        const { ball, target, x, y, energy } = imp;
        if (target.kind === 'brick' && target.alive) {
          damageBrick(target, energy * CFG.brick.damagePerJoule * ball.B.damage);
          shockwave(x, y, energy);
        }
      }
    }

    // Лежит ли точка в трюме корабля (как Game.inHullOf)
    function inHullOf(s, p) {
      const l = s.hull.getLocalPoint(p);
      return l.y > -s.hh && l.y < s.hh + 0.05 && Math.abs(l.x) < s.halfWidthAt(Math.min(l.y, s.hh));
    }

    // ---------- Шаг (порядок js/main.js step) ----------
    scene.step = function (dt) {
      const t0 = performance.now();
      scene.time += dt;
      Physics.time = scene.time;

      // Корабли: плавучесть, вес воды в трюме, тяга
      for (const s of scene.ships) {
        const mul = 0.85 + 0.15 * (s.hp / s.maxHp);
        const sub = Physics.applyBuoyancyPoints(s.hull, s.points, s.cellH, mul);
        const poly = s.hold.map(v => s.hull.getWorldPoint(V(v.x, v.y)));
        const wp = Physics.fillVessel(poly, s.water);
        if (wp) {
          const lc = s.hull.getLocalPoint(Physics.polyCentroid(wp));
          const c = s.hull.getWorldPoint(V(lc.x * CFG.flood.slosh, lc.y));
          s.hull.applyForce(V(0, -CFG.water.density * CFG.world.gravity * s.water), c, true);
        }
        if (s.targetV !== 0 && sub > 0) {
          const v = s.hull.getLinearVelocity();
          const drag = s.targetV * CFG.water.dragX * sub * CFG.water.density;
          s.hull.applyForceToCenter(V((s.targetV - v.x) * s.hull.getMass() * 3 + drag, 0), true);
        }
      }

      // Плавучесть кирпичей и уборка намокших
      for (const br of allBricks()) {
        if (!br.alive) continue;
        const bp = br.body.getPosition();
        if (scene.ships.some(s => inHullOf(s, bp))) continue; // лежит в трюме — сухо
        const inWater = Physics.applyBuoyancySimple(br.body, br.w * br.h, br.h / 2);
        if (inWater) {
          br.wet = (br.wet || 0) + dt;
          const p = br.body.getPosition();
          if ((br.wet > 8 && p.y < CFG.water.level - 2) || br.wet > 25) destroyBrickQuiet(br);
        }
        if (br.alive && br.body.getPosition().y < CFG.water.seabedY - 3) destroyBrickQuiet(br);
      }

      // Ядра
      for (const b of scene.balls) {
        if (!b.alive || b.held) continue;
        b.age += dt;
        const p = b.body.getPosition(), v = b.body.getLinearVelocity();
        const inWater = p.y < Physics.waterY(p.x);
        if (inWater && !b.inWater) {
          if (!b.wasWet) b.hits += 2;
          b.wasWet = true;
        }
        b.inWater = inWater;
        if (b.drag && !inWater) {
          const sp = Math.hypot(v.x, v.y), f = b.drag * sp * b.body.getMass();
          b.body.applyForceToCenter(V(-f * v.x, -f * v.y), true);
        }
        if (inWater) Physics.applyBuoyancySimple(b.body, Math.PI * b.B.radius * b.B.radius, b.B.radius);
        const resting = (b.age > 3 && Math.hypot(v.x, v.y) < 0.3) || b.age > 12;
        if (resting || p.y < CFG.water.seabedY + 0.4 || p.x > CFG.world.width + 15 || p.x < -5) {
          b.alive = false;
          Physics.world.destroyBody(b.body);
        }
      }
      scene.balls = scene.balls.filter(b => b.alive);

      const t1 = performance.now();
      Physics.world.step(dt, 8, 3);
      const t2 = performance.now();
      Physics.checkJointStress(1 / dt);
      const t3 = performance.now();
      processImpacts();
      const t4 = performance.now();
      scene.timings.add(t1 - t0, t2 - t1, t3 - t2, t4 - t0);
    };

    // ---------- Метрики ----------
    scene.integrity = function () {
      let ok = 0;
      for (const b of scene.fortress) {
        if (!b.alive) continue;
        const p = b.body.getPosition();
        if (Math.hypot(p.x - b.home.x, p.y - b.home.y) < 0.6) ok++;
      }
      return scene.fortress.length ? ok / scene.fortress.length : 1;
    };
    scene.maxBrickDrift = function () {
      let m = 0;
      for (const b of scene.fortress) {
        if (!b.alive) continue;
        const p = b.body.getPosition();
        m = Math.max(m, Math.hypot(p.x - b.home.x, p.y - b.home.y));
      }
      return m;
    };
    scene.mastJointsBroken = function () {
      let n = 0;
      for (const s of scene.ships) {
        for (const mast of s.masts) {
          for (const b of mast.sections) {
            const d = b.downJoint ? b.downJoint.getUserData() : null;
            if (!b.alive || (d && d.broken === true)) n++;
          }
        }
      }
      return n;
    };
    return scene;
  }

  // ---------- Конфигурация ----------
  function cemeteryConfig() {
    return Levels.buildConfig(Levels.get('krasny-yar'), Profile.fresh());
  }
  function baseConfig(fortress) {
    const cfg = structuredClone(BASE_CFG);
    if (fortress) cfg.fortress = fortress;
    return cfg;
  }

  const rms = (sumSq, n) => (n > 0 ? Math.sqrt(sumSq / n) : 0);

  // Сценарий S3 / S3b: фрегат на воде, 35 с; withHold — ядра и вода в трюме
  function floatRun(withHold) {
    const scene = makeScene();
    scene.addShore();
    const ship = scene.addFrigate(30);
    if (withHold) {
      for (const x of [-1, 0, 1]) scene.dropInHold(ship, x);
      scene.setHoldWater(ship, 0.3);
    }
    let n = 0, sumY = 0, sumSq = 0, maxAbs = 0, n1 = 0, sq1 = 0, n2 = 0, sq2 = 0;
    for (let i = 0; i < 2100; i++) {
      scene.step(DT);
      if (scene.time >= 5) {
        const a = ship.hull.getAngle() * 180 / Math.PI;
        n++; sumY += ship.hull.getPosition().y; sumSq += a * a; maxAbs = Math.max(maxAbs, Math.abs(a));
        if (scene.time < 20) { n1++; sq1 += a * a; } else { n2++; sq2 += a * a; }
      }
    }
    const res = { hullYMean: n ? sumY / n : 0, rollRmsDeg: rms(sumSq, n), rollMaxDeg: maxAbs };
    if (withHold) {
      res.afloat = ship.hull.getPosition().y > 1.0 ? 1 : 0;
    } else {
      res.rollRms1 = rms(sq1, n1);
      res.rollRms2 = rms(sq2, n2);
    }
    res.mastJointsBroken = scene.mastJointsBroken();
    return res;
  }

  function brickResult(scene) {
    return {
      jointsTotal: scene.jointsTotal,
      jointsBroken: scene.jointsTotal - scene.jointsAlive(),
      bricksDestroyed: scene.bricksDestroyed,
      integrity: scene.integrity(),
      maxBrickDrift: scene.maxBrickDrift(),
    };
  }

  // ---------- Сценарии ----------
  function runScenario(id) {
    if (typeof Game !== 'undefined' && Game.active) throw new Error('PlanckProbe: запускать на экране меню (Game.active == true)');
    const savedCfg = CFG, savedWorld = Physics.world, savedTime = Physics.time;
    try {
      const scene = makeScene();
      switch (id) {
        case 'S1': {
          CFG = cemeteryConfig();
          scene.addShore();
          scene.addFortress();
          for (let i = 0; i < 600; i++) scene.step(DT);
          return brickResult(scene);
        }
        case 'S2': {
          CFG = cemeteryConfig();
          scene.addShore();
          scene.addFortress();
          const ys = [9.6, 10.0, 9.2, 9.6, 10.0, 9.2];
          let shot = 0;
          while (scene.time < 15.5) {
            if (shot < 6 && scene.time >= 0.5 + 2 * shot) { scene.fire(14, ys[shot], -20, 1); shot++; }
            scene.step(DT);
          }
          return brickResult(scene);
        }
        case 'S3':
          CFG = baseConfig();
          return floatRun(false);
        case 'S3b':
          CFG = baseConfig();
          return floatRun(true);
        case 'S4': {
          CFG = baseConfig();
          scene.addShore();
          const a = scene.addFrigate(18, 0.6), b = scene.addFrigate(34, -0.6);
          let vMin = Infinity;
          for (let i = 0; i < 2400; i++) {
            scene.step(DT);
            if (scene.time >= 10 && scene.time <= 30) {
              const ra = Math.abs(a.hull.getLinearVelocity().x) / 0.6;
              const rb = Math.abs(b.hull.getLinearVelocity().x) / 0.6;
              vMin = Math.min(vMin, ra, rb);
            }
          }
          return {
            passed: a.hull.getPosition().x > b.hull.getPosition().x ? 1 : 0,
            vMinRatio: isFinite(vMin) ? vMin : 0,
          };
        }
        case 'S5': {
          CFG = baseConfig({ x0: 0.6, wallCols: 10, wallRows: 12, towerCols: 2, towerRows: 6 });
          scene.addShore();
          scene.addFortress();
          for (let k = 0; k < 8; k++) scene.addFrigate(16 + 4 * k);
          let bodiesMax = 0, timingsReset = false, shots = 0;
          while (scene.time < 60) {
            if (!timingsReset && scene.time >= 5) { scene.timings.reset(); timingsReset = true; }
            if (scene.time >= 0.25 * (shots + 1)) {
              const r1 = Math.random(), r2 = Math.random();
              if (shots % 2 === 0) scene.fire(16, 11 + 2 * r1, -20, 2 * r2);
              else scene.fire(12, 14, 8 + 8 * r1, 3 * r2);
              shots++;
            }
            scene.step(DT);
            bodiesMax = Math.max(bodiesMax, Physics.world.getBodyCount());
          }
          const T = scene.timings;
          return {
            bodiesMax, joints: scene.jointsAlive(),
            stepMsMean: T.meanMs(), stepMsP95: T.p95Ms(),
            forcesMs: T.forcesMs(), worldMs: T.worldMs(), jointsMs: T.jointsMs(),
          };
        }
        default:
          throw new Error('PlanckProbe: неизвестный сценарий ' + id);
      }
    } finally {
      CFG = savedCfg;
      Physics.world = savedWorld;
      Physics.time = savedTime;
    }
  }

  // ---------- Запуск ----------
  function runAll(ids = ['S1', 'S2', 'S3', 'S3b', 'S4', 'S5'], runs = 10) {
    const scenarios = {};
    for (const id of ids) {
      const n = id === 'S2' ? runs : 1;
      const list = [];
      for (let i = 0; i < n; i++) list.push(runScenario(id));
      const mean = {};
      for (const k of Object.keys(list[0])) mean[k] = list.reduce((s, r) => s + r[k], 0) / list.length;
      scenarios[id] = { runs: list, mean };
    }
    return { engine: 'planck-1.0.0', date: new Date().toISOString(), scenarios };
  }

  window.PlanckProbe = { runScenario, runAll };
})();
