// Звуки игры для Flutter-порта: node tools/export-sfx.js [--out dir] [--only shot,splash] [--seed 1] [--hashes].
// Открывает игру в headless Edge (или Chrome), через DevTools Protocol отрисовывает все звуки тем же кодом js/audio.js
// (Sound.sfx, Sound.recordings, Sound.makeImpulse) в OfflineAudioContext: сухие моно-варианты, стерео-хвосты эха
// (свёртка с откликом губы, без доли wet — её применяет порт), две петли прибоя. Затем сжимает в OGG (libvorbis)
// и пишет manifest.json. Громкости, эхо, задержки, зазоры и варианты берутся из Sound в странице; pan (0,8) и константы
// прибоя (lowGain, hissGain, maxLevel, smooth, pauseFactor, waveNorm) выписаны руками со ссылками на строки js/audio.js
// и js/app.js (см. info()) — при правке игры их нужно сверить.
// Зерно Math.random — mulberry32 от --seed и строки «имя:номер_варианта», поэтому файл не зависит от порядка и --only.
// --hashes — печатать SHA-256 PCM каждого файла (для сравнения прогонов).
// ffmpeg: путь из переменной FFMPEG или tools/.cache/ffmpeg/bin/ffmpeg.exe (на не-Windows — ffmpeg из PATH);
// нет файла — скачивается переносная сборка gyan.dev «release essentials» (Windows x64, есть libvorbis; качает curl) вместе с её
// SHA-256 (https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip и .zip.sha256), сумма сверяется.
// Если порт 8080 свободен — запускает server.js дочерним процессом и гасит его в конце; если занят — использует его.
// Нужен интернет: planck (игра), первое скачивание ffmpeg. По умолчанию outDir — ../petropavlovsk_flutter/app/assets/sounds.

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');
const crypto = require('crypto');
const { spawn, spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const GAME_URL = 'http://localhost:8080/';
const BROWSERS = [
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
];
const KEYS = { '--out': 'out', '--only': 'only', '--seed': 'seed' };
const SR = 44100;
const SYNTH_VARIANTS = 3;
const FFMPEG_DIR = path.join(__dirname, '.cache', 'ffmpeg');
const FFMPEG_ZIP_URL = 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip';
const FFMPEG_HINT = 'положите ffmpeg с libvorbis в tools/.cache/ffmpeg/bin или укажите FFMPEG';

// События порта (core/lib/src/battle/events.dart) и click: в манифесте ровно они
const EVENTS = [
  'blast', 'splash', 'stone', 'wood', 'metal', 'earth', 'fortShot', 'crash', 'ignite', 'sink', 'empty',
  'shot', 'enemyShot', 'repaired', 'win', 'lose', 'hint', 'click',
];
const RECORDED = ['shot', 'enemyShot', 'fortShot', 'wood', 'splash', 'crash', 'blast'];
// Громкость синтеза: a + b·p; у записей коэффициенты берутся из Sound.recordingUse[*].gain
const SYNTH_GAIN = {
  stone: [0, 1], earth: [0, 1], metal: [0, 1], sink: [0, 1], ignite: [0, 1],
  empty: [1, 0], repaired: [1, 0], click: [1, 0], hint: [1, 0], win: [1, 0], lose: [1, 0],
};

function parseArgs(argv) {
  const opt = { out: path.resolve(ROOT, '..', 'petropavlovsk_flutter', 'app', 'assets', 'sounds'), only: '', seed: 1, hashes: false };
  for (let i = 2; i < argv.length; i++) {
    if (argv[i] === '--hashes') { opt.hashes = true; continue; }
    const key = KEYS[argv[i]];
    if (!key || argv[i + 1] === undefined) throw new Error('Аргументы: ' + Object.keys(KEYS).join(' ') + ' (у каждого — значение), --hashes');
    opt[key] = argv[++i];
  }
  opt.out = path.resolve(opt.out);
  opt.seed = Number(opt.seed);
  if (!Number.isInteger(opt.seed)) throw new Error('--seed: целое число');
  opt.list = opt.only.split(',').map(s => s.trim()).filter(Boolean);
  for (const n of opt.list) if (!EVENTS.includes(n)) throw new Error(`--only: неизвестное событие ${n}`);
  return opt;
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

// ---------- ffmpeg ----------

// Скачивание — curl.exe (есть в Windows 10+; сам идёт через прокси из окружения, https.get Node их не использует
// и сильно медленнее); следует редиректам, пишет в файл
function download(url, file) {
  const r = spawnSync('curl', ['-sSL', '--fail', '--max-time', '900', '-o', file, url], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error(`curl: ${r.error ? r.error.message : r.stderr.trim()} (${url})`);
}

function downloadFfmpeg(exe) {
  const tmp = path.join(__dirname, '.cache', 'ffmpeg-tmp');
  fs.rmSync(tmp, { recursive: true, force: true });
  fs.mkdirSync(tmp, { recursive: true });
  try {
    console.log('Скачиваю ffmpeg (gyan.dev, ~120 МБ)…');
    const sumFile = path.join(tmp, 'ffmpeg.zip.sha256');
    download(FFMPEG_ZIP_URL + '.sha256', sumFile);
    const sumText = fs.readFileSync(sumFile, 'utf8');
    const want = (sumText.match(/[0-9a-fA-F]{64}/) || [''])[0].toLowerCase();
    if (!want) throw new Error('не разобрал файл контрольной суммы');
    const zipFile = path.join(tmp, 'ffmpeg.zip');
    download(FFMPEG_ZIP_URL, zipFile);
    const got = crypto.createHash('sha256').update(fs.readFileSync(zipFile)).digest('hex');
    if (got !== want) throw new Error(`SHA-256 не совпала: ${got}, ожидалась ${want}`);
    const x = spawnSync(process.platform === 'win32' ? path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'tar.exe') : 'tar', ['-xf', 'ffmpeg.zip'], { cwd: tmp, encoding: 'utf8' });
    if (x.status !== 0) throw new Error('не распаковался zip: ' + (x.stderr || x.error || '').toString().trim());
    const dir = fs.readdirSync(tmp, { withFileTypes: true })
      .find(d => d.isDirectory() && fs.existsSync(path.join(tmp, d.name, 'bin', 'ffmpeg.exe')));
    if (!dir) throw new Error('в архиве нет bin/ffmpeg.exe');
    fs.rmSync(FFMPEG_DIR, { recursive: true, force: true });
    fs.renameSync(path.join(tmp, dir.name), FFMPEG_DIR);
    console.log('ffmpeg: ' + exe + ' (sha256 ' + want + ')');
  } catch (e) {
    throw new Error(`Не удалось получить ffmpeg (${e.message}): ${FFMPEG_HINT}`);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

async function ensureFfmpeg() {
  let exe;
  if (process.env.FFMPEG) {
    exe = process.env.FFMPEG;
    if (!fs.existsSync(exe)) throw new Error(`FFMPEG не найден: ${exe}`);
  } else if (process.platform === 'win32') {
    exe = path.join(FFMPEG_DIR, 'bin', 'ffmpeg.exe');
    if (!fs.existsSync(exe)) downloadFfmpeg(exe);
  } else {
    exe = 'ffmpeg';
  }
  const r = spawnSync(exe, ['-hide_banner', '-encoders'], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error(`ffmpeg не запускается (${r.error ? r.error.message : r.stderr.trim()}): ${FFMPEG_HINT}`);
  if (!/libvorbis/.test(r.stdout)) throw new Error('В ffmpeg нет кодера libvorbis: ' + FFMPEG_HINT);
  return exe;
}

// ---------- браузер (приёмы tools/export-battle-shots.js) ----------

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

const READY = `document.readyState === 'complete' && typeof Sound !== 'undefined' && typeof Game !== 'undefined' &&
  typeof CFG !== 'undefined' && typeof Physics !== 'undefined'`;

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

// ---------- код в странице ----------

// Определяет window.__sfx: отрисовка вариантов и чтение чисел Sound. Math.random подменяется зерном на каждый вариант.
const PAGE_SETUP = `(() => {
  const SR = ${SR};
  const SYNTH = ${JSON.stringify(Object.keys(SYNTH_GAIN))};
  const fnv = s => { let h = 0x811c9dc5; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; } return h >>> 0; };
  const seeded = (seed, key) => {
    let a = (seed ^ fnv(key)) >>> 0;
    Math.random = () => {
      a = (a + 0x6D2B79F5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  };
  const b64 = f32 => {
    const i16 = new Int16Array(f32.length);
    for (let i = 0; i < f32.length; i++) i16[i] = Math.round(Math.max(-1, Math.min(1, f32[i])) * 32767);
    const u8 = new Uint8Array(i16.buffer);
    let s = '';
    for (let i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    return btoa(s);
  };
  // Вход как в Sound.play: моно, explicit, speakers
  const mkInput = ctx => {
    const input = ctx.createGain();
    input.channelCount = 1; input.channelCountMode = 'explicit'; input.channelInterpretation = 'speakers';
    input.connect(ctx.destination);
    return input;
  };
  const decoded = {};
  const decode = async (ctx, file) => {
    if (!decoded[file]) {
      const r = await fetch('sounds/' + file + '.mp3');
      if (!r.ok) throw new Error('нет sounds/' + file + '.mp3');
      decoded[file] = await ctx.decodeAudioData(await r.arrayBuffer());
    }
    return decoded[file];
  };
  // Сухой моно-вариант: запись (как playRecording без случайностей и без use.gain) или синтез sfx при p = 1
  const renderDry = async (name, n, seed) => {
    seeded(seed, name + ':' + n);
    const use = Sound.recordingUse[name];
    if (use) {
      const [file, start, len, level = 1] = Sound.recordings[use.set][n];
      const dur = len / use.rate;
      const off = new OfflineAudioContext(1, Math.ceil(dur * SR), SR);
      const buf = await decode(off, file);
      const src = off.createBufferSource();
      src.buffer = buf;
      src.playbackRate.value = use.rate;
      const g = off.createGain(), vol = Math.SQRT2 * level;
      g.gain.setValueAtTime(0.0001, 0);
      g.gain.exponentialRampToValueAtTime(vol, 0.004);
      g.gain.setValueAtTime(vol, Math.max(0.005, dur - 0.15));
      g.gain.exponentialRampToValueAtTime(0.0001, dur);
      let node = src;
      if (use.lowpass) {
        const lp = off.createBiquadFilter();
        lp.type = 'lowpass'; lp.frequency.value = use.lowpass; lp.Q.value = 0.5;
        node = node.connect(lp);
      }
      node.connect(g).connect(mkInput(off));
      src.start(0, start, len);
      return new Float32Array((await off.startRendering()).getChannelData(0));
    }
    if (!Sound.sfx[name]) throw new Error('нет Sound.sfx.' + name);
    const off = new OfflineAudioContext(1, 4 * SR, SR);
    const prevCtx = Sound.ctx, prevNoise = Sound.noise;
    try {
      Sound.ctx = off;
      const noise = off.createBuffer(1, off.sampleRate * 2, off.sampleRate);
      const ch = noise.getChannelData(0);
      for (let i = 0; i < ch.length; i++) ch[i] = Math.random() * 2 - 1;
      Sound.noise = noise;
      Sound.sfx[name].call(Sound, mkInput(off), 0, 1);
      const d = (await off.startRendering()).getChannelData(0);
      let last = d.length - 1;
      while (last > 0 && Math.abs(d[last]) < 1e-4) last--;
      return new Float32Array(d.subarray(0, Math.min(d.length, last + 1 + Math.round(0.02 * SR))));
    } finally {
      Sound.ctx = prevCtx; Sound.noise = prevNoise;
    }
  };
  // Хвост эха: сухой сигнал через ConvolverNode с откликом Sound.makeImpulse() и возврат × 0,7; доля wet — на стороне порта
  const renderWet = async (dry, seed) => {
    const off = new OfflineAudioContext(2, Math.ceil((dry.length / SR + 3) * SR), SR);
    const prevCtx = Sound.ctx;
    let imp;
    try {
      Sound.ctx = off;
      seeded(seed, 'impulse:0');
      imp = Sound.makeImpulse();
    } finally {
      Sound.ctx = prevCtx;
    }
    const buf = off.createBuffer(1, dry.length, SR);
    buf.copyToChannel(dry, 0);
    const src = off.createBufferSource();
    src.buffer = buf;
    const conv = off.createConvolver();
    conv.buffer = imp;
    const ret = off.createGain();
    ret.gain.value = 0.7;
    src.connect(conv).connect(ret).connect(off.destination);
    src.start(0);
    const r = await off.startRendering();
    const l = r.getChannelData(0), rr = r.getChannelData(1), out = new Float32Array(l.length * 2);
    for (let i = 0; i < l.length; i++) { out[2 * i] = l[i]; out[2 * i + 1] = rr[i]; }
    return out;
  };
  // Петля прибоя (как Sound.startAmbient): 2 с шума в петле через фильтр. Рендерится L + F = 8,5 с, петля — отрезок
  // y = x[F .. F+L) без кроссфейда: первые F отсчётов — разгон фильтра (отбрасываются). Источник периодичен с периодом
  // 2 с, L кратно 2 с, поэтому конец отрезка переходит в его начало непрерывно (шов без всплеска громкости).
  const renderAmbient = async (kind, seed) => {
    seeded(seed, 'ambient:' + kind);
    const L = 8 * SR, F = Math.round(0.5 * SR);
    const off = new OfflineAudioContext(1, L + F, SR);
    const noise = off.createBuffer(1, SR * 2, SR);
    const ch = noise.getChannelData(0);
    for (let i = 0; i < ch.length; i++) ch[i] = Math.random() * 2 - 1;
    const src = off.createBufferSource();
    src.buffer = noise; src.loop = true;
    const flt = off.createBiquadFilter();
    if (kind === 'low') { flt.type = 'lowpass'; flt.frequency.value = 420; flt.Q.value = 0.5; }
    else { flt.type = 'bandpass'; flt.frequency.value = 1400; flt.Q.value = 0.6; }
    src.connect(flt).connect(off.destination);
    src.start();
    const x = (await off.startRendering()).getChannelData(0);
    return new Float32Array(x.subarray(F, F + L));
  };
  window.__sfx = {
    async variant(name, n, seed) {
      const dry = await renderDry(name, n, seed);
      const wet = Sound.wet[name] > 0 ? await renderWet(dry, seed) : null;
      return { dry: b64(dry), dryLen: dry.length, wet: wet && b64(wet), wetLen: wet && wet.length / 2 };
    },
    async ambient(kind, seed) {
      const y = await renderAmbient(kind, seed);
      return { dry: b64(y), dryLen: y.length };
    },
    // Числа Sound для манифеста. Выписаны руками (не читаются из страницы): pan — js/audio.js:130 (pan.pan.value = 0.8 * u);
    // ambient — константы Sound.updateAmbient (js/audio.js:367-369: 1,6, 0,11, 0,035, сглаживание 0,3) и js/app.js:159-160
    // (waveNorm 0,4 и pauseFactor 0,6). При правке игры их нужно сверить с этими строками.
    info() {
      const events = {};
      for (const name of ${JSON.stringify(EVENTS)}) {
        const use = Sound.recordingUse[name];
        events[name] = {
          recorded: !!use,
          variants: use ? Sound.recordings[use.set].length : 0,
          gain: use ? [use.gain(0), use.gain(1) - use.gain(0), Math.abs(use.gain(0.5) - (use.gain(0) + 0.5 * (use.gain(1) - use.gain(0))))] : null,
          wet: Sound.wet[name] || 0,
          gap: Sound.gap[name] || 0,
          hasSfx: !!Sound.sfx[name],
        };
      }
      return {
        pan: 0.8,
        variation: Sound.variation,
        edge: Sound.edge,
        events,
        ambient: { lowGain: 0.11, hissGain: 0.035, maxLevel: 1.6, smooth: 0.3, pauseFactor: 0.6, waveNorm: 0.4 },
      };
    },
  };
  return typeof Sound.sfx === 'object' && typeof OfflineAudioContext === 'function';
})()`;

// ---------- файлы ----------

function wavFile(pcm, channels) {
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + pcm.length, 4); h.write('WAVE', 8); h.write('fmt ', 12);
  h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(channels, 22); h.writeUInt32LE(SR, 24);
  h.writeUInt32LE(SR * channels * 2, 28); h.writeUInt16LE(channels * 2, 32); h.writeUInt16LE(16, 34);
  h.write('data', 36); h.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([h, pcm]);
}

function encodeOgg(ffmpeg, tmp, outFile, b64, channels, opt, label) {
  const pcm = Buffer.from(b64, 'base64');
  if (opt.hashes) console.log(`${label} ${crypto.createHash('sha256').update(pcm).digest('hex')}`);
  const wav = path.join(tmp, path.basename(outFile, '.ogg') + '.wav');
  fs.writeFileSync(wav, wavFile(pcm, channels));
  const r = spawnSync(ffmpeg, [
    '-hide_banner', '-loglevel', 'error', '-y', '-i', wav, '-c:a', 'libvorbis', '-q:a', '4',
    '-fflags', '+bitexact', '-flags:a', '+bitexact', '-map_metadata', '-1', outFile,
  ], { encoding: 'utf8' });
  fs.rmSync(wav, { force: true });
  if (r.status !== 0 || !fs.existsSync(outFile) || fs.statSync(outFile).size === 0) {
    throw new Error(`ffmpeg не собрал ${path.basename(outFile)}: ${(r.stderr || r.error || '').toString().trim()}`);
  }
}

async function exportAll(c, ffmpeg, opt) {
  await waitFor(c, READY, 'загрузку игры');
  if (!await evaluate(c, PAGE_SETUP)) throw new Error('в странице нет Sound.sfx или OfflineAudioContext');
  const info = await evaluate(c, 'window.__sfx.info()');
  // Проверки по Sound: набор событий, линейность громкости, наличие синтеза для запасного пути
  for (const name of EVENTS) {
    const e = info.events[name];
    if (!e) throw new Error('нет события ' + name);
    if (!e.hasSfx) throw new Error('нет Sound.sfx.' + name);
    if (e.recorded !== RECORDED.includes(name)) throw new Error(`${name}: набор записанных событий разошёлся с Sound.recordingUse`);
    if (e.recorded && e.gain[2] > 1e-9) throw new Error(`${name}: громкость use.gain(p) не линейна`);
    if (!e.recorded && !SYNTH_GAIN[name]) throw new Error(`${name}: нет описания громкости синтеза`);
  }
  if (EVENTS.length !== 18 || new Set(EVENTS).size !== 18) throw new Error('в манифесте должно быть ровно 18 событий');

  fs.mkdirSync(opt.out, { recursive: true });
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'export-sfx-'));
  const files = [];
  const manifest = {
    version: 1, sampleRate: SR, pan: info.pan, variation: info.variation, edge: info.edge, events: {}, ambient: null,
  };
  try {
    for (const name of EVENTS) {
      const e = info.events[name];
      if (opt.list.length && !opt.list.includes(name)) continue;
      const count = e.recorded ? e.variants : SYNTH_VARIANTS;
      const [a, b] = e.recorded ? e.gain : SYNTH_GAIN[name];
      const ev = { gain: { a, b }, wet: e.wet, gap: e.gap, variants: [] };
      for (let n = 0; n < count; n++) {
        const r = await evaluate(c, `window.__sfx.variant(${JSON.stringify(name)}, ${n}, ${opt.seed})`);
        const dry = `${name}_${n}.ogg`, wet = r.wet ? `${name}_${n}_wet.ogg` : null;
        encodeOgg(ffmpeg, tmp, path.join(opt.out, dry), r.dry, 1, opt, dry);
        files.push(dry);
        if (wet) { encodeOgg(ffmpeg, tmp, path.join(opt.out, wet), r.wet, 2, opt, wet); files.push(wet); }
        ev.variants.push({ dry, wet, dur: Math.round(r.dryLen / SR * 1000) / 1000 });
      }
      manifest.events[name] = ev;
      console.log(`${name}: ${count} вар.${e.wet > 0 ? ', с хвостом' : ''}`);
    }
    if (!opt.list.length) {
      for (const kind of ['low', 'hiss']) {
        const r = await evaluate(c, `window.__sfx.ambient(${JSON.stringify(kind)}, ${opt.seed})`);
        const f = `ambient_${kind}.ogg`;
        encodeOgg(ffmpeg, tmp, path.join(opt.out, f), r.dry, 1, opt, f);
        files.push(f);
      }
      manifest.ambient = { low: 'ambient_low.ogg', hiss: 'ambient_hiss.ogg', ...info.ambient };
      console.log('ambient: 2 петли');
    } else {
      delete manifest.ambient;
    }
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  // С --only манифест не перезаписывается целиком: правятся только отрисованные события
  const mfile = path.join(opt.out, 'manifest.json');
  let out = manifest;
  if (opt.list.length && fs.existsSync(mfile)) {
    out = JSON.parse(fs.readFileSync(mfile, 'utf8'));
    Object.assign(out.events, manifest.events);
  } else if (opt.list.length) {
    console.log('Внимание: с --only манифест неполный (нет остальных событий и прибоя).');
  }
  fs.writeFileSync(mfile, JSON.stringify(out, null, 2) + '\n');
  files.push('manifest.json');
  return files;
}

async function main() {
  const opt = parseArgs(process.argv);
  const browser = BROWSERS.find(p => fs.existsSync(p));
  if (!browser) throw new Error('Не найден Edge или Chrome: ' + BROWSERS.join(', '));
  const ffmpeg = await ensureFfmpeg();
  const srv = await ensureServer();
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'sfx-browser-'));
  const proc = spawn(browser, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', '--mute-audio',
    '--no-first-run', '--no-default-browser-check', '--remote-allow-origins=*',
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, GAME_URL,
  ], { stdio: 'ignore' });
  let c = null, files;
  try {
    const port = await waitDebugPort(profile, proc);
    const target = await waitPageTarget(port);
    c = cdp(target.webSocketDebuggerUrl);
    await c.ready;
    files = await exportAll(c, ffmpeg, opt);
  } finally {
    if (c) c.close();
    killTree(proc);
    if (srv) srv.kill();
    await sleep(300);
    try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }); } catch (e) { /* файлы браузера ещё заняты */ }
  }
  const total = files.reduce((s, f) => s + fs.statSync(path.join(opt.out, f)).size, 0);
  console.log(`Файлов: ${files.length}, размер: ${(total / 1048576).toFixed(2)} МБ`);
  if (total > 6 * 1048576) console.log('Внимание: больше 6 МБ — выше бюджета.');
  console.log('→', opt.out);
}

main().catch(e => {
  console.error(e.message);
  process.exitCode = 1;
});
