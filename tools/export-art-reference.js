// Эталоны рисунка для Flutter-порта (этап 5): шум и попиксельные заготовки веба (js/render.js, js/ground.js).
// Пишет noise, sky, caustics, sprites, ground, seabed (.json) — значения шума и выборки пикселей, числа как есть.
// Запуск: node tools/export-art-reference.js [outDir]; по умолчанию — ../../petropavlovsk_flutter/app/test/reference/art.
// Канвас — заглушка: createImageData/putImageData хранят картинку в canvas._img; Render.init не вызывается.

const fs = require('fs');
const path = require('path');
const { loadGame } = require('./node-env');

const outDir = path.resolve(process.argv[2] || path.join(__dirname, '../../petropavlovsk_flutter/app/test/reference/art'));
const { run, root } = loadGame();

run(`
  var document = {
    createElement() {
      const cv = { width: 0, height: 0, _img: null };
      const ctx = new Proxy({}, { get: (t, k) => k === 'createImageData'
        ? (w, h) => ({ width: w, height: h, data: new Uint8ClampedArray(w * h * 4) })
        : k === 'putImageData' ? img => { cv._img = img; }
        : () => ctx });
      cv.getContext = () => ctx;
      return cv;
    },
    fonts: { load: () => Promise.resolve() },
  };
  var Settings = Settings || { data: { sound: true, volume: 0.7, hints: true } };
`);
for (const f of ['js/ground.js', 'js/render.js']) {
  try { run(fs.readFileSync(path.join(root, f), 'utf8')); } catch (e) { throw new Error(`${f}: ${e.message}`); }
}

const Levels = run('Levels'), Profile = run('Profile'), Render = run('Render'), GroundArt = run('GroundArt');
const Entities = run('Entities'), Batteries = run('Batteries');
const setCfg = run('(function (cfg) { CFG = cfg; })');
const getCfg = run('(function () { return CFG; })');

function write(name, obj) {
  const text = JSON.stringify(obj, (k, v) => {
    if (typeof v === 'number' && !Number.isFinite(v)) throw new Error(`${name}: не конечное число в «${k}»`);
    return v;
  }, 1) + '\n';
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name), text);
  console.log(`${name}: ${text.length} байт`);
}

// Детерминированный LCG, зерно 777
let rs = 777;
const rnd = () => { rs = (rs * 1664525 + 1013904223) % 4294967296; return rs / 4294967296; };

// Выборка пикселей картинки: сетка nx × ny по всей картинке (от 0 до последнего пикселя по каждой оси); sum — сумма всех байт
function sampleImage(cv, nx, ny) {
  const im = cv._img, w = im.width, h = im.height, D = im.data;
  const at = (i, n, len) => n > 1 ? Math.round(i * (len - 1) / (n - 1)) : 0;
  const samples = [];
  for (let iy = 0; iy < ny; iy++) {
    const y = at(iy, ny, h);
    for (let ix = 0; ix < nx; ix++) {
      const x = at(ix, nx, w);
      const k = (y * w + x) * 4;
      samples.push({ x, y, rgba: [D[k], D[k + 1], D[k + 2], D[k + 3]] });
    }
  }
  let sum = 0;
  for (let i = 0; i < D.length; i++) sum += D[i];
  return { width: w, height: h, sum, samples };
}

const levelIds = Levels.list.map(l => l.id);

// ---------- noise ----------
{
  const ij = [-3, 0, 1, 7, 1000, 123456789], seeds = [0, 5, 0xffff];
  const hash2 = [];
  for (const seed of seeds) for (const i of ij) for (const j of ij) hash2.push({ i, j, seed, v: Render.hash2(i, j, seed) });
  const coords = [-7.3, 0, 0.5, 13.37, 95.9, 1e6 + 0.25], Ps = [6, 12, 1 << 20], nseeds = [3, 41];
  const vnoise = [], fbm = [];
  for (let k = 0; k < 40; k++) {
    const x = coords[Math.floor(rnd() * coords.length)], y = coords[Math.floor(rnd() * coords.length)];
    const P = Ps[Math.floor(rnd() * Ps.length)], seed = nseeds[Math.floor(rnd() * nseeds.length)];
    vnoise.push({ x, y, P, seed, v: Render.vnoise(x, y, P, seed) });
    for (const oct of [1, 4, 5]) fbm.push({ x, y, P, seed, oct, v: Render.fbm(x, y, P, seed, oct) });
  }
  const cell = [];
  for (let k = 0; k < 30; k++) {
    const x = (rnd() - 0.3) * 40, y = (rnd() - 0.3) * 20, seed = [3, 41, 1000][k % 3];
    const c = GroundArt.cell(x, y, seed);
    cell.push({ x, y, seed, d1: c.d1, d2: c.d2, id: c.id });
  }
  const seedOf = [...levelIds, 'menu'].map(id => ({ id, v: GroundArt.seedOf(id) }));
  write('noise.json', { hash2, vnoise, fbm, cell, seedOf });
}

// ---------- sky ----------
{
  const fogLevel = Levels.list.find(l => l.config && l.config.weather && l.config.weather.fog);
  const fogId = fogLevel ? fogLevel.id : 'fog-krasny-yar', fogVal = fogLevel ? fogLevel.config.weather.fog : 0.6;
  const cases = [];
  for (const id of ['menu', 'training', fogId]) for (const fog of [0, fogVal]) {
    let seed = 0;
    for (const ch of id) seed = Math.imul(seed, 31) + ch.charCodeAt(0) | 0; // как Render.drawClouds
    seed &= 0xffff;
    const sky = Render.buildSky(seed, fog);
    cases.push({
      id, fog, seed,
      cum: { y0: sky.cum.y0, y1: sky.cum.y1, ...sampleImage(sky.cum.img, 20, 10) },
      cir: { y0: sky.cir.y0, y1: sky.cir.y1, ...sampleImage(sky.cir.img, 20, 10) },
    });
  }
  write('sky.json', { cases });
}

// ---------- caustics ----------
write('caustics.json', {
  cases: [41, 97].map(seed => ({ seed, ...sampleImage(Render.buildCaustics(seed), 20, 10) })),
});

// ---------- sprites ----------
{
  const puffs = Render.SMOKE_COLORS.slice(0, 2).map(color => ({
    color, sprites: Render.puffSet(color).map((cv, v) => ({ variant: v, ...sampleImage(cv, 10, 10) })),
  }));
  const flames = Render.flameSet().map((cv, v) => ({ variant: v, ...sampleImage(cv, 10, 10) }));
  write('sprites.json', { puffs, flames });
}

// ---------- ground ----------
{
  const outlines = [];
  const kinds = {};
  for (const bid of Object.keys(Batteries)) {
    const lv = Levels.list.find(l => l.battery === bid);
    if (!lv) continue;
    setCfg(Levels.buildConfig(lv, Profile.fresh()));
    const cfg = getCfg(), pts = Entities.groundPoints(), seed = GroundArt.seedOf(lv.id);
    const line = GroundArt.outline(pts, seed);
    outlines.push({
      battery: bid, level: lv.id, kind: cfg.shore.kind, seed, water: cfg.water.level,
      pts, length: line.length, first: line.slice(0, 50),
    });
    kinds[cfg.shore.kind] = { seed, water: cfg.water.level };
  }
  const pixels = [];
  for (const kind of Object.keys(kinds)) {
    const { seed, water } = kinds[kind], samples = [];
    for (let k = 0; k < 100; k++) {
      const x = rnd() * 30, y = rnd() * 14 - 5;
      const d = [0, 0.1, 0.4, 3][k % 4], sl = [0, -0.5, -3][k % 3];
      const c = GroundArt.pixel(x, y, d, sl, { kind, seed, water });
      samples.push({ x, y, d, sl, rgb: c });
    }
    pixels.push({ kind, seed, water, samples });
  }
  write('ground.json', { outlines, pixels });
}

// ---------- seabed ----------
{
  const cases = [];
  for (const id of [...levelIds, 'menu']) {
    const lv = id === 'menu' ? null : Levels.get(id);
    if (lv) setCfg(Levels.buildConfig(lv, Profile.fresh()));
    Render.seabed = null;
    cases.push({ id, width: getCfg().world.width, items: Render.seabedItems(id) });
  }
  write('seabed.json', { cases });
}
