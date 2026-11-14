// Экраны поверх канваса: обычная HTML-вёрстка в #ui.
// Каждый экран — функция, которая получает параметры и возвращает HTML; действия — через data-act.
// Переключением и запуском боя управляет App (js/app.js).

const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

const starsHtml = (got, cls = '') =>
  `<span class="stars ${cls}">${got.map(g => `<span class="star${g ? ' on' : ''}">★</span>`).join('')}</span>`;

// Склонение: plural(3, 'корабль', 'корабля', 'кораблей')
function plural(n, one, few, many) {
  const m10 = n % 10, m100 = n % 100;
  if (m10 === 1 && m100 !== 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

const flagMark = flag => flag === 'france' ? '<span class="flag fr" title="Франция"></span>' : '<span class="flag uk" title="Великобритания"></span>';

// Состав эскадры: исторические имена с флагом и типом; безымянные — «Учебный щит × 5»
function fleetHtml(level) {
  const named = level.fleet.filter(e => e.name);
  const count = {};
  for (const e of level.fleet) if (!e.name) count[e.type] = (count[e.type] || 0) + 1;
  const items = named.map(e => `<li>${flagMark(e.flag)}<b>${esc(e.name)}</b> <small>${esc(BASE_CFG.ships[e.type].name.toLowerCase())}${e.hpMul > 1 ? ', прочнее обычного' : ''}${e.speedMul > 1 ? ', быстрый' : ''}${e.leaveAt ? `, уйдёт через ${fmtTime(e.leaveAt)}` : ''}</small></li>`);
  for (const [t, n] of Object.entries(count)) items.push(`<li>${esc(BASE_CFG.ships[t].name)} × ${n}</li>`);
  return `<ul class="fleet">${items.join('')}</ul>`;
}

const fmtTime = sec => `${Math.floor(sec / 60)}:${String(Math.floor(sec % 60)).padStart(2, '0')}`;

function starConditions(level) {
  const S = level.stars, W = level.win;
  const list = [W.type === 'survive'
    ? `Победа: продержаться ${fmtTime(W.time)} до отхода эскадры`
    : level.fleet.every(e => e.type === 'target') ? 'Победа: потопить все щиты' : 'Победа: потопить все корабли или заставить отступить'];
  list.push(S.allies ? 'Все свои корабли на плаву' : `Крепость цела больше чем на ${Math.round(S.fortress * 100)}%`);
  list.push(isFinite(S.powder) ? `Потратить не больше ${S.powder} ${plural(S.powder, 'мешка', 'мешков', 'мешков')} пороха` : 'Без ограничения пороха');
  return list;
}

// Карта кампании в виде морской лоции (без масштаба, viewBox 600×400, север вверху). Узкий полуостров
// с Никольской (север) и Сигнальной (юг) сопками отделяет губу (запад) от Ковша и внутреннего рейда (восток);
// Ковш — за косой Кошка (коса от восточного берега, вход в Ковш — у Сигнальной, перегорожен боном).
// Берег нарисован вокруг точек батарей (Batteries[*].map). Промеры глубин — для вида, не настоящие.
const MapGeo = {
  // Очертания — по перспективной карте боя 20 августа 1854 г. (docs/nn17082405.png), переведённой в вид сверху:
  // северный берег губы — полоса под Култушным озером; полуостров (Никольская — перешеек — Сигнальная);
  // Ковш к востоку от Никольской; коса Кошка; восточный берег рейда к обрыву Красного Яра
  land: [[-20,78],[40,80],[100,84],[150,88],[190,93],[214,96],[228,100],
    [228,115],[226,135],[232,155],[246,172],[256,188],[258,205],[258,222],[264,240],[276,256],[290,266],
    [302,256],[306,240],[304,222],[294,207],[290,192],[294,175],[298,155],[298,135],[297,120],
    [312,117],[330,115],[346,120],[356,132],[360,150],[364,172],[368,194],
    [356,201],[338,202],[322,203],[314,206],[316,211],[334,211],[356,212],[380,215],[404,220],
    [432,224],[460,226],[484,232],[500,246],[508,268],[510,292],[509,312],[514,340],[528,370],[546,400],[556,420],
    [640,420],[640,-20],[-20,-20]],
  lake: [[200,74],[214,62],[240,56],[270,56],[298,60],[318,68],[322,78],[306,86],[276,88],[246,88],[220,86]],
  // Никольская, Сигнальная, Петровская, Мишенная, Красный Яр и сопки за городом
  hills: [[264,145,20,32,-12], [284,236,12,15,-10], [455,150,40,28,-15], [240,22,44,16,0], [530,330,12,24,8], [560,60,30,22,0], [420,40,26,16,10]],
  town: [[312,96],[326,92],[340,100],[352,90],[366,98],[380,92],[394,102],[370,112],[380,128],[376,146],[392,116],[388,160],[380,176],[404,140],[398,180]],
  ships: [[200,330,1],[240,348,1],[170,362,1],[272,326,.8],[120,342,.8]],
  // Вся губа на врезке: порт на восточном берегу, выход в океан (Авачинские ворота) на юге
  bay: [[22,32],[38,18],[60,12],[82,16],[98,28],[106,44],[104,58],[98,70],[96,82],[100,96],[103,112],
    [93,112],[90,98],[86,88],[74,82],[62,86],[52,94],[42,88],[28,78],[18,60]],
  // Сглаженный замкнутый контур (Catmull-Rom → кубические Безье)
  smooth(p) {
    const n = p.length, g = i => p[(i + n) % n], f = v => +v.toFixed(1);
    let d = `M${p[0][0]},${p[0][1]}`;
    for (let i = 0; i < n; i++) {
      const p0 = g(i - 1), p1 = g(i), p2 = g(i + 1), p3 = g(i + 2);
      d += ` C${f(p1[0] + (p2[0] - p0[0]) / 6)},${f(p1[1] + (p2[1] - p0[1]) / 6)} ${f(p2[0] - (p3[0] - p1[0]) / 6)},${f(p2[1] - (p3[1] - p1[1]) / 6)} ${p2[0]},${p2[1]}`;
    }
    return d + 'Z';
  },
  inPoly(x, y, p) {
    let c = false;
    for (let i = 0, j = p.length - 1; i < p.length; j = i++) {
      const [xi, yi] = p[i], [xj, yj] = p[j];
      if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c;
    }
    return c;
  },
  compass(cx, cy, r) {
    let s = '';
    for (let i = 0; i < 32; i++) {
      const a = i * Math.PI / 16;
      s += `<line class="rhumb${i % 4 ? '' : ' main'}" x1="${cx}" y1="${cy}" x2="${(cx + Math.cos(a) * 900).toFixed(0)}" y2="${(cy + Math.sin(a) * 900).toFixed(0)}"/>`;
    }
    s += `<circle class="rose-ring" cx="${cx}" cy="${cy}" r="${r}"/><circle class="rose-ring thin" cx="${cx}" cy="${cy}" r="${r - 3}"/>`;
    const pt = (a, len) => `${(cx + Math.cos(a) * len).toFixed(1)},${(cy + Math.sin(a) * len).toFixed(1)}`;
    for (let i = 0; i < 8; i++) {
      const a = i * Math.PI / 4 - Math.PI / 2, L = i % 2 ? r * 0.55 : r, w = i % 2 ? r * 0.12 : r * 0.18;
      s += `<path class="rose-dark" d="M${cx},${cy} L${pt(a - Math.PI / 2, w)} L${pt(a, L)} Z"/><path class="rose-light" d="M${cx},${cy} L${pt(a + Math.PI / 2, w)} L${pt(a, L)} Z"/>`;
    }
    return s + `<text class="rose-n" x="${cx}" y="${cy - r - 4}" text-anchor="middle">С</text>`;
  },
  ship: (x, y, s) => `<g class="enemy" transform="translate(${x} ${y}) scale(${s})"><path d="M-11,0 L11,0 L8,4 L-8,4 Z"/><path d="M-5,-1 L-5,-13 L1,-2 Z M1,-1 L1,-16 L8,-2 Z"/></g>`,
  // Неизменная часть карты (всё, кроме батарей) — собирается один раз
  base() {
    if (this._base) return this._base;
    const landD = this.smooth(this.land), lakeD = this.smooth(this.lake);
    const iso = [[34, 'iso3'], [22, 'iso2'], [10, 'iso1']].map(([w, c]) =>
      `<path class="iso-edge" d="${landD}" stroke-width="${w * 2 + 1.2}"/><path class="${c}" d="${landD}" stroke-width="${w * 2}"/>`).join('');
    let seed = 11, snd = '';
    const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 170; i++) {
      const x = 15 + rnd() * 570, y = 15 + rnd() * 370, extra = rnd();
      if (this.inPoly(x, y, this.land) || (x < 160 && y < 140) || Math.hypot(x - 70, y - 215) < 40) continue;
      let dm = 1e9;
      for (const p of this.land) dm = Math.min(dm, Math.hypot(p[0] - x, p[1] - y));
      if (dm < 10) continue;
      snd += `<text x="${x.toFixed(0)}" y="${y.toFixed(0)}">${Math.round(Math.min(14, 1 + dm / 9 + extra * 2))}</text>`;
    }
    const contours = this.hills.map(h => {
      let s = '';
      for (let k = 1; k > 0.15; k -= 0.28)
        s += `<ellipse cx="${h[0]}" cy="${h[1]}" rx="${(h[2] * k).toFixed(1)}" ry="${(h[3] * k).toFixed(1)}" transform="rotate(${h[4]} ${h[0]} ${h[1]})"/>`;
      return s;
    }).join('');
    const inset = `<g class="inset" transform="translate(14 14)">
        <rect class="inset-land" width="130" height="112"/>
        <path class="inset-sea" d="M86,112 L94,100 L112,96 L130,88 L130,112 Z"/>
        <path class="inset-sea edge" d="${this.smooth(this.bay)}"/>
        <path class="river" d="M60,12 q-4,-6 -2,-12"/>
        <rect class="here" x="99" y="40" width="12" height="11"/>
        <text x="58" y="52" text-anchor="middle">Авачинская губа</text><text x="126" y="108" text-anchor="end">Тихий ок.</text>
        <text x="64" y="9">р. Авача</text><text class="small" x="113" y="38">порт</text>
        <rect class="inset-frame" width="130" height="112"/></g>`;
    return this._base = `
      <defs><linearGradient id="mapSea" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#9cc3d3"/><stop offset="1" stop-color="#cfe3ea"/></linearGradient></defs>
      <rect class="sea" width="600" height="400"/>
      ${iso}
      <g class="soundings">${snd}</g>
      ${this.compass(70, 215, 32)}
      <path class="land" d="${landD}"/>
      <g class="contours">${contours}</g>
      <path class="lake" d="${lakeD}"/>
      <g class="town">${this.town.map(([x, y]) => `<rect x="${x}" y="${y}" width="8" height="6"/>`).join('')}</g>
      <path class="boom" d="M293,206 L313,207"/>
      <g class="geo">
        <text x="262" y="50" text-anchor="middle">Култушное оз.</text>
        <text class="town-name" x="398" y="74">ПЕТРОПАВЛОВСК</text>
        <text transform="translate(260 150) rotate(-101)" text-anchor="middle">Никольская</text>
        <text x="455" y="154" text-anchor="middle">Петровская</text>
        <text x="518" y="352">Красный Яр</text><text x="330" y="146" text-anchor="middle">Ковш</text>
        <text class="plain small" x="316" y="226">бон</text>
        <text class="plain" x="400" y="262" text-anchor="middle">Внутренний рейд</text>
        <text class="plain bay" x="22" y="286">АВАЧИНСКАЯ ГУБА</text>
        <text class="plain note" x="40" y="392">якорная стоянка союзной эскадры</text>
        <text class="plain note" x="580" y="386" text-anchor="end">глубины в саженях</text>
      </g>
      ${this.ships.map(([x, y, s]) => this.ship(x, y, s)).join('')}
      ${inset}`;
  },
};

function mapSvg(nextLevel) {
  const marks = Object.entries(Batteries).map(([key, b]) => {
    const levels = Levels.list.filter(l => l.battery === key);
    const open = levels.filter(l => Profile.isUnlocked(l));
    const done = levels.length && levels.every(l => Profile.levelRecord(l.id).won);
    const next = nextLevel && nextLevel.battery === key;
    const cls = next ? 'next' : done ? 'done' : open.length ? 'open' : 'locked';
    const nums = levels.map(l => l.n).join(' · ');
    const label = b.name.replace('Батарея ', '');
    const left = (b.map.side || (b.map.x < 300 ? 'left' : 'right')) === 'left';
    const lx = left ? -12 : 12, anchor = left ? 'end' : 'start';
    return `
      <g class="bat ${cls}">
        ${next ? `<circle class="pulse" cx="${b.map.x}" cy="${b.map.y}" r="13"/>` : ''}
        <circle class="ring" cx="${b.map.x}" cy="${b.map.y}" r="7.5"/>
        <circle class="dot" cx="${b.map.x}" cy="${b.map.y}" r="5"/>
        <text x="${b.map.x + lx}" y="${b.map.y - 2}" text-anchor="${anchor}">${esc(label)}</text>
        <text class="nums" x="${b.map.x + lx}" y="${b.map.y + 13}" text-anchor="${anchor}">бои ${nums}</text>
      </g>`;
  }).join('');
  return `
    <svg class="map" viewBox="0 0 600 400" role="img" aria-label="Карта Авачинской губы и батарей Петропавловского порта">
      ${MapGeo.base()}
      ${marks}
      <rect class="frame" x="3" y="3" width="594" height="394"/>
    </svg>`;
}

const rub = n => `${n.toLocaleString('ru-RU')} руб.`;
const treasuryHtml = () => `<span class="treasury" title="Казна">${rub(Profile.data.treasury)}</span>`;

// Одно улучшение в мастерской: значение сейчас → после покупки, деления уровней, кнопка с ценой
function upgradeRow(key) {
  const up = UPGRADES[key], st = Profile.upgradeStatus(key);
  const pips = Array.from({ length: up.maxLevel }, (_, i) => `<span class="pip${i < st.lvl ? ' on' : ''}"></span>`).join('');
  const now = up.value(st.lvl);
  const next = st.lvl < up.maxLevel ? up.value(st.lvl + 1) : null;
  const btn = next
    ? `<button class="buy${st.ok ? ' primary' : ''}" ${st.ok ? `data-act="buyUpgrade" data-key="${key}"` : 'disabled'}>${rub(st.price)}</button>`
    : '<span class="maxed">максимум</span>';
  return `
    <div class="upg">
      <div class="upg-head"><b>${esc(up.name)}</b><span class="pips">${pips}</span></div>
      <div class="upg-val">${esc(now)}${next ? ` <span class="arrow">→</span> <span class="next">${esc(next)}</span>` : ''}</div>
      <small>${esc(up.hint)}</small>
      <div class="upg-buy">${btn}${next && !st.ok ? `<small class="why">${esc(st.reason)}</small>` : ''}</div>
    </div>`;
}

function ammoRow(type) {
  const A = AMMO[type], B = BASE_CFG.balls[type], st = Profile.ammoStatus(type);
  const btn = st.have < A.max
    ? `<button class="buy${st.ok ? ' primary' : ''}" ${st.ok ? `data-act="buyAmmo" data-type="${type}"` : 'disabled'}>+1 за ${rub(A.price)}</button>`
    : '<span class="maxed">максимум</span>';
  return `
    <div class="upg">
      <div class="upg-head"><b>${esc(B.name)} ядро</b><span class="ammo-have">${st.have} шт. в запасе</span></div>
      <small>${esc(A.hint)}</small>
      <div class="upg-buy">${btn}${st.have < A.max && !st.ok ? `<small class="why">${esc(st.reason)}</small>` : ''}</div>
    </div>`;
}

// Разделы мастерской: ветки улучшений и ядра. done/max — куплено уровней (пачек) из возможных, can — сколько можно купить сейчас
function workshopSections() {
  const upg = BRANCHES.map(b => {
    const keys = Object.keys(UPGRADES).filter(k => UPGRADES[k].branch === b.key);
    const st = keys.map(k => Profile.upgradeStatus(k));
    return {
      key: b.key, name: b.name, note: b.note, rows: () => keys.map(upgradeRow).join(''),
      done: st.reduce((s, x) => s + x.lvl, 0), max: st.reduce((s, x) => s + x.max, 0), can: st.filter(x => x.ok).length,
    };
  });
  const types = Object.keys(AMMO), st = types.map(t => Profile.ammoStatus(t));
  upg.push({
    key: 'ammo', name: 'Ядра', note: 'Чугунное — без счёта. Покупные — поштучно и тратятся; перезапуск боя возвращает выпущенные в нём', rows: () => types.map(ammoRow).join(''),
    done: st.reduce((s, x) => s + x.have, 0), max: st.reduce((s, x) => s + x.max, 0), can: st.filter(x => x.ok).length,
  });
  return upg;
}

function sectionCard(s) {
  const pct = s.max ? Math.round(100 * s.done / s.max) : 0;
  return `
    <button class="section${s.can ? ' can' : ''}" data-act="wsSection" data-section="${s.key}">
      <span class="sec-head"><b>${esc(s.name)}</b><span class="sec-arrow">→</span></span>
      <small>${esc(s.note)}</small>
      <span class="sec-bar"><span style="width:${pct}%"></span></span>
      <span class="sec-foot"><span>${s.key === 'ammo' ? 'ядер' : 'уровней'}: ${s.done} из ${s.max}</span>
        ${s.done >= s.max ? '<span class="maxed">всё куплено</span>' : s.can ? `<span class="can-buy">можно купить: ${s.can}</span>` : ''}</span>
    </button>`;
}

// Следующий бой, который стоит сыграть: первый открытый и ещё не выигранный
function nextToPlay() {
  return Levels.list.find(l => Profile.isUnlocked(l) && !Profile.levelRecord(l.id).won) || null;
}

// Заголовок меню — памятная чугунная доска (SVG; выбрана пользователем из превью): арка со скрещёнными
// стволами, литые буквы (тень + блик + сталь), год в лавровых ветвях. Буквы — Playfair Display SC 900.
const TITLE_PLATE = (() => {
  const plate = 'M28,182 V72 Q28,32 72,32 H152 Q200,8 248,32 H328 Q372,32 372,72 V182z';
  const barrel = 'M-6,-7 Q-12,0 -6,7 L0,9 L60,6 L64,7 L64,-7 L60,-6 L0,-9z';
  const barrels = fill => [-150, -30].map(a =>
    `<g transform="rotate(${a}) translate(-30,0)" fill="${fill}"><path d="${barrel}"/><circle cx="-10" r="3.5"/></g>`).join('');
  const embossed = (x, y, txt, fill, hi = 0.5) =>
    `<text x="${x}" y="${y}" fill="#0b0d0f" transform="translate(1.5,2.5)">${txt}</text>` +
    (hi ? `<text x="${x}" y="${y}" fill="#fff" fill-opacity="${hi}" transform="translate(-.8,-.8)">${txt}</text>` : '') +
    `<text x="${x}" y="${y}" fill="${fill}">${txt}</text>`;
  // Лавр: по 6 пар листьев вдоль дуги по обе стороны от года
  let laurel = '';
  for (const side of [-1, 1]) {
    const x0 = 200 + side * 30, x1 = 200 + side * 70, x2 = 200 + side * 100;
    laurel += `<path d="M${x0},164 Q${x1},162 ${x2},146" fill="none" stroke="#7d858c" stroke-width="1.5"/>`;
    for (let i = 0; i < 6; i++) {
      const t = (i + 0.5) / 6, u = 1 - t;
      const x = (u * u * x0 + 2 * t * u * x1 + t * t * x2).toFixed(1);
      const y = (u * u * 164 + 2 * t * u * 162 + t * t * 146).toFixed(1);
      const ang = side * (-20 - t * 30);
      for (const up of [-1, 1]) laurel += `<ellipse cx="${x}" cy="${y}" rx="7" ry="2.6" transform="rotate(${(ang + up * 45 * side).toFixed(1)} ${x} ${y}) translate(${side * 6} 0)" fill="url(#tpSteel)" stroke="#0b0d0f" stroke-width=".6"/>`;
    }
  }
  return `
    <svg class="title-plate" viewBox="0 0 400 200" role="img" aria-label="Петропавловск, 1854">
      <defs>
        <linearGradient id="tpIron" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#555c63"/><stop offset="1" stop-color="#2b3035"/></linearGradient>
        <linearGradient id="tpFrame" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#868e95"/><stop offset=".5" stop-color="#4a5157"/><stop offset="1" stop-color="#1e2226"/></linearGradient>
        <linearGradient id="tpSteel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#d4d8db"/><stop offset=".5" stop-color="#8b9399"/><stop offset="1" stop-color="#5d656b"/></linearGradient>
        <radialGradient id="tpRivet" cx=".35" cy=".35" r=".7"><stop offset="0" stop-color="#d8dcdf"/><stop offset="1" stop-color="#3a3f44"/></radialGradient>
        <filter id="tpGrain" x="0" y="0" width="100%" height="100%">
          <feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="3" result="n"/>
          <feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .55 -.15" result="g"/>
          <feComposite in="g" in2="SourceGraphic" operator="in"/>
        </filter>
      </defs>
      <path d="M18,192 V70 Q18,22 70,22 H150 Q200,-4 250,22 H330 Q382,22 382,70 V192z" fill="url(#tpFrame)"/>
      <path d="${plate}" fill="url(#tpIron)" stroke="#16191c" stroke-width="2"/>
      <path d="${plate}" fill="#000" filter="url(#tpGrain)"/>
      <path d="M36,174 V74 Q36,40 74,40 H154 Q200,17 246,40 H326 Q364,40 364,74 V174z" fill="none" stroke="#868e95" stroke-opacity=".45"/>
      <g transform="translate(200,60)">
        <g transform="translate(1,1.5)">${barrels('#0b0d0f')}</g>${barrels('url(#tpSteel)')}
        <circle r="5" fill="url(#tpRivet)"/>
      </g>
      <g font-family="'Playfair Display SC', Georgia, serif" font-weight="900" font-size="32" text-anchor="middle" letter-spacing=".5">${embossed(200, 118, 'ПЕТРОПАВЛОВСК', 'url(#tpSteel)')}</g>
      ${laurel}
      <g font-family="'Old Standard TT', Georgia, serif" font-weight="700" font-size="17" text-anchor="middle" letter-spacing="3">${embossed(200, 160, '1854', '#c3c9cd', 0)}</g>
      <g fill="url(#tpRivet)"><circle cx="46" cy="166" r="4.5"/><circle cx="354" cy="166" r="4.5"/></g>
    </svg>`;
})();

const Screens = {
  menu() {
    const cont = Profile.hasProgress();
    return `
      <div class="panel menu">
        <h1>${TITLE_PLATE}</h1>
        <p class="sub">Оборона порта</p>
        <div class="col">
          ${cont ? `<button class="primary" data-act="map">Продолжить</button>` : ''}
          <button class="${cont ? '' : 'primary'}" data-act="newCampaign">Новая кампания</button>
          <button data-act="settings">Настройки</button>
        </div>
        ${cont ? `<p class="note">Звёзд: ${Profile.totalStars()} из ${Levels.list.length * 3}${Profile.campaignDone() ? ' · кампания пройдена' : ''}</p>` : ''}
      </div>`;
  },

  confirmNew() {
    return `
      <div class="panel">
        <h2>Начать заново?</h2>
        <p>Звёзды и весь прогресс кампании будут стёрты.</p>
        <div class="row">
          <button class="danger" data-act="confirmNew">Стереть и начать</button>
          <button data-act="menu">Отмена</button>
        </div>
      </div>`;
  },

  // Карта кампании: схема губы с батареями и список боёв по главам
  map() {
    const next = nextToPlay();
    let html = '', chapter = null;
    for (const l of Levels.list) {
      if (l.chapter !== chapter) {
        if (chapter !== null) html += '</div>';
        chapter = l.chapter;
        const ch = Levels.chapters[chapter], missing = Profile.starsMissing(l);
        html += `<h3>Глава ${chapter} · ${esc(ch.title)}${missing ? ` <small class="gate">нужно ещё ${missing} ★</small>` : ''}</h3><div class="levels">`;
      }
      const open = Profile.isUnlocked(l), rec = Profile.levelRecord(l.id);
      html += `
        <button class="level${open ? '' : ' locked'}${next === l ? ' next' : ''}" ${open ? `data-act="briefing" data-id="${esc(l.id)}"` : 'disabled'}>
          <span class="num">${l.n}</span>
          <span class="info"><b>${esc(l.title)}</b><small>${esc(l.date || '')} · ${esc(Levels.batteryOf(l).name.replace('Батарея ', ''))}</small></span>
          ${open ? starsHtml(rec.stars) : '<span class="lock">закрыт</span>'}
        </button>`;
    }
    if (chapter !== null) html += '</div>';
    const done = Profile.campaignDone();
    return `
      <div class="panel campaign">
        <div class="head">
          <h2>Кампания</h2>
          <span class="total">${treasuryHtml()} · ${starsHtml([true], 'one')} ${Profile.totalStars()} из ${Levels.list.length * 3}</span>
        </div>
        ${done ? '<p class="win-note">Кампания пройдена: эскадра ушла из Авачинской губы. Бои можно переигрывать ради звёзд.</p>' : ''}
        <div class="campaign-body">
          <div class="map-wrap">${mapSvg(next)}</div>
          <div class="list">${html}</div>
        </div>
        <div class="row">
          ${next ? `<button class="primary" data-act="briefing" data-id="${esc(next.id)}">Бой ${next.n}: ${esc(next.title)}</button>` : ''}
          ${done ? '<button data-act="epilogue">Эпилог</button>' : ''}
          <button data-act="workshop">Мастерская</button>
          <button data-act="menu">В меню</button>
        </div>
      </div>`;
  },

  briefing({ level }) {
    const rec = Profile.levelRecord(level.id), bat = Levels.batteryOf(level);
    const cfg = Levels.buildConfig(level, Profile.data);
    const fog = cfg.weather.fog, PS = cfg.powderStore;
    const support = cfg.fortGuns.count, slots = Levels.buildConfig(level, Profile.maxed()).fortGuns.count;
    const harbour = cfg.scene === 'harbour';
    const spotChoice = !harbour && support === 1 && slots === 2;
    const genitive = { 'Аврора': '«Авроре»', 'Двина': '«Двине»' };
    const aboard = (cfg.allies || []).filter(a => a.support).slice(0, support)
      .map(a => genitive[a.name] || `«${a.name}»`).join(' и ');
    const ammo = Object.entries(cfg.ammo).filter(([, n]) => n > 0)
      .map(([t, n]) => `${esc(cfg.balls[t].name.toLowerCase())} — ${n} шт.`).join(', ');
    const supportText = support
      ? `${support} ${plural(support, 'пушка', 'пушки', 'пушек')} ${harbour ? `— на ${esc(aboard)}` : 'на крепости'}` +
        (spotChoice ? `: <span class="seg">${['wall', 'tower'].map(k => `<button class="${cfg.fortGuns.spot === k ? 'on' : ''}" data-act="fortSpot" data-spot="${k}" data-id="${esc(level.id)}">${k === 'wall' ? 'на стене' : 'на башне'}</button>`).join('')}</span>` : '')
      : slots ? `нет — купите в мастерской (на батарее ${slots} ${plural(slots, 'место', 'места', 'мест')})` : 'нет — стреляете только вы';
    const powderText = PS.resupply === false
      ? `${PS.start} ${plural(PS.start, 'мешок', 'мешка', 'мешков')} в погребе, подвоза нет`
      : `${PS.start} ${plural(PS.start, 'мешок', 'мешка', 'мешков')} ${PS.start > PS.capacity ? `завезено заранее (склад вмещает ${PS.capacity})` : `на складе (вмещает ${PS.capacity})`}, подвоз — мешок за ${String(PS.resupplyEvery).replace('.', ',')} с`;
    return `
      <div class="panel wide">
        <p class="sub">Глава ${level.chapter} · бой ${level.n} · ${esc(level.date || '')}</p>
        <h2>${esc(level.title)}</h2>
        ${level.history ? `<div class="history">${[].concat(level.history).map(p => `<p>${esc(p)}</p>`).join('')}</div>` : ''}
        ${level.briefing ? `<p>${esc(level.briefing)}</p>` : ''}
        <dl>
          ${harbour
            ? `<dt>Место</dt><dd>${esc(bat.name)} — ${esc(bat.place)}${bat.commander !== '—' ? `. Командир — ${esc(bat.commander)}` : ''}; ${esc(bat.guns)}</dd>`
            : `<dt>Батарея</dt><dd>${esc(bat.name)} — ${esc(bat.place)}. Командир — ${esc(bat.commander)}; ${esc(bat.guns)}</dd>`}
          <dt>Эскадра</dt><dd>${fleetHtml(level)}</dd>
          <dt>Поддержка</dt><dd>${supportText}</dd>
          <dt>Порох</dt><dd>${powderText}</dd>
          <dt>Ядра</dt><dd>чугунные без счёта${ammo ? `; ${ammo}` : ''}</dd>
          ${!harbour && cfg.rampart.level ? `<dt>Вал</dt><dd>${esc(UPGRADES.rampart.value(cfg.rampart.level))} перед стеной</dd>` : ''}
          ${fog ? `<dt>Погода</dt><dd>туман и волнение</dd>` : ''}
        </dl>
        <ul class="conds">${starConditions(level).map((c, i) => `<li>${starsHtml([rec.stars[i]], 'one')} ${c}</li>`).join('')}</ul>
        <div class="row">
          <button class="primary" data-act="start" data-id="${esc(level.id)}">В бой</button>
          <button data-act="workshop" data-id="${esc(level.id)}">Мастерская</button>
          <button data-act="map">На карту</button>
        </div>
      </div>`;
  },

  // Мастерская: казна, разделы (четыре ветки улучшений и ядра), в разделе — его улучшения.
  // back — id боя, к брифингу которого вернуться; section — открытый раздел (нет — список разделов)
  workshop({ back, section } = {}) {
    const backLevel = back && Levels.get(back);
    const sec = section && workshopSections().find(s => s.key === section);
    const body = sec ? `
        <div class="ws-nav">
          <button data-act="wsSection">← Разделы</button>
          <h3>${esc(sec.name)}</h3>
        </div>
        <p class="note">${esc(sec.note)}</p>
        <div class="branches">${sec.rows()}</div>` : `
        <p class="sub">Казну дают потопленные корабли и новые звёзды. Звёзды не тратятся: старшие уровни открываются
          по их числу (${UPGRADE_STARS.slice(3).map((n, i) => `${i + 3}-й — ${n} ★`).join(', ')}).</p>
        <div class="sections">${workshopSections().map(sectionCard).join('')}</div>`;
    return `
      <div class="panel workshop">
        <div class="head">
          <h2>Мастерская</h2>
          <span class="total">${treasuryHtml()} · ${starsHtml([true], 'one')} ${Profile.totalStars()}</span>
        </div>
        ${body}
        <div class="row">
          ${backLevel ? `<button class="primary" data-act="briefing" data-id="${esc(backLevel.id)}">К бою ${backLevel.n}: ${esc(backLevel.title)}</button>` : ''}
          <button class="${backLevel ? '' : 'primary'}" data-act="map">На карту</button>
        </div>
      </div>`;
  },

  // Настройки: звук, подсказки обучения, справка по управлению. back — экран, куда вернуться
  settings() {
    const S = Settings.data;
    const toggle = (key, label, hint) => `
      <label class="toggle"><span><b>${label}</b><small>${hint}</small></span>
        <button class="switch${S[key] ? ' on' : ''}" data-act="toggle" data-key="${key}" aria-pressed="${S[key]}"><span class="t">${S[key] ? 'вкл' : 'выкл'}</span></button>
      </label>`;
    return `
      <div class="panel wide settings">
        <h2>Настройки</h2>
        ${toggle('sound', 'Звук', 'Выстрелы, попадания и прибой. M — включить или выключить в любой момент')}
        <label class="toggle"><span><b>Громкость</b></span>
          <input type="range" min="0" max="100" step="5" value="${Math.round(S.volume * 100)}" data-set="volume" ${S.sound ? '' : 'disabled'}>
        </label>
        ${toggle('hints', 'Подсказки', 'Обучение по ходу боя, пока бой ещё не выигран')}
        <h3>Управление в бою</h3>
        <dl class="keys">
          <dt>↑ ↓ или колесо мыши</dt><dd>угол ствола</dd>
          <dt>← → или кнопки 1–5</dt><dd>заряд пороха, мешков</dd>
          <dt>Пробел или «Огонь!»</dt><dd>выстрел</dd>
          <dt>Q или кнопка ядра</dt><dd>сменить ядро (когда есть покупные)</dd>
          <dt>Esc</dt><dd>пауза</dd>
          <dt>M</dt><dd>звук вкл/выкл</dd>
        </dl>
        <h3>Звуки</h3>
        <p class="credits">Записи с <a href="https://freesound.org" target="_blank" rel="noopener">Freesound</a>:
          выстрел пушки — man (CC BY 4.0), удар о дерево — Srehpog (CC BY 3.0);
          qubodup, craigsmith и Kinoton — CC0.
          Остальное синтезировано.</p>
        <div class="row"><button class="primary" data-act="back">Готово</button></div>
      </div>`;
  },

  pause() {
    return `
      <div class="panel">
        <h2>Пауза</h2>
        <div class="col">
          <button class="primary" data-act="resume">Продолжить</button>
          <button data-act="restart">Начать бой заново</button>
          <button data-act="settings" data-back="pause">Настройки</button>
          <button data-act="quit">Выйти на карту</button>
        </div>
        <p class="note">Esc — продолжить</p>
      </div>`;
  },

  epilogue() {
    const E = Levels.epilogue;
    return `
      <div class="panel wide epilogue">
        <p class="sub">Петропавловский Порт · 1854–1855</p>
        <h2>${esc(E.title)}</h2>
        <div class="history">${E.paragraphs.map(p => `<p>${esc(p)}</p>`).join('')}</div>
        <div class="row">
          <button class="primary" data-act="map">На карту</button>
          <button data-act="menu">В меню</button>
        </div>
      </div>`;
  },

  // unlocked — бой, который открылся этой победой (или null); missing — сколько звёзд не хватает до главы
  results({ level, res, record, reward, unlocked, finished }) {
    const next = Levels.next(level);
    const conds = starConditions(level);
    const missing = next && !unlocked && record.won ? Profile.starsMissing(next) : 0;
    let note = '';
    if (finished) note = '<p class="win-note">Кампания пройдена! Эскадра ушла из Авачинской губы, Петропавловск отстоял порт.</p>';
    else if (unlocked && unlocked.chapter !== level.chapter) note = `<p class="win-note">Открыта глава ${unlocked.chapter} · ${esc(Levels.chapters[unlocked.chapter].title)}</p>`;
    else if (missing) note = `<p class="gate-note">Для главы ${next.chapter} нужно ещё ${missing} ★ — переиграйте бои ради звёзд.</p>`;
    const canNext = res.win && next && Profile.isUnlocked(next);
    return `
      <div class="panel wide">
        <h2 class="${res.win ? 'win' : 'lose'}">${res.win ? 'Победа' : 'Поражение'}</h2>
        <p class="sub">${esc(level.title)} · ${esc(res.message)}</p>
        ${starsHtml(res.stars, 'big')}
        ${note}
        <ul class="conds">${conds.map((c, i) => `<li>${starsHtml([res.stars[i]], 'one')} ${c}</li>`).join('')}</ul>
        <dl>
          <dt>Потоплено</dt><dd>${res.sunk} из ${res.total}</dd>
          ${res.routed ? `<dt>Отступило</dt><dd>${res.routed} — ушли разбитыми</dd>` : ''}
          ${res.integrity === null
            ? `<dt>Корабли</dt><dd>${res.alliesAfloat} из ${res.alliesTotal} на плаву</dd>`
            : `<dt>Крепость</dt><dd>${Math.round(res.integrity * 100)}%</dd>`}
          <dt>Порох</dt><dd>${res.powderSpent} ${plural(res.powderSpent, 'мешок', 'мешка', 'мешков')}</dd>
          <dt>Точность</dt><dd>${res.shots ? `${Math.round(res.accuracy * 100)}% (${res.hits} из ${res.shots})` : 'не стреляли'}</dd>
          <dt>Время</dt><dd>${fmtTime(res.time)}</dd>
          <dt>Казна</dt><dd class="reward">+${rub(reward.total)} <small>(${[
            `за корабли ${rub(reward.ships)}`,
            reward.newStars ? `за ${reward.newStars} ${plural(reward.newStars, 'новую звезду', 'новые звезды', 'новых звёзд')} ${rub(reward.stars)}` : 'новых звёзд нет',
          ].join(', ')})</small> · всего ${rub(Profile.data.treasury)}</dd>
        </dl>
        ${record.won ? `<p class="note">Звёзды за все попытки:${starsHtml(record.stars, 'one')}</p>` : ''}
        <div class="row">
          ${canNext ? `<button class="primary" data-act="briefing" data-id="${esc(next.id)}">Следующий бой</button>` : ''}
          ${finished ? '<button class="primary" data-act="epilogue">Эпилог</button>' : ''}
          <button class="${canNext || finished ? '' : 'primary'}" data-act="restart">Ещё раз</button>
          <button data-act="workshop" data-id="${esc((canNext ? next : level).id)}">Мастерская</button>
          <button data-act="map">На карту</button>
        </div>
      </div>`;
  },
};
