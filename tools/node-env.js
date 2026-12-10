// Загрузчик скриптов игры в Node: грузит js/*.js и levels/*.js в один vm-контекст, как index.html в браузере.
// Без опций — без planck, физики и отрисовки: нужен выгрузкам данных (tools/export-data.js) для Flutter-порта.
// С { physics: true } — ещё planck 1.0.0 (tools/.cache/planck.min.js или PLANCK_JS), js/physics.js, заглушки Sound и Settings,
// и tools/bot.js: бой (Game.start/step) и бот работают без браузера. { seed } — детерминированный Math.random.
// Заглушено: localStorage (память в объекте), console и structuredClone — всё, что трогают скрипты при загрузке.

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const PLANCK_URL = 'https://cdn.jsdelivr.net/npm/planck@1.0.0/dist/planck.min.js';
const CACHE_FILE = path.join(__dirname, '.cache', 'planck.min.js');

// Файлы в порядке загрузки, как в index.html; уровни — по имени (порядок файлов задаёт порядок Levels.add)
function scriptFiles(root, physics = false) {
  const levels = fs.readdirSync(path.join(root, 'levels'))
    .filter(f => f.endsWith('.js')).sort()
    .map(f => `levels/${f}`);
  return ['js/config.js', ...(physics ? ['js/physics.js'] : []), 'js/tutorial.js', 'js/entities.js', 'js/main.js', 'js/profile.js', 'js/levels.js', ...levels];
}

// Путь к planck: PLANCK_JS или tools/.cache/planck.min.js (нет файла — скачивается с jsdelivr синхронно, через дочерний node)
function ensurePlanck() {
  if (process.env.PLANCK_JS) {
    if (!fs.existsSync(process.env.PLANCK_JS)) throw new Error(`PLANCK_JS не найден: ${process.env.PLANCK_JS}`);
    return process.env.PLANCK_JS;
  }
  if (fs.existsSync(CACHE_FILE)) return CACHE_FILE;
  fs.mkdirSync(path.dirname(CACHE_FILE), { recursive: true });
  const code = `require('https').get(${JSON.stringify(PLANCK_URL)}, r => {
    if (r.statusCode !== 200) { console.error('HTTP ' + r.statusCode); process.exit(1); }
    const c = []; r.on('data', d => c.push(d)); r.on('end', () => require('fs').writeFileSync(${JSON.stringify(CACHE_FILE)}, Buffer.concat(c)));
  }).on('error', e => { console.error(e.message); process.exit(1); });`;
  const res = require('child_process').spawnSync(process.execPath, ['-e', code], { encoding: 'utf8' });
  if (res.status !== 0 || !fs.existsSync(CACHE_FILE)) {
    throw new Error(`Не удалось скачать planck (${(res.stderr || '').trim()}): положите planck 1.0.0 в tools/.cache/planck.min.js или укажите PLANCK_JS`);
  }
  return CACHE_FILE;
}

// Детерминированный генератор mulberry32
function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function loadGame(root = path.resolve(__dirname, '..'), { physics = false, seed = null } = {}) {
  const store = {};
  const ctx = vm.createContext({
    console,
    structuredClone,
    localStorage: {
      getItem: k => (k in store ? store[k] : null),
      setItem: (k, v) => { store[k] = String(v); },
      removeItem: k => { delete store[k]; },
    },
  });
  if (physics) {
    // UMD planck: globalThis и self — контекст, module/exports не заданы
    vm.runInContext('var self = this; var globalThis = this;', ctx);
    vm.runInContext(fs.readFileSync(ensurePlanck(), 'utf8'), ctx, { filename: 'planck.min.js' });
    if (typeof ctx.planck?.World !== 'function') throw new Error('planck не загрузился в контекст');
    vm.runInContext(`
      var Sound = { event() {}, play() {}, unlock() {}, updateAmbient() {} };
      var Settings = { data: { sound: false, volume: 0, hints: false }, load() {}, save() {} };
    `, ctx);
  }
  if (seed !== null) {
    ctx.__rand = mulberry32(seed);
    vm.runInContext('Math.random = __rand;', ctx);
  }
  const files = scriptFiles(root, physics);
  for (const f of files) {
    const src = fs.readFileSync(path.join(root, f), 'utf8');
    try {
      vm.runInContext(src, ctx, { filename: f });
    } catch (e) {
      throw new Error(`${f}: ${e.message}`);
    }
  }
  if (physics) vm.runInContext(fs.readFileSync(path.join(root, 'tools/bot.js'), 'utf8'), ctx, { filename: 'tools/bot.js' });
  return {
    run: expr => vm.runInContext(expr, ctx),
    ctx,
    root,
  };
}

module.exports = { loadGame, ensurePlanck };
