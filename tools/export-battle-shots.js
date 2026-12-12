// Снимки боёв веба для сравнения с Flutter-портом: node tools/export-battle-shots.js [--out dir] [--steps 240]
// [--size 844x390] [--dpr 2] [--ids 1,5,7,10,12] [--seed 1].
// Для каждого боя — отдельный headless Edge (или Chrome) с окном size и --force-device-scale-factor=dpr.
// Через DevTools Protocol (встроенный WebSocket Node ≥ 22) на странице: зерно Math.random (mulberry32), Physics.time = 0,
// Game.start(уровень), Game.paused = true, N шагов Game.step(1/60), App.show('battle'), Render.draw(Game) → battle_NN.png.
// --ids — номера боёв (1-based, они же NN в имени) или id уровней. Игра не меняется: всё делается из кода страницы.
// Если порт 8080 свободен — запускает server.js дочерним процессом и гасит его в конце; если занят — использует его.
// Нужен интернет: planck и шрифты грузятся с CDN.
// По умолчанию outDir — ../petropavlovsk_flutter/app/test/web_shots.

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const { spawn, spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const GAME_URL = 'http://localhost:8080/';
const BROWSERS = [
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
];
const KEYS = { '--out': 'out', '--steps': 'steps', '--size': 'size', '--dpr': 'dpr', '--ids': 'ids', '--seed': 'seed' };

function parseArgs(argv) {
  const opt = {
    out: path.resolve(ROOT, '..', 'petropavlovsk_flutter', 'app', 'test', 'web_shots'),
    steps: 240, size: '844x390', dpr: 2, ids: '1,5,7,10,12', seed: 1,
  };
  for (let i = 2; i < argv.length; i += 2) {
    const key = KEYS[argv[i]];
    if (!key || argv[i + 1] === undefined) throw new Error('Аргументы: ' + Object.keys(KEYS).join(' ') + ' (у каждого — значение)');
    opt[key] = argv[i + 1];
  }
  opt.out = path.resolve(opt.out);
  opt.steps = Number(opt.steps);
  opt.dpr = Number(opt.dpr);
  opt.seed = Number(opt.seed);
  const m = /^(\d+)x(\d+)$/.exec(opt.size);
  if (!m) throw new Error('--size: ожидался формат 844x390');
  opt.w = Number(m[1]); opt.h = Number(m[2]);
  if (!(opt.steps > 0) || !(opt.dpr > 0) || !Number.isInteger(opt.seed)) throw new Error('--steps, --dpr, --seed: положительные числа');
  opt.list = opt.ids.split(',').map(s => s.trim()).filter(Boolean);
  if (!opt.list.length) throw new Error('--ids пуст');
  return opt;
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

// Сервер игры: уже работающий на 8080 или свой дочерний процесс
function ping() {
  return new Promise(resolve => {
    const req = http.get(GAME_URL, res => { res.resume(); resolve(true); });
    req.on('error', () => resolve(false));
    req.setTimeout(1000, () => { req.destroy(); resolve(false); });
  });
}

async function ensureServer() {
  if (await ping()) return null;
  const srv = spawn(process.execPath, [path.join(ROOT, 'server.js')], { cwd: ROOT, stdio: 'ignore' });
  for (let i = 0; i < 50; i++) {
    await sleep(200);
    if (await ping()) return srv;
  }
  srv.kill();
  throw new Error('server.js не ответил на ' + GAME_URL);
}

// Клиент DevTools Protocol поверх встроенного WebSocket
function cdp(wsUrl) {
  const ws = new WebSocket(wsUrl);
  const pending = new Map();
  let nextId = 0;
  ws.onmessage = ev => {
    const m = JSON.parse(ev.data);
    if (!m.id || !pending.has(m.id)) return;
    const { res, rej } = pending.get(m.id);
    pending.delete(m.id);
    if (m.error) rej(new Error(m.error.message)); else res(m.result);
  };
  const ready = new Promise((res, rej) => { ws.onopen = res; ws.onerror = () => rej(new Error('нет WebSocket DevTools')); });
  return {
    ready,
    send(method, params = {}) {
      const id = ++nextId;
      ws.send(JSON.stringify({ id, method, params }));
      return new Promise((res, rej) => pending.set(id, { res, rej }));
    },
    close() { ws.close(); },
  };
}

async function evaluate(c, expr) {
  const r = await c.send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) {
    const ex = r.exceptionDetails.exception;
    throw new Error(ex && ex.description ? ex.description.split('\n')[0] : r.exceptionDetails.text);
  }
  return r.result.value;
}

// Страница загружена и игра подключена (planck и скрипты — из index.html)
const READY = `document.readyState === 'complete' && typeof Game !== 'undefined' && typeof Levels !== 'undefined' &&
  Levels.list.length > 0 && typeof Render !== 'undefined' && Render.canvas !== null && typeof Physics !== 'undefined'`;

// Бой на паузе: зерно Math.random (mulberry32 — как в tools/node-env.js), Physics.time = 0 (иначе волны зависят от времени меню)
function battleExpr(sel, steps, seed) {
  return `(async () => {
    const sel = ${JSON.stringify(sel)};
    const list = Levels.list;
    const idx = /^\\d+$/.test(sel) ? Number(sel) - 1 : list.findIndex(l => l.id === sel);
    const level = list[idx];
    if (!level) throw new Error('нет боя ' + sel);
    await document.fonts.ready;
    let a = ${seed} >>> 0;
    Math.random = () => {
      a = (a + 0x6D2B79F5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
    Physics.time = 0;
    Game.start(level);
    Game.paused = true;
    for (let i = 0; i < ${steps}; i++) Game.step(CFG.world.step);
    return { nn: idx + 1, id: level.id, active: Game.active, paused: Game.paused, w: innerWidth, h: innerHeight, dpr: devicePixelRatio };
  })()`;
}

// Экран боя без HTML поверх канваса (как в App.show('battle')) и свежий кадр
const PREPARE_EXPR = `(() => { App.show('battle'); Render.draw(Game); return App.screen; })()`;

async function waitFor(c, expr, what) {
  for (let i = 0; i < 300; i++) {
    try { if (await evaluate(c, expr)) return; } catch (e) { /* страница ещё грузится */ }
    await sleep(200);
  }
  throw new Error('не дождался: ' + what);
}

function killTree(proc) {
  if (process.platform === 'win32') spawnSync('taskkill', ['/pid', String(proc.pid), '/T', '/F'], { stdio: 'ignore' });
  else proc.kill('SIGKILL');
}

async function waitDebugPort(profile, proc) {
  const file = path.join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 300; i++) {
    if (fs.existsSync(file)) {
      const txt = fs.readFileSync(file, 'utf8').split(/\r?\n/)[0];
      if (txt) return txt;
    }
    if (proc.exitCode !== null) break;
    await sleep(100);
  }
  throw new Error('браузер не открыл порт отладки');
}

async function waitPageTarget(port) {
  for (let i = 0; i < 300; i++) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      const page = list.find(t => t.type === 'page' && t.url.startsWith(GAME_URL) && t.webSocketDebuggerUrl);
      if (page) return page;
    } catch (e) { /* порт ещё не готов */ }
    await sleep(100);
  }
  throw new Error('нет страницы игры в браузере');
}

async function shootBattle(browser, sel, opt) {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'battle-shot-'));
  const proc = spawn(browser, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', '--mute-audio',
    '--no-first-run', '--no-default-browser-check', '--remote-allow-origins=*',
    `--force-device-scale-factor=${opt.dpr}`, `--window-size=${opt.w},${opt.h}`,
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, GAME_URL,
  ], { stdio: 'ignore' });
  let c = null;
  try {
    const port = await waitDebugPort(profile, proc);
    const target = await waitPageTarget(port);
    c = cdp(target.webSocketDebuggerUrl);
    await c.ready;
    await waitFor(c, READY, 'загрузку игры');
    // --window-size считает рамку окна: точный размер вьюпорта задаём через DevTools; игра подстраивается по resize
    await c.send('Emulation.setDeviceMetricsOverride', { width: opt.w, height: opt.h, deviceScaleFactor: opt.dpr, mobile: false });
    await waitFor(c, `innerWidth === ${opt.w} && innerHeight === ${opt.h}`, 'размер окна');
    await sleep(300);
    const info = await evaluate(c, battleExpr(sel, opt.steps, opt.seed));
    await evaluate(c, PREPARE_EXPR);
    const shot = await c.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
    return { ...info, png: Buffer.from(shot.data, 'base64') };
  } finally {
    if (c) c.close();
    killTree(proc);
    await sleep(300);
    try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }); } catch (e) { /* файлы браузера ещё заняты */ }
  }
}

// Ширина и высота из заголовка PNG (IHDR)
function pngSize(buf) {
  if (buf.readUInt32BE(0) !== 0x89504e47) throw new Error('снимок не PNG');
  return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) };
}

async function main() {
  const opt = parseArgs(process.argv);
  const browser = BROWSERS.find(p => fs.existsSync(p));
  if (!browser) throw new Error('Не найден Edge или Chrome: ' + BROWSERS.join(', '));
  fs.mkdirSync(opt.out, { recursive: true });
  const srv = await ensureServer();
  try {
    const ew = opt.w * opt.dpr, eh = opt.h * opt.dpr;
    for (const sel of opt.list) {
      const shot = await shootBattle(browser, sel, opt);
      const { w, h } = pngSize(shot.png);
      if (w !== ew || h !== eh) throw new Error(`бой ${sel}: размер ${w}×${h}, ожидался ${ew}×${eh}`);
      const name = `battle_${String(shot.nn).padStart(2, '0')}.png`;
      fs.writeFileSync(path.join(opt.out, name), shot.png);
      console.log(`${name}: ${w}×${h}, бой ${shot.id}, шагов ${opt.steps}, активен ${shot.active}, на паузе ${shot.paused}`);
    }
  } finally {
    if (srv) srv.kill();
  }
  console.log('→', opt.out);
}

main().catch(e => {
  console.error(e.message);
  process.exitCode = 1;
});
