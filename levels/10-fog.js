// Бой 10 — туман и волнение у Красного Яра.
Levels.add({
  id: 'fog-krasny-yar',
  n: 10,
  chapter: 4,
  battery: 'cemetery',
  title: 'Туман над губой',
  date: '24 августа (5 сентября) 1854 года',
  history: [
    'Отвлекающий отряд — Pique, Eurydice и Obligado — обстреливал и Кладбищенскую батарею. Её пушки, заклёпанные ' +
    'и испорченные в первый штурм, мастера исправили, и они снова отвечали с обрыва Красного Яра.',
  ],
  briefing: 'Над водой туман: дальние корабли видно плохо. Волна раскачивает их сильнее — ' +
    'ловите момент, когда корабль на гребне.',

  config: {
    powderStore: { start: 55 },
    weather: { fog: 0.8 },
    water: { waves: [[0.45, 11, 1.8], [0.2, 5.3, -1.3], [0.08, 2.1, 2.5]] },
  },

  fleet: [
    { t: 1,  type: 'sloop',   stopX: 33, name: 'Obligado', flag: 'france' },
    { t: 14, type: 'frigate', stopX: 30, name: 'Pique' },
    { t: 34, type: 'sloop',   stopX: 36, name: 'Eurydice', flag: 'france', hpMul: 1.3 },
  ],

  tutorial: [
    { when: Tutorial.shipInView, text: 'Туман скрывает дальние корабли, а волна сильнее их раскачивает. Бейте тех, что подошли ближе.', after: 9 },
  ],

  win: 'sinkAll',
  // Бот без прокачки тратит медиану 93 мешка (3 прогона, 2026-11-11, с сопротивлением воздуха) × 1,15
  stars: { fortress: 0.75, powder: 105 },
});
