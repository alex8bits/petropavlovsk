// Сценарии механики M1–M8 на настоящей физике planck в Node: эталон веба для Dart-порта (mechanics_web.json).
// Запуск: node tools/mechanics-node.js [--only M1,M2] [--seeds 20] [--out <file>]
// Каждый сценарий — новый контекст (loadGame с physics, зерно 1..N), бой на уровне сценария, спавн отключён, корабль стоит
// (stopX = x), стрельба кораблей и пушек крепости выключена, игрок не стреляет. Шаг — Game.step(1/60).
// Метрика, которая не наступила за срок, записывается длительностью сценария (после события). JSON без NaN/Infinity.
// Параметры сценариев — в SCENARIOS: Dart-порт повторяет их дословно.

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
const { loadGame } = require('./node-env');

const SCENARIOS = {
  common: { dt: 1 / 60, settle: 2, shipType: 'frigate', shipX: 30 },
  M1: { level: 'training', duration: 90, igniteLocalX: 0, igniteLocalY: 'hh', ignitePower: 'CFG.fire.ignite' }, // палуба (верх корпуса), сила как у калёного ядра с heat 1
  M2: { level: 'training', duration: 90, holeDx: [-1, 1], holeDy: 0.05 }, // точки днища: local (±1, −hh + 0.05)
  M3: { level: 'training', duration: 60, fullFraction: 0.99, underDepth: 1 },
  M4: { level: 'training', duration: 40, offsets: [-0.6, 0, 0.6], dy: 0.3, vy: -1 },
  M5: { level: 'training', duration: 3, gapLeft: 0.5 },
  M6: { level: 'training', duration: 90, shipX: 30, stopX: 20, hpFraction: 0.25 },
  M7: { level: 'signal-holds', duration: 5, from: { x: 35, y: 3 }, powder: 5, columnTol: 0.5 }, // цель: кирпич морской колонны (x не дальше columnTol от наибольшего) со средней по высоте строкой
  M8: { level: 'training', duration: 25, heelDeg: [30, 40], K: 30000, D: 3000, rampSeconds: 5, lastSeconds: 10 }, // τ = (θ* − θ)·K − ω·D, θ* растёт от 0 до heelDeg за rampSeconds (рывок сразу на полный угол ломал мачты в первый шаг)
};

const args = process.argv.slice(2);
const opt = (name, def) => { const i = args.indexOf(`--${name}`); return i < 0 ? def : args[i + 1]; };
const only = opt('only', null) ? opt('only').split(',') : null;
const seeds = Number(opt('seeds', 20));
const out = path.resolve(opt('out', path.join(__dirname, '../../petropavlovsk_flutter/core/test/reference/mechanics_web.json')));

// Сцена: контекст игры, бой, корабль (если нужен)
function scene(seed, S, { ship = true, shipX, stopX } = {}) {
  const g = loadGame(undefined, { physics: true, seed });
  const o = { g, Game: g.run('Game'), Entities: g.run('Entities'), Physics: g.run('Physics'), Levels: g.run('Levels'), Profile: g.run('Profile'),
    V: g.run('V'), cfg: g.run('(function () { return CFG; })') };
  o.Game.start(o.Levels.get(S.level), o.Profile.fresh());
  o.Game.paused = true;
  o.cfg().fleet.forEach(e => { e.t += 1e6; });
  o.Game.fortGuns.forEach(gun => { gun.reload = 1e9; });
  if (ship) {
    const C = SCENARIOS.common, x = shipX ?? C.shipX;
    const s = o.Entities.createShip(C.shipType, x, stopX ?? x, {});
    s.cannons.forEach(gun => { gun.fireTimer = 1e9; });
    o.Game.ships.push(s);
    o.s = s;
  }
  o.step = () => o.Game.step(SCENARIOS.common.dt);
  o.run = seconds => { const n = Math.round(seconds / SCENARIOS.common.dt); for (let i = 0; i < n; i++) o.step(); };
  return o;
}

// Шагает до срока; check(t) вызывается после каждого шага (t — секунды после события); true — досрочный выход
function loop(o, duration, check) {
  const n = Math.round(duration / SCENARIOS.common.dt);
  for (let i = 1; i <= n; i++) {
    o.step();
    if (check(i * SCENARIOS.common.dt)) return;
  }
}

const runners = {
  M1(seed) {
    const P = SCENARIOS.M1, o = scene(seed, P), s = o.s;
    o.run(SCENARIOS.common.settle);
    const w = s.hull.getWorldPoint(o.V(P.igniteLocalX, s.hh)); // igniteLocalY: 'hh'
    o.Game.ignite(s, w.x, w.y, o.cfg().fire.ignite); // ignitePower: 'CFG.fire.ignite'
    let out = null;
    loop(o, P.duration, t => { if (out === null && s.fires.length === 0) out = t; return false; });
    return { hullLossPct: (s.maxHp - s.hp) / s.maxHp * 100, fireOutT: out ?? P.duration };
  },
  M2(seed) {
    const P = SCENARIOS.M2, o = scene(seed, P), s = o.s;
    o.run(SCENARIOS.common.settle);
    for (const dx of P.holeDx) {
      const w = s.hull.getWorldPoint(o.V(dx, -s.hh + P.holeDy));
      o.Game.holeHull(s, w.x, w.y);
    }
    let max = 0;
    loop(o, P.duration, () => { max = Math.max(max, s.water / s.holdArea * 100); return false; });
    return { maxWaterPct: max, sunk: s.alive ? 0 : 1 };
  },
  M3(seed) {
    const P = SCENARIOS.M3, o = scene(seed, P), s = o.s;
    o.run(SCENARIOS.common.settle);
    o.Game.killShip(s);
    let tFull = null, tUnder = null, tRemoved = null;
    loop(o, P.duration, t => {
      if (tFull === null && s.water >= P.fullFraction * s.holdArea) tFull = t;
      const p = s.hull.getPosition();
      if (tUnder === null && p.y < o.Physics.waterY(p.x) - P.underDepth) tUnder = t;
      if (tRemoved === null && s.removed) { tRemoved = t; return true; }
      return false;
    });
    return { tFull: tFull ?? P.duration, tUnder: tUnder ?? P.duration, tRemoved: tRemoved ?? P.duration };
  },
  M4(seed) {
    const P = SCENARIOS.M4, o = scene(seed, P), s = o.s;
    o.run(SCENARIOS.common.settle);
    const c = s.hull.getPosition();
    const balls = P.offsets.map(dx => {
      const b = o.Entities.createBall('iron', 'enemy', c.x + dx, c.y + P.dy, 0, P.vy);
      o.Game.balls.push(b);
      return b;
    });
    const gone = balls.map(() => null);
    loop(o, P.duration, t => {
      balls.forEach((b, i) => { if (gone[i] === null && !b.alive) gone[i] = t; });
      return gone.every(x => x !== null);
    });
    const sorted = gone.map(x => x ?? P.duration).sort((a, b) => a - b);
    return { tGone1: sorted[0], tGone2: sorted[1], tGone3: sorted[2] };
  },
  M5(seed) {
    const P = SCENARIOS.M5, o = scene(seed, P), s = o.s, Game = o.Game;
    o.run(SCENARIOS.common.settle);
    // Осколки, попавшие в корабль (корпус, доски, пушки, колесо): считаются по ударам, по одному разу на осколок
    const hitShards = new Set(), orig = Game.processImpacts;
    Game.processImpacts = function () {
      for (const imp of this.impacts) {
        if (imp.ball.B.shard && (this.shipOf(imp.target) === s || imp.target.ship === s)) hitShards.add(imp.ball);
      }
      return orig.call(this);
    };
    const hw = s.halfWidthAt(s.hh);
    const w = s.hull.getWorldPoint(o.V(-hw - P.gapLeft, s.hh)); // слева от борта на высоте палубы
    const bomb = o.Entities.createBall('bomb', 'player', w.x, w.y, 0, 0);
    Game.balls.push(bomb);
    Game.explode(bomb);
    loop(o, P.duration, () => false);
    return { hullDmg: s.maxHp - s.hp, shardsHit: hitShards.size, menLost: s.menMax - s.men, gunsDown: s.cannons.filter(c => !c.alive).length };
  },
  M6(seed) {
    const P = SCENARIOS.M6, o = scene(seed, P, { shipX: P.shipX, stopX: P.stopX }), s = o.s;
    o.run(SCENARIOS.common.settle);
    s.hp = s.maxHp * P.hpFraction;
    let tEdge = null;
    loop(o, P.duration, t => {
      if (s.removed || o.Game.shipLeftEdge(s) > o.cfg().world.width) { tEdge = t; return true; }
      return false;
    });
    return { tEdge: tEdge ?? P.duration };
  },
  M7(seed) {
    const P = SCENARIOS.M7, o = scene(seed, P, { ship: false }), Game = o.Game, cfg = o.cfg();
    const fort = Game.fortress;
    // Средний кирпич кладки (по индексу) — в башне, за 33 м от пушки корабля: не достаётся; берём морскую колонну стены
    const maxX = Math.max(...fort.map(b => b.body.getPosition().x));
    const column = fort.filter(b => b.body.getPosition().x >= maxX - P.columnTol).sort((a, b) => a.body.getPosition().y - b.body.getPosition().y);
    const mid = column[Math.floor((column.length - 1) / 2)];
    const target = { x: mid.body.getPosition().x, y: mid.body.getPosition().y };
    const v = cfg.powderSpeed[P.powder] * cfg.balls.iron.speedMul;
    const k = Game.dragK('enemy', 'iron');
    const sol = Game.solveShot({ x: P.from.x, y: P.from.y }, 0, -1, target, v, false, k);
    if (!sol) throw new Error('M7: цель не достаётся');
    const countJoints = () => { const set = new Set(); for (const b of fort) for (const j of b.joints) set.add(j); return set.size; };
    const joints0 = countJoints();
    const ball = o.Entities.createBall('iron', {}, P.from.x, P.from.y, -Math.cos(sol.th) * v, Math.sin(sol.th) * v);
    ball.drag = k;
    Game.balls.push(ball);
    o.run(P.duration);
    return { bricksLost: fort.filter(b => !b.alive).length, jointsBroken: joints0 - countJoints(), integrity: Game.fortressIntegrity() };
  },
  M8(seed) {
    const P = SCENARIOS.M8, res = {};
    for (const deg of P.heelDeg) {
      const o = scene(seed, P), s = o.s;
      o.run(SCENARIOS.common.settle);
      const full = deg * Math.PI / 180, n = Math.round(P.duration / SCENARIOS.common.dt), from = n - Math.round(P.lastSeconds / SCENARIOS.common.dt);
      let sum = 0, heel = 0, cnt = 0;
      for (let i = 0; i < n; i++) {
        const target = full * Math.min(1, i * SCENARIOS.common.dt / P.rampSeconds);
        const tau = (target - s.hull.getAngle()) * P.K - s.hull.getAngularVelocity() * P.D;
        s.hull.applyTorque(tau, true);
        o.step();
        if (i >= from) { sum += s.inflow / s.holdArea * 100; heel += s.hull.getAngle(); cnt++; }
      }
      res[`inflowPctPerS${deg}`] = sum / cnt;
      res[`heelDeg${deg}`] = heel / cnt * 180 / Math.PI;
    }
    return res;
  },
};

let webCommit = 'unknown';
try { webCommit = execSync('git rev-parse --short HEAD', { cwd: path.resolve(__dirname, '..'), encoding: 'utf8' }).trim(); } catch (e) { /* не git */ }

const result = { webCommit, seeds, params: SCENARIOS, scenarios: {} };
for (const name of Object.keys(runners)) {
  if (only && !only.includes(name)) continue;
  const t0 = Date.now(), values = {};
  for (let seed = 1; seed <= seeds; seed++) {
    const r = runners[name](seed);
    for (const [k, v] of Object.entries(r)) {
      if (!Number.isFinite(v)) throw new Error(`${name}/${k}: не конечное число (${v})`);
      (values[k] || (values[k] = [])).push(v);
    }
  }
  const metrics = {};
  for (const [k, vs] of Object.entries(values)) {
    metrics[k] = { mean: vs.reduce((a, b) => a + b, 0) / vs.length, min: Math.min(...vs), max: Math.max(...vs), values: vs };
  }
  result.scenarios[name] = { metrics };
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, JSON.stringify(result, null, 1) + '\n');
  console.log(`${name} (${((Date.now() - t0) / 1000).toFixed(1)} с): ` + Object.entries(metrics).map(([k, m]) => `${k}=${m.mean.toFixed(3)} [${m.min.toFixed(3)}..${m.max.toFixed(3)}]`).join(' '));
}
console.log(`Записано: ${out}`);
