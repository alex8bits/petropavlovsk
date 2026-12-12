// Выгрузка иконки и заставки Android-приложения для Flutter-порта из tools/app-icon.svg (вариант C «Медальон»,
// слои <g id="bg"> и <g id="fg">): mipmap ic_launcher (оба слоя, центр 72 из 108, скруглённый квадрат), ic_launcher_foreground
// и ic_launcher_background (адаптивная иконка, полный холст 108), drawable splash_icon (только fg) → PNG в res/ порта;
// иконка магазина — ../petropavlovsk_flutter/docs/store/icon-512.png (512 px, квадрат без скругления).
// Запуск из корня веб-репо: node tools/export-app-icon.js [resDir]
// По умолчанию resDir — ../petropavlovsk_flutter/app/android/app/src/main/res. Снимает headless Edge (или Chrome), интернет не нужен.
// Превью вариантов — tools/icon-previews/. Перезапускать после правки tools/app-icon.svg.

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const RES_DIR = path.resolve(process.argv[2] || path.join(ROOT, '..', 'petropavlovsk_flutter', 'app', 'android', 'app', 'src', 'main', 'res'));
const STORE_ICON = path.resolve(ROOT, '..', 'petropavlovsk_flutter', 'docs', 'store', 'icon-512.png');
const BROWSERS = [
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
];
const browser = BROWSERS.find(p => fs.existsSync(p));
if (!browser) throw new Error('Не найден Edge или Chrome: ' + BROWSERS.join(', '));

const svg = fs.readFileSync(path.join(__dirname, 'app-icon.svg'), 'utf8');
const DENS = ['m', 'h', 'xh', 'xxh', 'xxxh'];
const ICON = [48, 72, 96, 144, 192];
const LAYER = [108, 162, 216, 324, 432];
const SPLASH = [288, 432, 576, 864, 1152];

// kind: 'icon' — оба слоя, центр 72/108, скругление 22%; 'store' — то же без скругления;
// 'bg' / 'fg' — слой на полном холсте
function html(kind, size) {
  const crop = kind === 'icon' || kind === 'store';
  const svgSize = crop ? size * 108 / 72 : size;
  const off = crop ? -size * 18 / 72 : 0;
  const radius = kind === 'icon' ? '22%' : '0';
  const hide = kind === 'bg' ? '#fg' : kind === 'fg' ? '#bg' : null;
  return `<!doctype html><html><head><meta charset="utf-8"><style>
html, body { margin: 0; background: transparent; overflow: hidden; }
.box { width: ${size}px; height: ${size}px; overflow: hidden; border-radius: ${radius}; position: relative; }
svg { position: absolute; left: ${off}px; top: ${off}px; width: ${svgSize}px; height: ${svgSize}px; }
${hide ? `${hide} { display: none; }` : ''}
</style></head><body><div class="box">${svg.replace(/<svg /, '<svg ')}</div></body></html>`;
}

const jobs = [];
DENS.forEach((d, i) => {
  jobs.push({ kind: 'icon', size: ICON[i], out: path.join(RES_DIR, `mipmap-${d}dpi`, 'ic_launcher.png') });
  jobs.push({ kind: 'fg', size: LAYER[i], out: path.join(RES_DIR, `mipmap-${d}dpi`, 'ic_launcher_foreground.png') });
  jobs.push({ kind: 'bg', size: LAYER[i], out: path.join(RES_DIR, `mipmap-${d}dpi`, 'ic_launcher_background.png') });
  jobs.push({ kind: 'fg', size: SPLASH[i], out: path.join(RES_DIR, `drawable-${d}dpi`, 'splash_icon.png') });
});
jobs.push({ kind: 'store', size: 512, out: STORE_ICON });

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'app-icon-'));
try {
  jobs.forEach((j, n) => {
    const htmlFile = path.join(tmp, `j${n}.html`);
    const shot = path.join(tmp, `j${n}.png`);
    fs.writeFileSync(htmlFile, html(j.kind, j.size));
    const res = spawnSync(browser, [
      '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
      '--default-background-color=00000000', '--virtual-time-budget=2000',
      `--window-size=${j.size},${j.size}`, `--screenshot=${shot}`,
      'file:///' + htmlFile.replace(/\\/g, '/'),
    ], { encoding: 'utf8', timeout: 60000 });
    if (!fs.existsSync(shot)) throw new Error(`${j.out}: снимок не создан (${(res.stderr || '').trim().slice(0, 300)})`);
    const buf = fs.readFileSync(shot);
    const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
    if (w !== j.size || h !== j.size) throw new Error(`${path.basename(j.out)}: размер ${w}×${h}, ожидался ${j.size}×${j.size}`);
    fs.mkdirSync(path.dirname(j.out), { recursive: true });
    fs.copyFileSync(shot, j.out);
    console.log(`${path.relative(path.resolve(RES_DIR, '..'), j.out)}: ${w}×${h}`);
  });
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}
console.log('→', RES_DIR);
