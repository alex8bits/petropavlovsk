// Десант: люди без тел planck (только координаты и состояния), порча пушек батареи
// и отход к шлюпкам. Числа — CFG.landing поверх CFG.landingDefaults (см. levels.js, config.js).
// Шаг, урон и сброс вызывает Game (main.js); рисует Render. Ядро игрока убивает людей и бьёт пушки только
// при первом касании площадки (sweepBall или onImpact — что раньше, пометка ball.landingHit); дальше — лишь пугает.
const Landing = {
  active: false,
  P: null,
  men: [],
  guns: [],
  total: 0, left: 0, leaving: false, routedByLoss: false,

  reset() {
    if (!CFG.landing) { this.active = false; this.men = []; this.guns = []; return; }
    const P = this.P = { ...CFG.landingDefaults, ...CFG.landing };
    this.guns = P.guns.map(x => ({ x, wreck: 0, step: 0, hp: P.gunHp, lost: false, lostBy: null, fallT: 0 }));
    this.men = [];
    for (let i = 0; i < P.men; i++) {
      const gi = i % this.guns.length;
      const x = this.guns[gi].x + (Math.random() - 0.5) * 1.2;
      this.men.push({ x: Math.max(P.area[0], Math.min(P.area[1], x)), gun: gi, state: 'walk', t: 0, dir: 1, phase: Math.random() * 6 });
    }
    this.total = P.men;
    this.left = 0;
    this.leaving = false;
    this.routedByLoss = false;
    this.active = true;
  },

  stop() { this.active = false; this.men = []; this.guns = []; },

  alive() { return this.men.reduce((n, m) => n + (m.state === 'dead' ? 0 : 1), 0); },
  workers(gi) { return this.men.reduce((n, m) => n + (m.state === 'work' && m.gun === gi ? 1 : 0), 0); },
  nearestGun(x) {
    let best = -1, bd = Infinity;
    this.guns.forEach((g, i) => {
      if (g.lost) return;
      const d = Math.abs(g.x - x);
      if (d < bd) { bd = d; best = i; }
    });
    return best;
  },
  gunsLost() { return this.guns.filter(g => g.lost).length; },
  gunsSaved() { return this.guns.filter(g => !g.lost).length; },
  allLost() { return this.guns.length > 0 && this.guns.every(g => g.lost); },

  startLeave() {
    this.leaving = true;
    for (const m of this.men) if (m.state !== 'dead') m.state = 'leave';
  },
  kill(m) { m.state = 'dead'; m.t = 0; },
  scare(m, fromX) {
    if (m.state === 'dead' || m.state === 'leave') return;
    m.state = 'flee';
    m.t = this.P.fleeTime;
    m.dir = Math.sign(m.x - fromX) || (Math.random() < 0.5 ? -1 : 1);
  },

  step(dt, playing) {
    if (!this.active) return;
    const P = this.P;
    const clampX = x => Math.max(P.area[0], Math.min(P.area[1], x));
    for (const m of this.men) {
      if (m.state === 'walk' || m.state === 'wait' || m.state === 'work') {
        if (this.guns[m.gun] && this.guns[m.gun].lost) {
          const ni = this.nearestGun(m.x);
          if (ni < 0) { if (m.state !== 'wait') m.state = 'wait'; continue; }
          m.gun = ni;
          m.state = 'walk';
        }
      }
      if (m.state === 'walk') {
        const g = this.guns[m.gun];
        const dx = g.x - m.x;
        if (Math.abs(dx) > 0.3) {
          m.x = clampX(m.x + Math.sign(dx) * P.walkSpeed * dt);
          m.phase += dt * 8;
        } else {
          m.state = this.workers(m.gun) < P.crewPerGun ? 'work' : 'wait';
        }
      } else if (m.state === 'wait') {
        if (this.workers(m.gun) < P.crewPerGun) m.state = 'work';
      } else if (m.state === 'flee') {
        m.t -= dt;
        m.x = clampX(m.x + m.dir * P.fleeSpeed * dt);
        m.phase += dt * 12;
        if (m.t <= 0) m.state = 'walk';
      } else if (m.state === 'dead') {
        m.t += dt;
      } else if (m.state === 'leave') {
        const dx = P.edgeX - m.x;
        if (Math.abs(dx) > 0.1) {
          m.x += Math.sign(dx) * P.walkSpeed * dt;
          m.phase += dt * 8;
        } else {
          m.gone = true;
          this.left++;
        }
      }
    }
    this.men = this.men.filter(m => !m.gone && !(m.state === 'dead' && m.t > P.deadTime));

    if (playing) {
      this.guns.forEach((g, i) => {
        if (g.lost) return;
        g.wreck += this.workers(i) * P.wreckRate * dt;
        if (g.step < P.steps.length && g.wreck >= P.steps[g.step]) {
          g.step++;
          Sound.event('wood', { x: g.x, power: 0.5 });
        }
        if (g.wreck >= 1) {
          g.wreck = 1;
          g.lost = true;
          g.lostBy = 'wreck';
          Sound.event('metal', { x: g.x, power: 0.9 });
          Particles.debris(g.x, Entities.groundY(g.x) + 0.3, [60, 60, 60], 10);
        }
      });
    }
    for (const g of this.guns) if (g.lostBy === 'wreck') g.fallT += dt;

    if (playing && !this.leaving && this.alive() <= Math.floor(this.total * P.rout)) {
      this.routedByLoss = true;
      this.startLeave();
    }
  },

  // Пушка разбита выстрелом или взрывом
  shootGun(g) {
    g.lost = true;
    g.lostBy = 'shot';
    Particles.debris(g.x, Entities.groundY(g.x) + 0.3, [60, 60, 60], 10);
    Sound.event('metal', { x: g.x, power: 0.9 });
  },

  // Одно ядро — один удар: убивает людей и бьёт пушки только первое касание площадки
  // (ball.landingHit — общий для onImpact и sweepBall), отскоки и прокат лишь пугают
  onImpact(ball, x, y, energy, damage) {
    if (!this.active || x < this.P.area[0] - 1 || x > this.P.area[1] + 1) return;
    const P = this.P;
    const first = !ball.landingHit;
    ball.landingHit = true;
    const k = Math.max(0.4, Math.min(1.3, Math.sqrt(energy / 400)));
    const killR = first ? P.killRadius * k : 0, scareR = P.scareRadius * k;
    for (const m of this.men) {
      if (m.state === 'dead' || m.state === 'leave') continue;
      const d = Math.abs(m.x - x);
      if (d < killR) this.kill(m);
      else if (d < scareR) this.scare(m, x);
    }
    if (!first) return;
    for (const g of this.guns) {
      if (g.lost || Math.abs(g.x - x) >= P.gunHitRadius) continue;
      g.hp -= energy * CFG.ships.gunDamagePerJoule * damage;
      if (g.hp <= 0) this.shootGun(g);
    }
  },

  onBlast(x, y) {
    if (!this.active) return;
    const P = this.P, R = CFG.blast.radius;
    for (const m of this.men) {
      if (m.state === 'dead' || m.state === 'leave') continue;
      const d = Math.hypot(m.x - x, Entities.groundY(m.x) + 0.4 - y);
      if (d < R && Math.random() < 1 - d / R) this.kill(m);
      else if (d < P.blastScare) this.scare(m, x);
    }
    for (const g of this.guns) {
      if (g.lost) continue;
      const dist = Math.hypot(g.x - x, Entities.groundY(g.x) + 0.4 - y);
      const kg = Math.max(0, 1 - Math.max(0, dist - 0.3) / R);
      if (kg <= 0) continue;
      g.hp -= CFG.blast.gun * kg;
      if (g.hp <= 0) this.shootGun(g);
    }
  },

  sweepBall(ball, px, py, speed, radius) {
    if (!this.active) return;
    const P = this.P;
    if (speed < CFG.brick.minImpactSpeed || px < P.area[0] || px > P.area[1]) return;
    if (py - Entities.groundY(px) > P.sweepHeight) return;
    const first = !ball.landingHit;
    ball.landingHit = true;
    for (const m of this.men) {
      if (m.state === 'dead' || m.state === 'leave') continue;
      const d = Math.abs(m.x - px);
      if (first && d < radius + 0.25) this.kill(m);
      else if (d < 1.5) this.scare(m, px);
    }
  },
};
