// Эталонные ответы JS для Dart-тестов Flutter-порта: прогоняет настоящие функции игры на фиксированных входах
// и пишет пары «вход → ответ» в JSON (buildconfig, workshop, profile, ballistics).
// Запуск: node tools/export-reference.js [outDir]; по умолчанию — ../../petropavlovsk_flutter/core/test/reference.
// Без Math.random: сетки и «случайные» входы — из детерминированного LCG. Игра грузится через tools/node-env.js.

const fs = require('fs');
const path = require('path');
const { loadGame } = require('./node-env');

const outDir = path.resolve(process.argv[2] || path.join(__dirname, '../../petropavlovsk_flutter/core/test/reference'));
const { run, ctx, root } = loadGame();

// js/screens.js грузим целиком (функции, MapGeo, TITLE_PLATE — DOM при загрузке не трогают): из него нужны plural и экраны
run('var Settings = Settings || { data: { sound: true, volume: 0.7, hints: true } };');
const screensSrc = fs.readFileSync(path.join(root, 'js/screens.js'), 'utf8');
run(screensSrc);

const Levels = run('Levels'), Profile = run('Profile'), Game = run('Game'), Entities = run('Entities');
const UPGRADES = run('UPGRADES'), AMMO = run('AMMO');
const lerp = run('lerp'), fmtNum = run('fmtNum'), plural = run('plural');
const setCfg = run('(function (cfg) { CFG = cfg; })');
const getCfg = run('(function () { return CFG; })');
const clone = x => ctx.structuredClone(x);

const levelsByN = [...Levels.list].sort((a, b) => a.n - b.n);
const useLevel = (id, profile = Profile.fresh()) => setCfg(Levels.buildConfig(Levels.get(id), profile));

function write(name, obj) {
  const text = JSON.stringify(obj, (k, v) => {
    if (typeof v === 'number' && !Number.isFinite(v)) throw new Error(`${name}: не конечное число в «${k}»`);
    return v;
  }, 1) + '\n';
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name), text);
}

// Детерминированный LCG, зерно 12345
function makeRng() {
  let s = 12345;
  return () => { s = (s * 1664525 + 1013904223) % 4294967296; return s / 4294967296; };
}

// ---------- 1. buildconfig.json ----------
const MID = { version: 3, treasury: 500, levels: {}, upgrades: { accuracy: 2, capacity: 5, resupply: 1, supportCount: 1, supportRange: 3, masonry: 4, rampart: 2 }, ammo: { bomb: 3, hot: 12 }, fortSpot: 'tower' };
const profiles = { zero: Profile.fresh(), max: Profile.maxed(), mid: MID };
const bcCases = [];
for (const lv of levelsByN) {
  for (const name of ['zero', 'max', 'mid']) {
    bcCases.push({ level: lv.id, profile: name, cfg: Levels.buildConfig(lv, profiles[name]) });
  }
}
write('buildconfig.json', { profiles, cases: bcCases });

// ---------- 2. workshop.json ----------
const lerpCases = [];
for (const [a, b] of [[2.5, 1.0], [0.06, 0.025], [6, 2.5], [12, 8], [60, 110], [5.5, 3], [32, 40], [2.8, 2.0], [1, 2]]) {
  for (let lvl = 0; lvl <= 5; lvl++) lerpCases.push([a, b, lvl, 5, lerp(a, b, lvl, 5)]);
}
const values = [], applies = [];
for (const key of Object.keys(UPGRADES)) {
  for (let l = 0; l <= UPGRADES[key].maxLevel; l++) {
    values.push({ key, l, text: UPGRADES[key].value(l) });
    const cfg = Levels.buildConfig(Levels.get('krasny-yar'), Profile.fresh());
    UPGRADES[key].apply(cfg, l);
    applies.push({
      key, l, playerCannon: cfg.playerCannon, powderStore: cfg.powderStore, fortGuns: cfg.fortGuns,
      brick: { jointBreakForce: cfg.brick.jointBreakForce, jointBreakTorque: cfg.brick.jointBreakTorque },
      rampart: cfg.rampart,
    });
  }
}
const fmtCases = [];
for (const x of [0, 1, 2.5, 2.05, 2.25, 12, 1.0, 0.1 + 0.2, 5.55, 1.005, 32.0, 39.999, -0.04, 1234.5678]) {
  for (const d of [1, 2]) fmtCases.push([x, d, fmtNum(x, d)]);
}
const pluralCases = [];
const pluralNs = [];
for (let n = 0; n <= 130; n++) pluralNs.push(n);
pluralNs.push(111, 112, 114, 121, 1001, 1011);
for (const n of pluralNs) pluralCases.push([n, plural(n, 'корабль', 'корабля', 'кораблей')]);
write('workshop.json', { lerp: lerpCases, values, apply: applies, fmtNum: fmtCases, plural: pluralCases });

// ---------- 3. profile.json ----------
const ops = [];
function op(name, args, fn) {
  const ret = fn();
  ops.push({ op: name, args, ret: ret === undefined ? null : clone(ret), data: clone(Profile.data) });
}
Profile.reset();
const levelOps = () => {
  for (const lv of levelsByN) op('isUnlocked', { level: lv.id }, () => Profile.isUnlocked(lv));
  for (const lv of levelsByN) op('starsMissing', { level: lv.id }, () => Profile.starsMissing(lv));
};
const statusOps = () => {
  for (const key of Object.keys(UPGRADES)) op('upgradeStatus', { key }, () => Profile.upgradeStatus(key));
  for (const type of Object.keys(AMMO)) op('ammoStatus', { type }, () => Profile.ammoStatus(type));
};
op('totalStars', {}, () => Profile.totalStars());
op('hasProgress', {}, () => Profile.hasProgress());
op('campaignDone', {}, () => Profile.campaignDone());
levelOps();
statusOps();
const win = (stars, powderSpent, extra = {}) => ({ win: true, stars, powderSpent, sunkTypes: {}, routedTypes: {}, ...extra });
const results = [
  ['training', { win: false, stars: [false, false, false], powderSpent: 20, sunkTypes: { target: 2 }, routedTypes: {} }],
  ['training', win([true, true, false], 60)],
  ['training', win([true, true, true], 45)],
  ['steamer', win([true, false, false], 70, { routedTypes: { steamer: 1 } })],
  ['squadron-enters', win([true, true, true], 80, { sunkTypes: { sloop: 2, frigate: 1 }, routedTypes: { steamer: 1 } })],
  ['signal-holds', { win: false, stars: [false, false, false], powderSpent: 90, sunkTypes: { frigate: 1, unknown: 3 }, routedTypes: {} }],
];
for (const [id, res] of results) {
  op('recordResult', { level: id, res }, () => Profile.recordResult(Levels.get(id), res));
  levelOps();
  op('totalStars', {}, () => Profile.totalStars());
}
op('buyUpgrade', { key: 'supportRange' }, () => Profile.buyUpgrade('supportRange'));
op('buyUpgrade', { key: 'supportCount' }, () => Profile.buyUpgrade('supportCount'));
op('buyUpgrade', { key: 'supportRange' }, () => Profile.buyUpgrade('supportRange'));
for (let i = 0; i < 3; i++) op('buyUpgrade', { key: 'accuracy' }, () => Profile.buyUpgrade('accuracy'));
for (const key of Object.keys(UPGRADES)) op('upgradeStatus', { key }, () => Profile.upgradeStatus(key));
for (const type of ['bomb', 'heavy', 'hot']) {
  op('ammoStatus', { type }, () => Profile.ammoStatus(type));
  op('buyAmmo', { type }, () => Profile.buyAmmo(type));
}
op('spendAmmo', { type: 'bomb' }, () => Profile.spendAmmo('bomb'));
op('spendAmmo', { type: 'bomb' }, () => Profile.spendAmmo('bomb'));
op('setFortSpot', { spot: 'tower' }, () => Profile.setFortSpot('tower'));
op('setFortSpot', { spot: 'nonsense' }, () => Profile.setFortSpot('nonsense'));
op('maxed', {}, () => Profile.maxed());

const rf = (stars, extra = {}) => ({ win: true, stars, sunkTypes: {}, routedTypes: {}, ...extra });
const rec = stars => ({ stars, won: true, plays: 1, bestPowder: 50 });
const rewardCases = [
  [rec([false, false, false]), rf([true, true, true])],
  [rec([true, false, false]), rf([true, true, false])],
  [rec([true, true, true]), rf([true, true, true])],
  [rec([false, false, false]), { win: false, stars: [true, true, true], sunkTypes: { frigate: 2, sloop: 1 }, routedTypes: {} }],
  [rec([false, false, false]), rf([false, false, false], { sunkTypes: { frigate: 1, unknown: 4 } })],
  [rec([false, true, false]), rf([true, true, false], { routedTypes: { steamer: 2, flagship: 1 } })],
  [rec([false, false, false]), rf([true, false, true], { sunkTypes: {}, routedTypes: {} })],
  [rec([false, false, true]), rf([false, false, true], { sunkTypes: { sloop: 3 } })],
  [rec([false, false, false]), rf([true, true, true], { sunkTypes: { steamer: 1, target: 5 }, routedTypes: { frigate: 1 } })],
  [rec([true, false, true]), { win: false, stars: [false, true, false], sunkTypes: { steamer: 1 }, routedTypes: { frigate: 2 } }],
].map(([record, res]) => ({ record, res, ret: Profile.rewardFor(record, res) }));

const migrateCases = [];
const v12 = v => JSON.stringify({ version: v, levels: { training: { stars: [true, true, false], won: true, plays: 2, bestPowder: 50 } }, treasury: 10 });
const v3ok = JSON.stringify({ ...Profile.fresh(), treasury: 7, levels: { training: { stars: [true, false, false], won: true, plays: 1, bestPowder: 40 } }, upgrades: { accuracy: 1 }, ammo: { bomb: 2 }, fortSpot: 'tower', extra: 42 });
const warn = ctx.console.warn;
ctx.console.warn = () => {};
try {
  for (const raw of [v12(1), v12(2), v3ok, JSON.stringify({ ...Profile.fresh(), version: 4, treasury: 3 }), '{bad json', '42', 'null', '{"treasury": 5}', '{"version": "3"}', '{"version": 0}']) {
    migrateCases.push({ raw, ret: Profile.migrate(raw) });
  }
} finally {
  ctx.console.warn = warn;
}
write('profile.json', { ops, rewardFor: rewardCases, migrate: migrateCases });

// ---------- 4. ballistics.json ----------
let rng = makeRng();
const hypot = [];
for (let i = 0; i < 300; i++) { const x = rng() * 80 - 40, y = rng() * 80 - 40; hypot.push([x, y, Math.hypot(x, y)]); }
for (const [x, y] of [[1e-300, 1e-300], [1e300, 1e300], [0, 0], [0, -3], [-0, 5]]) hypot.push([x, y, Math.hypot(x, y)]);
const trig = [];
for (let i = 0; i < 200; i++) { const th = rng() * 2.2 - 0.6; trig.push([th, Math.sin(th), Math.cos(th), Math.tan(th)]); }
const atan2 = [];
for (let i = 0; i < 100; i++) { const y = rng() * 80 - 40, x = rng() * 80 - 40; atan2.push([y, x, Math.atan2(y, x)]); }

useLevel('training');
const dragCases = [];
{
  const balls = [...Object.keys(getCfg().balls), 'nonsense'];
  for (const side of ['player', 'support', 'enemy', 'nonsense']) {
    for (const type of balls) dragCases.push([side, type, Game.dragK(side, type)]);
  }
}

function terrain(levelId) {
  useLevel(levelId);
  const CFG = getCfg();
  const groundY = [];
  for (let i = 0; i <= 260; i++) { const x = -5 + i * 0.25; groundY.push([x, Entities.groundY(x)]); }
  const speeds = CFG.powderSpeed;
  const rngT = makeRng();

  const flyArc = [];
  for (let i = 0; i < 30; i++) {
    const x = rngT() * 30, y = rngT() * 8, sp = 8 + rngT() * 14, a = -0.2 + rngT() * 1.6;
    for (const k of [0, 0.003, 0.0039]) {
      const vx = Math.cos(a) * sp, vy = Math.sin(a) * sp;
      let steps = 0;
      const samples = [];
      const ret = Game.flyArc(x, y, vx, vy, k, (px, py, pvx, pvy, t) => {
        steps++;
        if (steps % 20 === 0) samples.push([px, py, pvx, pvy, t]);
        return py < -5;
      });
      flyArc.push({ x, y, vx, vy, k, ret, steps, samples });
    }
  }

  const solveAngle = [];
  for (const dx of [5, 10, 20, 30, 45, 60]) for (const dy of [-6, -2, 0, 3]) {
    for (let p = 1; p <= 5; p++) for (const high of [false, true]) {
      solveAngle.push({ dx, dy, v: speeds[p], high, ret: Game.solveAngle(dx, dy, speeds[p], high) });
    }
  }

  const guns = [
    { name: 'player', pivot: { x: CFG.playerCannon.x, y: CFG.shore.topY + 0.6 }, L: CFG.playerCannon.barrelLength, dir: 1,
      xs: [14, 18, 22, 26, 30, 34, 38, 42, 46, 55], ys: [2.6, 3.2] },
    { name: 'ship', pivot: { x: 30, y: 3.2 }, L: 0.9, dir: -1,
      xs: [0, 4, 8, 12, 16], ys: [CFG.shore.topY + 0.5, 1.0] },
  ];
  const ks = [0, Game.dragK('player', 'iron'), Game.dragK('player', 'heavy'), Game.dragK('player', 'bomb')];
  const solveShot = [], solveFromMuzzle = [], arcClears = [];
  for (const g of guns) for (const tx of g.xs) for (const ty of g.ys) {
    const target = { x: tx, y: ty };
    for (let p = 1; p <= 5; p++) for (const high of [false, true]) for (const k of ks) {
      const v = speeds[p];
      const inp = { pivot: g.pivot, L: g.L, dir: g.dir, target, v, high, k };
      const sol = Game.solveShot(g.pivot, g.L, g.dir, target, v, high, k);
      solveShot.push({ gun: g.name, ...inp, ret: sol });
      solveFromMuzzle.push({ gun: g.name, ...inp, ret: Game.solveFromMuzzle(g.pivot, g.L, g.dir, target, v, high, k) });
      if (sol) {
        arcClears.push({ gun: g.name, pivot: g.pivot, L: g.L, dir: g.dir, th: sol.th, v, target, clear: 0.3, k,
          ret: Game.arcClears(g.pivot, g.L, g.dir, sol.th, v, target, 0.3, k) });
      }
    }
  }

  const aimOptions = [];
  const aim = (gun, pivot, L, dir, target, speedFn, minTh, maxTh, k) => {
    const speedsArr = [0, 1, 2, 3, 4, 5].map(speedFn);
    aimOptions.push({ gun, pivot, L, dir, target, speeds: speedsArr, minTh, maxTh, k,
      ret: Game.aimOptions(pivot, L, dir, target, speedFn, minTh, maxTh, k) });
  };
  for (const tx of [3, 6, 9.5, 12]) for (const ty of [3.5, 4.5]) for (const k of [0, Game.dragK('enemy', 'iron')]) {
    aim('ship', { x: 30, y: 3.2 }, 0.9, -1, { x: tx, y: ty }, p => CFG.powderSpeed[p], 0.05, CFG.ships.highArcMax, k);
  }
  for (const tx of [28, 34, 40]) {
    aim('support', { x: 9.5, y: 4 }, 0.8, 1, { x: tx, y: 3 }, p => CFG.powderSpeed[p] * 1.0, -0.3, 1.35, Game.dragK('support', 'light'));
  }
  return { level: levelId, groundY, cases: { flyArc, solveAngle, solveShot, solveFromMuzzle, arcClears, aimOptions } };
}

const terrains = { shore: terrain('krasny-yar'), harbour: terrain('aurora-defence') };
write('ballistics.json', { hypot, trig: { sincostan: trig, atan2 }, dragK: dragCases, terrains });

// ---------- 4b. screens.json (тексты экранов из js/screens.js) ----------
{
  const Screens = run('Screens'), Batteries = run('Batteries');
  const fmtTime = run('fmtTime'), rub = run('rub'), starConditions = run('starConditions'), fleetHtml = run('fleetHtml');
  const nextToPlay = run('nextToPlay'), workshopSections = run('workshopSections'), sectionCard = run('sectionCard');
  const setProfile = run('(p => { Profile.data = p; })');

  const dec = { '&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'" };
  const text = html => html.replace(/<[^>]+>/g, ' ').replace(/&(?:lt|gt|quot|#39);/g, m => dec[m]).replace(/&amp;/g, '&')
    .replace(/[ \t\r\n]+/g, ' ').trim();
  const opt = (html, re) => { const m = html.match(re); return m ? text(m[1]) : null; };
  const attr = (attrs, name) => { const m = attrs.match(new RegExp(`${name}="([^"]*)"`)); return m ? m[1] : null; };
  const dlPairs = html => [...html.matchAll(/<dt>([\s\S]*?)<\/dt>\s*<dd[^>]*>([\s\S]*?)<\/dd>/g)].map(m => [text(m[1]), text(m[2])]);
  const lis = (html, cls) => {
    const m = html.match(new RegExp(`<ul class="${cls}">([\\s\\S]*?)<\\/ul>`));
    return m ? [...m[1].matchAll(/<li>([\s\S]*?)<\/li>/g)].map(x => text(x[1])) : [];
  };
  // Кнопки из блока html (по порядку); у кнопок только data-атрибуты, которые есть
  const buttons = html => [...html.matchAll(/<button([^>]*)>([\s\S]*?)<\/button>/g)].map(m => {
    const a = m[1], classes = (attr(a, 'class') || '').split(' ');
    const b = { act: attr(a, 'data-act'), id: attr(a, 'data-id'), text: text(m[2]), primary: classes.includes('primary'), disabled: /\sdisabled(\s|$)/.test(a) };
    if (classes.includes('danger')) b.danger = true;
    for (const k of ['key', 'type', 'section', 'spot']) { const v = attr(a, `data-${k}`); if (v !== null) b[k] = v; }
    return b;
  });
  const after = (html, marker) => html.slice(html.lastIndexOf(marker));

  const sec = [0, 5, 59, 60, 75, 150, 3599];
  const rubs = [0, 15, 90, 500, 1000, 12345];
  const levelIds = levelsByN.map(l => l.id);

  const mid = clone(MID);
  levelsByN.slice(0, 3).forEach(l => { mid.levels[l.id] = { stars: [true, true, false], won: true, plays: 1, bestPowder: 50 }; });
  mid.treasury = 500;
  const maxP = clone(Profile.maxed());
  for (const l of levelsByN) maxP.levels[l.id] = { stars: [true, true, true], won: true, plays: 1, bestPowder: 50 };
  const scrProfiles = { zero: clone(Profile.fresh()), mid, max: maxP };

  const points = html => [...html.matchAll(/<g class="bat (\w+)">([\s\S]*?)<\/g>/g)].map(m => ({
    battery: null, cls: m[1], label: opt(m[2], /<text x=[^>]*>([^<]*)<\/text>/), nums: opt(m[2], /<text class="nums"[^>]*>([^<]*)<\/text>/),
  }));
  const batteryKeys = Object.keys(Batteries);

  const upgRows = html => html.split('<div class="upg">').slice(1).map(part => {
    const val = part.match(/<div class="upg-val">([\s\S]*?)<\/div>/);
    const buy = part.match(/<button class="buy[^"]*"([^>]*)>([\s\S]*?)<\/button>/);
    return {
      name: opt(part, /<b>([\s\S]*?)<\/b>/),
      now: val ? text(val[1].split('<span class="arrow">')[0]) : null,
      next: val ? opt(val[1], /<span class="next">([\s\S]*?)<\/span>/) : null,
      hint: opt(part, /<small>([\s\S]*?)<\/small>/),
      price: buy ? text(buy[2]) : null,
      canBuy: buy ? /class="buy primary"/.test(buy[0]) : false,
      why: opt(part, /<small class="why">([\s\S]*?)<\/small>/),
      maxed: /<span class="maxed">/.test(part),
      have: opt(part, /<span class="ammo-have">([\s\S]*?)<\/span>/),
    };
  });

  const byProfile = {};
  for (const [pname, prof] of Object.entries(scrProfiles)) {
    setProfile(clone(prof));
    const menuHtml = Screens.menu();
    const mapHtml = Screens.map();
    const entry = {
      nextToPlay: (nextToPlay() || {}).id || null,
      menu: { note: opt(menuHtml, /<p class="note">([\s\S]*?)<\/p>/), buttons: buttons(after(menuHtml, '<div class="col">')) },
      map: {
        chapters: [...mapHtml.matchAll(/<h3>([\s\S]*?)<\/h3>/g)].map(m => ({ title: text(m[1]) })),
        rows: [...mapHtml.matchAll(/<button class="level([^"]*)"([^>]*)>([\s\S]*?)<\/button>/g)].map(m => {
          const stars = [...m[3].matchAll(/<span class="star( on)?">/g)].map(x => !!x[1]);
          return {
            id: attr(m[2], 'data-id'), n: Number(opt(m[3], /<span class="num">([\s\S]*?)<\/span>/)), title: opt(m[3], /<b>([\s\S]*?)<\/b>/),
            sub: opt(m[3], /<small>([\s\S]*?)<\/small>/), stars: stars.length ? stars : null,
            locked: m[1].includes('locked'), next: m[1].includes('next'),
          };
        }),
        points: points(mapHtml).map((p, i) => ({ ...p, battery: batteryKeys[i] })),
        buttons: buttons(after(mapHtml, '<div class="row">')),
        winNote: opt(mapHtml, /<p class="win-note">([\s\S]*?)<\/p>/),
      },
      briefing: {},
      workshop: { intro: null, sections: [], rows: {} },
    };
    for (const lv of levelsByN) {
      const h = Screens.briefing({ level: lv });
      const spotBtn = [...h.matchAll(/<button class="on" data-act="fortSpot" data-spot="(\w+)"/g)][0];
      entry.briefing[lv.id] = {
        sub: opt(h, /<p class="sub">([\s\S]*?)<\/p>/), title: opt(h, /<h2>([\s\S]*?)<\/h2>/),
        history: (h.match(/<div class="history">([\s\S]*?)<\/div>/) ? [...h.match(/<div class="history">([\s\S]*?)<\/div>/)[1].matchAll(/<p>([\s\S]*?)<\/p>/g)].map(m => text(m[1])) : []),
        briefing: opt(h, /<\/h2>\s*(?:<div class="history">[\s\S]*?<\/div>)?\s*<p>([\s\S]*?)<\/p>\s*<dl>/),
        dl: dlPairs(h), conds: lis(h, 'conds'), spot: spotBtn ? spotBtn[1] : null,
        buttons: buttons(after(h, '<div class="row">')),
      };
    }
    const wsHtml = Screens.workshop({});
    entry.workshop.intro = opt(wsHtml, /<p class="sub">([\s\S]*?)<\/p>/);
    entry.workshop.sections = [...wsHtml.matchAll(/<button class="section[^"]*" data-act="wsSection" data-section="(\w+)">([\s\S]*?)<\/button>/g)].map(m => ({
      key: m[1], name: opt(m[2], /<b>([\s\S]*?)<\/b>/), note: opt(m[2], /<small>([\s\S]*?)<\/small>/),
      pct: Number(m[2].match(/width:(\d+)%/)[1]), foot: opt(m[2], /<span class="sec-foot">([\s\S]*?)<\/span>\s*$/),
    }));
    for (const s of entry.workshop.sections) entry.workshop.rows[s.key] = upgRows(Screens.workshop({ section: s.key }));
    byProfile[pname] = entry;
  }

  // Итоги: res — вручную, record/reward — настоящим Profile.recordResult на клоне профиля, unlocked/finished — как в js/app.js
  const resultCases = [];
  const mkRes = (lv, o) => ({
    win: true, message: 'Эскадра отбита', stars: [true, true, true], sunk: 3, total: 3, routed: 0, integrity: 0.82,
    alliesAfloat: 0, alliesTotal: 0, powderSpent: 41, shots: 20, hits: 12, accuracy: 0.6, time: 134, sunkTypes: {}, routedTypes: {}, ...o,
  });
  const addResult = (name, lvId, profileData, res) => {
    const level = Levels.get(lvId);
    const before = clone(profileData);
    setProfile(clone(profileData));
    const next = Levels.next(level);
    const wasOpen = next && Profile.isUnlocked(next);
    const { record, reward } = Profile.recordResult(level, res);
    const unlocked = next && !wasOpen && Profile.isUnlocked(next) ? next : null;
    const finished = res.win && !next;
    const html = Screens.results({ level, res, record, reward, unlocked, finished });
    const noteM = html.match(/<p class="(?:win|gate)-note">([\s\S]*?)<\/p>/);
    resultCases.push({
      name,
      input: { levelId: lvId, profileBefore: before, profile: clone(Profile.data), res, record: clone(record), reward, unlocked: unlocked ? unlocked.id : null, finished },
      out: {
        h2: opt(html, /<h2[^>]*>([\s\S]*?)<\/h2>/), sub: opt(html, /<p class="sub">([\s\S]*?)<\/p>/), note: noteM ? text(noteM[1]) : null,
        conds: lis(html, 'conds'), dl: dlPairs(html), recordNote: opt(html, /<p class="note">([\s\S]*?)<\/p>/),
        buttons: buttons(after(html, '<div class="row">')),
      },
    });
  };
  const wonProfile = (ids, stars, treasury = 0) => {
    const p = clone(Profile.fresh());
    for (const id of ids) p.levels[id] = { stars: [...stars], won: true, plays: 1, bestPowder: 50 };
    p.treasury = treasury;
    return p;
  };
  const lastOf = c => levelsByN.filter(l => l.chapter === c).pop();
  const idsBefore = lv => levelsByN.filter(l => l.n < lv.n).map(l => l.id);
  const lastLv = levelsByN[levelsByN.length - 1];
  const aurora = levelsByN.find(l => Levels.batteryOf(l).key === 'aurora' || l.scene === 'harbour' || l.id === 'aurora-defence');
  const ch1 = lastOf(1);

  addResult('first win, 3 new stars', 'training', scrProfiles.zero,
    mkRes(null, { sunk: 5, total: 5, integrity: 1, sunkTypes: { target: 5 }, powderSpent: 30, shots: 12, hits: 10, accuracy: 10 / 12 }));
  addResult('win, no new stars', 'training', wonProfile(['training'], [true, true, true], 120),
    mkRes(null, { sunk: 5, total: 5, stars: [true, false, false], sunkTypes: { target: 5 }, powderSpent: 70, time: 61 }));
  addResult('loss with sunk', 'steamer', wonProfile(['training'], [true, true, false], 90),
    mkRes(null, { win: false, message: 'Крепость разрушена', stars: [false, false, false], sunk: 1, total: 3, integrity: 0.3, sunkTypes: { sloop: 1 }, powderSpent: 25, shots: 9, hits: 3, accuracy: 1 / 3, time: 75 }));
  addResult('harbour battle, allies afloat', aurora.id, wonProfile(idsBefore(aurora), [true, true, false], 400),
    mkRes(null, { win: true, message: 'Аврора устояла', sunk: 2, total: 4, routed: 1, routedTypes: { steamer: 1 }, sunkTypes: { frigate: 2 }, integrity: null, alliesAfloat: 2, alliesTotal: 2, powderSpent: 58, shots: 33, hits: 15, accuracy: 15 / 33, time: 60 }));
  addResult('last battle, campaign finished', lastLv.id, wonProfile(idsBefore(lastLv), [true, true, true], 800),
    mkRes(null, { sunk: 4, total: 6, routed: 2, routedTypes: { flagship: 1, steamer: 1 }, sunkTypes: { frigate: 3, sloop: 1 }, integrity: 0.55, powderSpent: 120, time: 3599 }));
  addResult('win opens a new chapter', ch1.id, wonProfile(idsBefore(ch1), [true, true, true], 200),
    mkRes(null, { sunk: 3, total: 3, sunkTypes: { sloop: 3 } }));
  let gated = null;
  for (let c = 1; c < levelsByN[levelsByN.length - 1].chapter && !gated; c++) {
    const L = lastOf(c);
    if (idsBefore(L).length * 1 + 1 < Levels.chapters[c + 1].stars) gated = L;
  }
  if (!gated) throw new Error('screens.json: не найден бой, после победы в котором следующей главе не хватает звёзд');
  addResult('win, next chapter needs more stars', gated.id, wonProfile(idsBefore(gated), [true, false, false], 150),
    mkRes(null, { stars: [true, false, false], sunk: 2, total: 2, sunkTypes: { frigate: 2 } }));
  addResult('no shots fired', 'training', scrProfiles.zero,
    mkRes(null, { win: false, message: 'Время вышло', stars: [false, false, false], sunk: 0, total: 5, integrity: 1, powderSpent: 0, shots: 0, hits: 0, accuracy: 0, time: 5 }));
  setProfile(clone(Profile.fresh()));

  const fleet = {}, conds = {};
  for (const lv of levelsByN) { conds[lv.id] = starConditions(lv); fleet[lv.id] = lis(fleetHtml(lv), 'fleet'); }
  write('screens.json', {
    fmtTime: sec.map(n => [n, fmtTime(n)]),
    rub: rubs.concat(12345).filter((n, i, a) => a.indexOf(n) === i).map(n => [n, rub(n)]),
    starConditions: conds,
    fleet,
    profiles: scrProfiles,
    byProfile,
    results: resultCases,
  });
  console.log(`screens.json: levels=${levelIds.length} profiles=${Object.keys(scrProfiles).length} results=${resultCases.length}`);
}

// ---------- Сводка ----------
const count = o => Object.entries(o).map(([k, v]) => `${k}=${Array.isArray(v) ? v.length : '-'}`).join(' ');
console.log(`buildconfig.json: cases=${bcCases.length}`);
console.log(`workshop.json: ${count({ lerp: lerpCases, values, apply: applies, fmtNum: fmtCases, plural: pluralCases })}`);
console.log(`profile.json: ops=${ops.length} rewardFor=${rewardCases.length} migrate=${migrateCases.length}`);
for (const [name, t] of Object.entries(terrains)) console.log(`ballistics.json ${name}: groundY=${t.groundY.length} ${count(t.cases)}`);
console.log(`ballistics.json: hypot=${hypot.length} sincostan=${trig.length} atan2=${atan2.length} dragK=${dragCases.length}`);

// ---------- 5. entities.json (настоящая физика planck, отдельный контекст) ----------
{
  const ph = loadGame(undefined, { physics: true, seed: 1 });
  const pGame = ph.run('Game'), pEntities = ph.run('Entities'), pPhysics = ph.run('Physics'), pLevels = ph.run('Levels'), pProfile = ph.run('Profile');
  const pCfg = ph.run('(function () { return CFG; })');
  const v2 = p => ({ x: p.x, y: p.y });
  const joints = bricks => { const set = new Set(); for (const b of bricks) for (const j of b.joints) set.add(j); return set.size; };
  const sumMass = bricks => bricks.reduce((a, b) => a + b.body.getMass(), 0);

  const shipData = s => {
    const byTag = {};
    for (const b of s.bricks) {
      const t = b.tag || 'none';
      const e = byTag[t] || (byTag[t] = { count: 0, mass: 0 });
      e.count++; e.mass += b.body.getMass();
    }
    return {
      type: s.type, facing: s.facing,
      mass: s.hull.getMass(), localCenter: v2(s.hull.getLocalCenter()), inertia: s.hull.getInertia(),
      pointCount: s.points.length, cellH: s.cellH, holdArea: s.holdArea, hold: s.hold.map(v2),
      halfWidthTop: s.halfWidthAt(s.hh), hh: s.hh,
      bricks: { total: s.bricks.length, mass: sumMass(s.bricks), joints: joints(s.bricks), byTag },
      masts: s.masts.map(m => ({ h: m.h, sections: m.sections.length })),
      flagMast: s.masts.indexOf(s.flagMast),
      cannons: s.cannons.map(g => ({ local: v2(g.local), barrelRel: g.barrelRel })),
      wheel: s.wheel ? { local: v2(s.wheel.local), r: s.wheel.r } : null,
      menMax: s.menMax, maxHp: s.maxHp,
    };
  };

  const levels = [];
  for (const lv of pLevels.list) {
    pGame.start(lv, pProfile.fresh());
    const cfg = pCfg();
    const fort = pGame.fortress;
    let jointCount = 0;
    for (let j = pPhysics.world.getJointList(); j; j = j.getNext()) if (j.getUserData()) jointCount++;
    const c = pGame.cannon;
    levels.push({
      id: lv.id, n: lv.n, scene: cfg.scene,
      groundPoints: pEntities.groundPoints().map(v2),
      fortress: {
        bricks: fort.length, jointsWithUserData: jointCount, totalMass: sumMass(fort),
        home: fort.slice(0, 3).map(b => v2(b.home)),
      },
      fortGunSpots: (pEntities.fortGunSpots || []).map(p => ({ x: p.x, y: p.y, key: p.key })),
      fortGuns: pGame.fortGuns.map(g => ({ position: v2(g.body.getPosition()), pivotLocal: v2(g.pivotLocal), host: g.host ? g.host.name : null })),
      rampart: pGame.rampart ? { verts: pGame.rampart.verts.map(v2), level: pGame.rampart.level } : null,
      cannon: { pivot: v2(c.pivot), angle: c.angle, powder: c.powder, host: c.host ? true : false },
      allies: pGame.allies.map(shipData),
    });
    pGame.stop();
  }

  // Типы кораблей — на конфигурации боя krasny-yar; свои (aurora, dvina) — носом вправо
  pGame.start(pLevels.get('krasny-yar'), pProfile.fresh());
  const cfg = pCfg();
  const shipTypes = Object.keys(cfg.ships).filter(k => cfg.ships[k] && typeof cfg.ships[k] === 'object' && cfg.ships[k].scale);
  const ships = {};
  for (const type of shipTypes) {
    pPhysics.create();
    pGame.ships = []; pGame.balls = [];
    const facing = (type === 'aurora' || type === 'dvina') ? 1 : -1;
    ships[type] = shipData(pEntities.createShip(type, 30, 20, { facing }));
  }
  const balls = {};
  for (const t of Object.keys(cfg.balls)) {
    pPhysics.create();
    const b = pEntities.createBall(t, 'player', 0, 10, 0, 0, cfg.balls[t].shard ? { mass: 1 } : {});
    const fix = b.body.getFixtureList();
    balls[t] = { mass: b.body.getMass(), radius: cfg.balls[t].radius, bullet: b.body.isBullet(), filterGroupIndex: fix.getFilterGroupIndex() };
  }
  pGame.stop();
  write('entities.json', { levels, ships, balls });
  console.log(`entities.json: levels=${levels.length} ships=${Object.keys(ships).join(',')} balls=${Object.keys(balls).join(',')}`);
}
