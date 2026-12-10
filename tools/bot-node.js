// Веб-бот в Node: настоящая физика planck, прогон кампании по зерну, эталон исходов для Dart-порта.
// Запуск: node tools/bot-node.js --profile zero|max --runs 4 [--passive] [--ids a,b] [--seed 1] [--out <file>]
// Каждый прогон — новый контекст (loadGame с physics), зерно = seed + runIndex·1000 + levelIndex (levelIndex — индекс боя в Levels.list).
// Файл пишется после каждого боя; по умолчанию — ../petropavlovsk_flutter/core/test/reference/bot_web_<profile>[_passive].json.

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
const { loadGame } = require('./node-env');

const args = process.argv.slice(2);
const opt = (name, def) => { const i = args.indexOf(`--${name}`); return i < 0 ? def : args[i + 1]; };
const profile = opt('profile', 'zero');
const runs = Number(opt('runs', 4));
const passive = args.includes('--passive');
const ids = opt('ids', null) ? opt('ids').split(',') : null;
const seedBase = Number(opt('seed', 1));
const out = path.resolve(opt('out', path.join(__dirname, `../../petropavlovsk_flutter/core/test/reference/bot_web_${profile}${passive ? '_passive' : ''}.json`)));

let webCommit = 'unknown';
try { webCommit = execSync('git rev-parse --short HEAD', { cwd: path.resolve(__dirname, '..'), encoding: 'utf8' }).trim(); } catch (e) { /* не git */ }

const list = loadGame(undefined, { physics: true }).run('Levels.list.map(l => ({ id: l.id, n: l.n }))');
const result = { webCommit, profile, passive, runs, seedBase, levels: [] };
const median = a => { const s = [...a].sort((x, y) => x - y); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };

const summary = [];
list.forEach((lv, levelIndex) => {
  if (ids && !ids.includes(lv.id)) return;
  const row = { id: lv.id, n: lv.n, results: [], wins: 0 };
  result.levels.push(row);
  for (let i = 0; i < runs; i++) {
    const seed = seedBase + i * 1000 + levelIndex;
    const t0 = Date.now();
    const g = loadGame(undefined, { physics: true, seed });
    g.ctx.__args = { id: lv.id, passive, profile };
    const r = g.run(`Bot.run(__args.id, { profile: __args.profile, passive: __args.passive, ball: ['bomb', 'hot', 'heavy'] })`);
    const res = JSON.parse(JSON.stringify({ ...r, seed }));
    row.results.push(res);
    if (res.state === 'win') row.wins++;
    console.log(`${lv.id} #${i + 1}: ${res.state} ${res.sunk} о${res.routed} в${res.flooded} к${res.integrity} п${res.powder} ★${res.stars} (${((Date.now() - t0) / 1000).toFixed(1)} с)`);
  }
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, JSON.stringify(result, null, 1) + '\n');
  const integ = row.results.map(r => r.integrity).filter(x => x != null);
  summary.push(`${lv.n} ${lv.id}: победы ${row.wins}/${runs}, порох (медиана) ${median(row.results.map(r => r.powder))}, ` +
    `целостность (средняя) ${integ.length ? Math.round(integ.reduce((a, b) => a + b, 0) / integ.length) : '-'}, ` +
    `затоплено водой ${row.results.reduce((a, r) => a + r.flooded, 0)}`);
});
console.log('\nСводка:\n' + summary.join('\n'));
console.log(`Записано: ${out}`);
