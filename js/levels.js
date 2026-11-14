// Уровни как данные. Каждый бой — отдельный файл в levels/, который вызывает Levels.add({...}).
// Файлы подключаются в index.html после этого скрипта.
//
// Формат уровня:
//   id        — строка, ключ в сохранении (не менять после выпуска: иначе прогресс потеряется)
//   n         — порядковый номер в кампании (1, 2, …); бой n+1 открывается победой в бою n
//   chapter   — номер главы (описание глав — в Levels.chapters ниже)
//   battery   — ключ из Batteries (место: рельеф, кладка или свои корабли, точка на карте)
//   title, date, briefing — тексты для карты и брифинга; history — историческая справка: строка или массив абзацев
//               (факты — только сверенные с источниками, см. «История» в CLAUDE.md)
//   config    — переопределения поверх базы и батареи (глубокое слияние), например
//               { powderStore: { start: 60 }, water: { waves: [...] }, weather: { fog: 0.6 }, ammo: { heavy: 6 } }
//               Вместимость и подвоз пороха, точность, пушки поддержки и прочность крепости — из мастерской
//               (UPGRADES в js/profile.js), уровень задаёт только стартовый запас пороха (он может превышать вместимость:
//               подвоз идёт, только когда запас ниже вместимости).
//               powderStore.resupply: false — подвоза нет весь бой (прокачка «Подвоз» не действует)
//               ammo — покупные ядра, выданные на этот бой сверх купленных игроком
//   fleet     — эскадра: [{ t, type, stopX, x0?, name?, flag?, battleFlag?, speedMul?, hpMul?, leaveAt? }] — когда (с), какой
//               корабль, где встаёт на якорь; x0 — где корабль появляется, м (по умолчанию за правым краем, width + 6);
//               name — историческое имя, flag — 'uk' (по умолчанию) или 'france';
//               battleFlag — флаг на мачте в бою, если он не тот, что в брифинге ('usa' — Virago под чужим флагом);
//               leaveAt — на какой секунде боя корабль уходит: ушёл живым — бой проигран
//   win       — условие победы: 'sinkAll' (потопить всех) или { type: 'survive', time: с, message? } —
//               продержаться столько секунд (потопить всех — тоже победа); message — текст победы вместо «Батарея выстояла…»
//   stars     — { fortress: доля целой кладки для 2-й звезды, powder: мешков пороха не больше для 3-й,
//               allies: true — вторая звезда за то, что все свои корабли на плаву (вместо fortress) }
//   tutorial  — необязательно: подсказки по ходу боя [{ text, focus?, when?, done?, after? }] (формат — в js/tutorial.js);
//               показываются, пока бой не выигран и подсказки включены в настройках

// Батареи Петропавловского порта (по статье «Петропавловская оборона»).
// config — рельеф и кладка батареи; map — точка на схеме карты кампании (viewBox 600×400),
// side — с какой стороны от точки подпись (по умолчанию: левее середины схемы — слева).
// config.scene = 'harbour' — бой у ковша: shore.profile — рельеф, allies — свои корабли (формат — в BASE_CFG.allies, js/config.js).
const Batteries = {
  signal: {
    name: 'Батарея № 1 «Сигнальная»',
    place: 'скала на Сигнальном мысу, у входа во внутренний рейд',
    commander: 'лейтенант Пётр Фёдорович Гаврилов',
    guns: '3 пушки 36-фунтовые и 2 двухпудовые бомбические',
    map: { x: 290, y: 258, side: 'left' },
    config: {
      shore: { topY: 6.5, edgeX: 10.5, slopeEndX: 12.6, kind: 'rock' },
      fortress: { wallCols: 6, wallRows: 8, towerRows: 5 },
      fortGuns: { count: 2 },
    },
  },
  koshka: {
    name: 'Батарея № 2 «Кошечная»',
    place: 'низкая песчаная коса Кошка, перед портовым ковшом',
    commander: 'лейтенант князь Дмитрий Петрович Максутов',
    guns: '10 пушек 36-фунтовых и одна 24-фунтовая',
    map: { x: 344, y: 207 },
    config: {
      shore: { topY: 3.5, edgeX: 11, slopeEndX: 16.5, kind: 'sand' },
      fortress: { wallCols: 8, wallRows: 9, towerRows: 6 },
      fortGuns: { count: 2 },
    },
  },
  isthmus: {
    name: 'Батарея № 3 «Перешеечная»',
    place: 'перешеек между Сигнальной и Никольской сопками',
    commander: 'лейтенант князь Александр Петрович Максутов',
    guns: '5 пушек 24-фунтовых',
    map: { x: 257, y: 196, side: 'left' },
    config: {
      // Бруствер был низким — кладка ниже и без башни
      shore: { topY: 4.6, edgeX: 10.5, slopeEndX: 14, kind: 'grass' },
      fortress: { wallCols: 7, wallRows: 6, towerRows: 0 },
      fortGuns: { count: 1 },
    },
  },
  cemetery: {
    name: 'Батарея № 4 «Кладбищенская»',
    place: 'обрыв Красного Яра, южнее Кошки',
    commander: 'мичман Василий Иванович Попов',
    guns: '3 пушки 24-фунтовые',
    map: { x: 509, y: 306, side: 'left' },
    config: {
      shore: { topY: 8, edgeX: 10.5, slopeEndX: 12, kind: 'cliff' },
      fortress: { wallCols: 6, wallRows: 8, towerRows: 4 },
      fortGuns: { count: 1 },
    },
  },
  nikolsk: {
    name: 'Батарея № 7',
    place: 'берег Авачинской губы у северной оконечности Никольской сопки',
    commander: 'капитан-лейтенант Василий Коралов',
    guns: '5 пушек 24-фунтовых',
    map: { x: 229, y: 108, side: 'left' },
    config: {
      shore: { topY: 5, edgeX: 10.5, slopeEndX: 13.5, kind: 'grass' },
      fortress: { wallCols: 7, wallRows: 7, towerRows: 3 },
      fortGuns: { count: 1 },
    },
  },
  // Бой у ковша: не батарея, а стоянка «Авроры» и «Двины» за косой Кошка. Сопка посередине закрывает
  // корабли от рейда — бьют навесом. Пушка игрока — на «Авроре», пушки поддержки — на «Авроре» и «Двине».
  aurora: {
    name: '«Аврора» и «Двина»',
    place: 'портовый ковш за косой Кошка, за Никольской сопкой',
    commander: '—', // командир в августе 1854 г. по источникам не сверен (Изыльметьев или Тироль)
    guns: 'орудие на палубе «Авроры»',
    map: { x: 330, y: 172, side: 'right' },
    config: {
      scene: 'harbour',
      shore: { kind: 'grass', profile: [[-3, 3.5], [-1, -5], [13, -5], [16, 3], [18.5, 7], [20.5, 8.5], [22.5, 7.5], [25, 3], [28, -5], [90, -5]] },
      fortGuns: { count: 2 },
      allies: [
        { type: 'aurora', x: 9.5, name: 'Аврора', flag: 'andrew', key: true, player: true, support: true, lostMessage: '«Аврора» потоплена' },
        { type: 'dvina', x: 3, name: 'Двина', flag: 'andrew', support: true, hpMul: 1.3 }, // 780 HP: с 600 «Двина» тонула и при полной прокачке (2 из 4 прогонов)
      ],
    },
  },
};

const Levels = {
  list: [],

  // Главы: название и сколько звёзд всего нужно, чтобы открыть первый бой главы
  chapters: {
    1: { title: 'Подготовка', stars: 0 },
    2: { title: 'Подход эскадры', stars: 2 },
    3: { title: 'Первый штурм', stars: 4 },
    4: { title: 'Второй штурм', stars: 10 },
  },

  // Эпилог — после победы в последнем бою (ru.wikipedia, «Петропавловская оборона»)
  epilogue: {
    title: 'Эпилог',
    paragraphs: [
      '26 августа (7 сентября) 1854 года эскадра снялась с якорей. На выходе из Авачинской губы она перехватила ' +
      'шхуну «Анадырь» и судно Российско-Американской компании «Ситха»: шхуну сожгли, «Ситху» увели как приз. ' +
      'На следующий день корабли окончательно покинули губу.',
      'Рапорт о победе офицеры доверили отвезти в Петербург лейтенанту Дмитрию Петровичу Максутову — строителю ' +
      'Кошечной батареи и брату погибшего командира «Смертельной». Через Охотск и Якутск он добирался больше двух месяцев, ' +
      'по пути провалился под лёд на реке Мае и чудом спасся. Николай I тут же произвёл его в капитан-лейтенанты, ' +
      'Завойко получил орден Святого Георгия III степени. Весть о победе обошла газеты; в Европе она вызвала шок, ' +
      'а действия Прайса подвергли жёсткой критике. Историк Евгений Тарле позже назвал её «лучом света» в той войне.',
      'Удержать столь далёкий порт было всё же невозможно. В начале 1855 года курьер есаул Мартынов за три месяца ' +
      'привёз на собачьих упряжках приказ оставить Петропавловск. Дома разобрали, пушки, порох и скарб погрузили ' +
      'на корабли, а во льду бухты пропилили проход для кораблей. Когда в мае пришла новая эскадра союзников — четырнадцать ' +
      'вымпелов, — она нашла пустой берег и сожгла то, что от города осталось.',
      'Эскадра Завойко — «Аврора», корвет «Оливуца», транспорты «Двина», «Байкал», «Иртыш» и бот — встретила врага ' +
      'в заливе Де-Кастри и под прикрытием тумана ушла Татарским проливом. Союзники не знали, что Сахалин — остров, а устье ' +
      'Амура доступно океанским кораблям: это открыл Геннадий Невельской. На Амуре у поста Николаевского солдаты, ' +
      'матросы, казаки и жители Петропавловска за два с половиной месяца построили новый порт — Николаевск.',
    ],
  },

  add(def) {
    for (const k of ['id', 'n', 'chapter', 'title', 'fleet', 'battery']) {
      if (def[k] === undefined) throw new Error(`Уровень ${def.id || '?'}: нет поля ${k}`);
    }
    if (this.get(def.id)) throw new Error(`Уровень ${def.id} добавлен дважды`);
    if (!Batteries[def.battery]) throw new Error(`Уровень ${def.id}: неизвестная батарея ${def.battery}`);
    const BC = Batteries[def.battery].config;
    if (BC.scene === 'harbour') {
      if (!(BC.allies || []).some(a => a.key)) throw new Error(`Место ${def.battery}: нет своего корабля с key`);
      if (!(BC.allies || []).some(a => a.player)) throw new Error(`Место ${def.battery}: нет своего корабля с player`);
      for (const a of BC.allies) {
        if (!BASE_CFG.ships[a.type] || typeof BASE_CFG.ships[a.type] !== 'object') throw new Error(`Место ${def.battery}: неизвестный корабль ${a.type}`);
      }
    }
    if (!this.chapters[def.chapter]) throw new Error(`Уровень ${def.id}: нет главы ${def.chapter}`);
    for (const e of def.fleet) {
      const T = BASE_CFG.ships[e.type];
      if (!T || typeof T !== 'object') throw new Error(`Уровень ${def.id}: неизвестный корабль ${e.type}`);
      if (e.x0 !== undefined && !(typeof e.x0 === 'number' && isFinite(e.x0))) throw new Error(`Уровень ${def.id}: x0 — не число`);
    }
    let win = def.win || 'sinkAll';
    if (typeof win === 'string') win = { type: win };
    if (!['sinkAll', 'survive'].includes(win.type)) throw new Error(`Уровень ${def.id}: неизвестное условие победы ${win.type}`);
    if (win.type === 'survive' && !(win.time > 0)) throw new Error(`Уровень ${def.id}: у боя на удержание нет time`);
    def = { config: {}, ...def, win, stars: { fortress: 0.75, powder: Infinity, ...def.stars } };
    this.list.push(def);
    this.list.sort((a, b) => a.n - b.n);
  },

  get(id) { return this.list.find(l => l.id === id) || null; },
  next(level) { return this.list.find(l => l.n === level.n + 1) || null; },
  prev(level) { return this.list.find(l => l.n === level.n - 1) || null; },
  last() { return this.list[this.list.length - 1] || null; },
  batteryOf(level) { return Batteries[level.battery]; },
  // Первый бой главы — к нему привязан порог звёзд
  isChapterStart(level) { const p = this.prev(level); return !p || p.chapter !== level.chapter; },

  // Итоговая конфигурация боя: копия базы + батарея + переопределения уровня + модификаторы профиля
  // (улучшения из мастерской, купленные ядра).
  // fortGuns.count у батареи — число мест под пушки поддержки; сколько их стоит — решает прокачка.
  // BASE_CFG не меняется; бой работает только с собранной копией.
  buildConfig(level, profile) {
    const cfg = structuredClone(BASE_CFG);
    deepMerge(cfg, Batteries[level.battery].config);
    deepMerge(cfg, level.config);
    cfg.fleet = level.fleet.map(e => ({ ...e })).sort((a, b) => a.t - b.t);
    cfg.win = { ...level.win };
    Profile.applyModifiers(cfg, profile);
    return cfg;
  },
};

// Слияние: объекты — рекурсивно, массивы и числа — заменой
function deepMerge(dst, src) {
  for (const [k, v] of Object.entries(src || {})) {
    if (v && typeof v === 'object' && !Array.isArray(v) && dst[k] && typeof dst[k] === 'object' && !Array.isArray(dst[k])) {
      deepMerge(dst[k], v);
    } else {
      dst[k] = structuredClone(v);
    }
  }
  return dst;
}
