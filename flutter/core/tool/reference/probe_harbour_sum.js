// Сводка пробника боя у ковша: node tool/reference/probe_harbour_sum.js build/bot/<файл>.jsonl (из core/).
const fs = require('fs');
const rows = fs.readFileSync(process.argv[2], 'utf8').trim().split('\n').filter(l => l.startsWith('{')).map(JSON.parse);
const n = rows.length, avg = a => a.length ? (a.reduce((x, y) => x + y, 0) / a.length).toFixed(2) : '-';
console.log('runs', n, 'wins', rows.filter(r => r.state === 'win').length);
for (const k of ['Аврора', 'Двина']) {
  const d = rows.filter(r => r.deaths[k]);
  console.log(k, 'sunk', d.length, 'flood', d.filter(r => r.deaths[k].flood).length, 'tDeath avg', avg(d.map(r => r.deaths[k].t)),
    'maxW avg', avg(rows.map(r => r.maxW[k] ?? 0)));
  for (const t of [15, 30, 45]) {
    const v = rows.map(r => (r.snaps.find(s => s.t === t) || {}).a).filter(Boolean).map(a => a.split(' ').find(x => x.startsWith(k))).filter(Boolean).map(x => x.split(':').map(Number));
    console.log('  t', t, 'n', v.length, 'hp', avg(v.map(x => x[1])), 'water', avg(v.map(x => x[2])), 'men', avg(v.map(x => x[3])), 'leaks', avg(v.map(x => x[4])));
  }
}
if (rows[0].en) {
  const names = new Set(rows.flatMap(r => Object.keys(r.en).map(k => k.slice(0, -1))));
  console.log('powder avg', avg(rows.map(r => r.powder)));
  for (const nm of names) {
    const s = rows.filter(r => r.en[nm + '†'] != null), ro = rows.filter(r => r.en[nm + '↩'] != null);
    const out = rows.map(r => Math.min(parseFloat(r.en[nm + '†'] ?? 1e9), parseFloat(r.en[nm + '↩'] ?? 1e9))).filter(x => x < 1e8);
    console.log(' ', nm, 'sunk', s.length, '(water', s.filter(r => String(r.en[nm + '†']).endsWith('w')).length + ')', 'routed', ro.length, 'out of fight', out.length, 'tOut avg', avg(out));
  }
}
