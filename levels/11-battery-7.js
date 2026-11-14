// Бой 11 — плотный огонь по крепости: главные силы второго штурма.
Levels.add({
  id: 'battery-7',
  n: 11,
  chapter: 4,
  battery: 'nikolsk',
  title: 'У Никольской сопки',
  date: '24 августа (5 сентября) 1854 года',
  history: 'Главный удар второго штурма — President, Forte и Virago — пришёлся на батареи № 3 и 7. ' +
    'Батарею № 7 капитан-лейтенанта Коралова подавили, у неё высадились около 700 человек.',
  briefing: 'Фрегаты стреляют чаще обычного. Не затягивайте бой: ' +
    'чем дольше корабли целы, тем меньше остаётся от батареи.',

  config: {
    powderStore: { start: 80 },
    ships: {
      frigate: { fireDelay: [3.9, 5.3] },
      sloop: { fireDelay: [3.7, 5.1] },
    },
  },

  fleet: [
    { t: 1,  type: 'steamer', stopX: 31, name: 'Virago', battleFlag: 'usa' },
    { t: 8,  type: 'frigate', stopX: 27, name: 'President', hpMul: 1.2 },
    { t: 32, type: 'frigate', stopX: 34, name: 'Forte', flag: 'france', hpMul: 1.2 },
  ],

  win: 'sinkAll',
  stars: { fortress: 0.75, powder: 115 },
});
