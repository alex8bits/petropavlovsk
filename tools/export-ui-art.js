// Выгрузка картинок интерфейса для Flutter-порта: неизменная часть карты-лоции (MapGeo.base(), без рамки и точек
// батарей), памятная доска заголовка меню (TITLE_PLATE) и плитка зерна отливки (--grain) → PNG ×3 (прозрачный фон).
// Запуск из корня веб-репо: node tools/export-ui-art.js [outDir]
// По умолчанию outDir — ../petropavlovsk_flutter/app/assets/ui (map_base.png 1800×1200, title_plate.png 1200×600, grain.png 540×540).
// Снимает headless Edge (или Chrome). Нужен интернет: шрифты (Old Standard TT, PT Serif, Playfair Display SC) — с Google Fonts.

const fs = require('fs');
const os = require('os');
const path = require('path');
const zlib = require('zlib');
const { spawnSync } = require('child_process');
const { loadGame } = require('./node-env.js');

const ROOT = path.resolve(__dirname, '..');
const OUT_DIR = path.resolve(process.argv[2] || path.join(ROOT, '..', 'petropavlovsk_flutter', 'app', 'assets', 'ui'));
const SCALE = 3;
const FONTS = 'https://fonts.googleapis.com/css2?family=Old+Standard+TT:ital,wght@0,400;0,700;1,400&family=PT+Serif:ital,wght@0,400;0,700;1,400&family=Playfair+Display+SC:wght@900&display=swap';
const BROWSERS = [
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
];

const browser = BROWSERS.find(p => fs.existsSync(p));
if (!browser) throw new Error('Не найден Edge или Chrome: ' + BROWSERS.join(', '));

// Данные из игры: screens.js грузится отдельно (loadGame его не берёт)
const game = loadGame(ROOT);
game.run(fs.readFileSync(path.join(ROOT, 'js/screens.js'), 'utf8'));
const mapBase = game.run('MapGeo.base()');
const plate = game.run('TITLE_PLATE');

// Стили из css/ui.css: правила svg.map* и svg.title-plate, переменные подставлены явно
const css = fs.readFileSync(path.join(ROOT, 'css/ui.css'), 'utf8');
const grain = (css.match(/--grain:\s*(url\("[^"]*"\))\s*;/) || [])[1];
if (!grain) throw new Error('--grain не найден в css/ui.css');
const rules = css.split(/\r?\n/)
  .filter(l => /^svg\.(map|title-plate)\b/.test(l) && !l.startsWith('svg.map .bat') && !l.startsWith('svg.map .frame'))
  .filter(l => !l.startsWith('svg.map { width'))
  .join('\n');
const style = `
:root { --font-title: 'Old Standard TT', Georgia, serif; --font-text: 'PT Serif', Georgia, serif; --line: rgba(255,255,255,0.14); }
html, body { margin: 0; background: transparent; }
svg { display: block; }
${rules}
svg.map { border: none; border-radius: 0; }
`;

function page(body) {
  return `<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="${FONTS}"><style>${style}</style></head><body>${body}</body></html>`;
}

// Разбор PNG RGBA 8 бит: доля пикселей с ненулевой альфой и средняя альфа (для проверки, что зерно не пустое)
function alphaStats(buf) {
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
  if (buf[24] !== 8 || buf[25] !== 6) throw new Error('PNG не RGBA 8 бит');
  const parts = [];
  for (let o = 8; o < buf.length;) {
    const len = buf.readUInt32BE(o), type = buf.toString('ascii', o + 4, o + 8);
    if (type === 'IDAT') parts.push(buf.subarray(o + 8, o + 8 + len));
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(parts));
  const bpp = 4, stride = w * bpp;
  const cur = Buffer.alloc(stride), prev = Buffer.alloc(stride);
  let nonzero = 0, sum = 0;
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)], line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i - bpp] : 0, b = prev[i], c = i >= bpp ? prev[i - bpp] : 0;
      let v = line[i];
      if (f === 1) v += a; else if (f === 2) v += b; else if (f === 3) v += (a + b) >> 1;
      else if (f === 4) {
        const pa = Math.abs(b - c), pb = Math.abs(a - c), pc = Math.abs(a + b - 2 * c);
        v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
      }
      cur[i] = v & 255;
    }
    for (let x = 0; x < w; x++) { const al = cur[x * 4 + 3]; if (al) nonzero++; sum += al; }
    cur.copy(prev);
  }
  return { share: nonzero / (w * h), mean: sum / (w * h) };
}

function checkGrain(buf) {
  const st = alphaStats(buf);
  console.log(`grain.png: ненулевая альфа ${(st.share * 100).toFixed(1)}%, средняя ${st.mean.toFixed(1)}/255`);
  if (st.share < 0.3 || st.mean < 10) throw new Error('grain.png пустой или почти прозрачный');
}

const jobs = [
  { name: 'map_base.png', w: 600, h: 400,
    html: page(`<svg class="map" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 400" width="600" height="400">${mapBase}</svg>`) },
  { name: 'title_plate.png', w: 400, h: 200,
    html: page(plate.replace('<svg ', '<svg style="width:400px;height:200px" ')) },
  { name: 'grain.png', w: 180, h: 180,
    html: page(`<div class="grain"></div>`), css: `.grain { width: 180px; height: 180px; background: ${grain}; }`,
    check: checkGrain },
];

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'ui-art-'));
fs.mkdirSync(OUT_DIR, { recursive: true });

try {
  for (const j of jobs) {
    const htmlFile = path.join(tmp, j.name.replace('.png', '.html'));
    const shot = path.join(tmp, j.name);
    const out = path.join(OUT_DIR, j.name);
    fs.writeFileSync(htmlFile, j.css ? j.html.replace('</style>', j.css + '</style>') : j.html);
    const res = spawnSync(browser, [
      '--headless=new', '--disable-gpu', '--hide-scrollbars', `--force-device-scale-factor=${SCALE}`,
      '--default-background-color=00000000', '--virtual-time-budget=5000',
      `--window-size=${j.w},${j.h}`, `--screenshot=${shot}`,
      'file:///' + htmlFile.replace(/\\/g, '/'),
    ], { encoding: 'utf8', timeout: 90000 });
    if (!fs.existsSync(shot)) throw new Error(`${j.name}: снимок не создан (${(res.stderr || '').trim().slice(0, 300)})`);
    const buf = fs.readFileSync(shot);
    const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
    const ew = j.w * SCALE, eh = j.h * SCALE;
    if (w !== ew || h !== eh) throw new Error(`${j.name}: размер ${w}×${h}, ожидался ${ew}×${eh}`);
    if (j.check) j.check(buf);
    fs.copyFileSync(shot, out);
    console.log(`${j.name}: ${w}×${h}, ${buf.length} байт`);
  }
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}
console.log('→', OUT_DIR);
