// Выгрузка данных игры для Flutter-порта: BASE_CFG, батареи, уровни, главы и эпилог, мастерская → JSON.
// Запуск из корня веб-репо: node tools/export-data.js [outDir]
// По умолчанию outDir — ../petropavlovsk_flutter/core/assets/data. Функции из данных (шаги обучения,
// улучшения value/apply) пишутся маркером {"$fn": id, "src": текст}; Infinity у stars.powder уровней — null.

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
const { loadGame } = require('./node-env.js');

// Рекурсивная сериализация: id — префикс функций (дочерние ключи дописываются через «/»),
// path — путь для сообщений об ошибке и для правила stars.powder
function toData(value, id, p) {
  if (typeof value === 'function') {
    return { $fn: id || p, src: value.toString() };
  }
  if (value === undefined) throw new Error('undefined at ' + p);
  if (value === null) return null;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) {
      if (value === Infinity && /^levels\[\d+\]\.stars\.powder$/.test(p)) return null;
      throw new Error('non-finite at ' + p);
    }
    return value;
  }
  if (Array.isArray(value)) {
    return value.map((v, i) => toData(v, id ? `${id}/${i}` : String(i), `${p}[${i}]`));
  }
  if (typeof value === 'object') {
    const out = {};
    for (const k of Object.keys(value)) {
      out[k] = toData(value[k], id ? `${id}/${k}` : k, `${p}.${k}`);
    }
    return out;
  }
  return value;
}

function gitOut(cmd, root) {
  try {
    return execSync(cmd, { cwd: root, stdio: ['ignore', 'pipe', 'ignore'] }).toString();
  } catch (e) {
    return null;
  }
}

function main() {
  const defaultOut = path.resolve(__dirname, '../../petropavlovsk_flutter/core/assets/data');
  const outDir = process.argv[2] ? path.resolve(process.argv[2]) : defaultOut;
  fs.mkdirSync(outDir, { recursive: true });

  const game = loadGame();
  const { run, root } = game;

  const config = toData(run('BASE_CFG'), '', 'config');
  const batteries = toData(run('Batteries'), '', 'batteries');

  const levelsRaw = run('Levels.list');
  const levels = levelsRaw.map((lvl, i) => toData(lvl, `level/${lvl.id}`, `levels[${i}]`));

  const campaign = {
    chapters: toData(run('Levels.chapters'), '', 'chapters'),
    epilogue: toData(run('Levels.epilogue'), '', 'epilogue'),
  };

  const upgradeKeys = run('Object.keys(UPGRADES)');
  const upgrades = upgradeKeys.map((k, i) => ({
    key: k,
    ...toData(run(`UPGRADES[${JSON.stringify(k)}]`), `upgrade/${k}`, `upgrades[${i}]`),
  }));
  const workshop = {
    branches: toData(run('BRANCHES'), '', 'branches'),
    upgradeStars: toData(run('UPGRADE_STARS'), '', 'upgradeStars'),
    upgrades,
    ammo: toData(run('AMMO'), '', 'ammo'),
  };

  const files = ['config.json', 'batteries.json', 'levels.json', 'campaign.json', 'workshop.json'];
  const dirty = gitOut('git status --porcelain -- js levels', root);
  const meta = {
    webCommit: (gitOut('git rev-parse --short HEAD', root) || '').trim() || null,
    webDirty: dirty === null ? null : dirty.trim().length > 0,
    exportedAt: new Date().toISOString(),
    files,
  };

  const data = {
    'config.json': config,
    'batteries.json': batteries,
    'levels.json': levels,
    'campaign.json': campaign,
    'workshop.json': workshop,
    'meta.json': meta,
  };
  for (const [name, obj] of Object.entries(data)) {
    const file = path.join(outDir, name);
    fs.writeFileSync(file, JSON.stringify(obj, null, 2) + '\n');
    console.log(`${name} ${fs.statSync(file).size} байт`);
  }
}

main();
