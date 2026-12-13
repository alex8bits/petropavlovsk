// Пробник боя у ковша (веб): по зёрнам — время гибели своих, HP/вода/люди/пробоины на отсечках, попадания по своим.
// Запуск (из core/): node tool/reference/probe_harbour_web.js <profile> <passive 0|1> <from> <count> [id] > build/bot/<файл>.jsonl
// Нужен веб-репозиторий игры рядом: ../../../../game (tools/node-env.js, planck в tools/.cache или PLANCK_JS).
const { loadGame } = require('../../../../game/tools/node-env');
const [,, profile = 'zero', passiveArg = '1', from = '1', count = '8', id = 'aurora-defence'] = process.argv;
const passive = passiveArg === '1';
const out = [];
for (let i = 0; i < +count; i++) {
  const seed = +from + i * 1000 + 6;
  const g = loadGame(undefined, { physics: true, seed });
  g.ctx.__a = { id, profile, passive };
  const r = g.run(`(() => {
    const lv = Levels.get(__a.id); Game.stop(); Game.start(lv, Bot.profileOf(__a.profile)); Game.paused = true;
    Bot.balls = ['bomb','hot','heavy']; Bot.aimY = 0.3; Game.cannon.ballType = Bot.pickBall();
    const snaps = []; const marks = [15, 30, 45, 60]; let mi = 0; const deaths = {}; const minHp = {}; const maxW = {}; const en = {};
    while (!Game.endReported && Game.time < 600) {
      if (!__a.passive && Game.state === 'play') Bot.aim();
      Game.step(CFG.world.step);
      for (const s of Game.ships) { if (s.ally) continue; const k = s.name; if (!s.alive && !en[k+'†']) en[k+'†'] = +Game.time.toFixed(1) + (s.floodSunk ? 'w' : ''); if (s.routed && !en[k+'↩']) en[k+'↩'] = +Game.time.toFixed(1); }
      for (const s of Game.allies) {
        const k = s.name || s.type; if (!s.alive && deaths[k] == null) deaths[k] = { t: +Game.time.toFixed(1), flood: !!s.floodSunk };
        if (s.alive) { minHp[k] = Math.min(minHp[k] ?? 1, s.hp / s.maxHp); maxW[k] = Math.max(maxW[k] ?? 0, s.water / s.holdArea); }
      }
      if (mi < marks.length && Game.time >= marks[mi]) {
        snaps.push({ t: marks[mi], a: Game.allies.map(s => [s.name || s.type, +(s.hp / s.maxHp).toFixed(2), +(s.water / s.holdArea).toFixed(2), s.men, s.leaks.length].join(':')).join(' ') });
        mi++;
      }
    }
    return { state: Game.state, en, powder: Game.results().powderSpent, deaths, minHp, maxW, snaps };
  })()`);
  out.push({ seed, ...JSON.parse(JSON.stringify(r)) });
  console.log(JSON.stringify(out[out.length - 1]));
}
