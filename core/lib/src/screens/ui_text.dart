// Тексты интерфейса экранов — перенос строк из js/screens.js буква в букву
// (кавычки «», тире —, «ё»). Строки с числами — функции-шаблоны.

import '../text/format.dart';

abstract final class UiText {
  // ---------- Меню ----------
  static const gameTitle = 'Петропавловск';
  static const gameYear = '1854';
  static const menuSub = 'Оборона порта';
  static const menuContinue = 'Продолжить';
  static const menuNewCampaign = 'Новая кампания';
  static const menuSettings = 'Настройки';

  /// «Звёзд: N из M» (+ « · кампания пройдена»).
  static String menuNote(int got, int all, bool done) =>
      'Звёзд: $got из $all${done ? ' · кампания пройдена' : ''}';

  // ---------- Подтверждение ----------
  static const confirmTitle = 'Начать заново?';
  static const confirmText = 'Звёзды и весь прогресс кампании будут стёрты.';
  static const confirmYes = 'Стереть и начать';
  static const confirmNo = 'Отмена';

  // ---------- Карта кампании ----------
  static const campaignTitle = 'Кампания';
  static const treasuryTitle = 'Казна';
  static const locked = 'закрыт';
  static const campaignWinNote =
      'Кампания пройдена: эскадра ушла из Авачинской губы. Бои можно переигрывать ради звёзд.';
  static const epilogue = 'Эпилог';
  static const workshop = 'Мастерская';
  static const toMenu = 'В меню';
  static const toMap = 'На карту';
  static const mapLabel = 'Карта Авачинской губы и батарей Петропавловского порта';

  static String starsOf(int got, int all) => '$got из $all';
  static String chapterTitle(int n, String title) => 'Глава $n · $title';
  static String gate(int missing) => 'нужно ещё $missing ★';
  static String nextBattle(int n, String title) => 'Бой $n: $title';

  /// Подпись боёв батареи на карте: «бои 1 · 2 · 4 · 9».
  static String battleNums(List<int> ns) => 'бои ${ns.join(' · ')}';

  // ---------- Брифинг ----------
  static const dtPlace = 'Место';
  static const dtBattery = 'Батарея';
  static const dtFleet = 'Эскадра';
  static const dtSupport = 'Поддержка';
  static const dtPowder = 'Порох';
  static const dtBalls = 'Ядра';
  static const dtRampart = 'Вал';
  static const dtWeather = 'Погода';
  static const spotWall = 'на стене';
  static const spotTower = 'на башне';
  static const toBattle = 'В бой';

  static String briefingSub(int chapter, int n, String date) =>
      'Глава $chapter · бой $n · $date';

  /// Дательный падеж своего корабля для строки «Поддержка»: «Авроре», «Двине», иначе «имя».
  static String aboardName(String name) => switch (name) {
        'Аврора' => '«Авроре»',
        'Двина' => '«Двине»',
        _ => '«$name»',
      };

  // ---------- Мастерская ----------
  static const workshopTitle = 'Мастерская';
  static const workshopBackSections = '← Разделы';
  static const maxedUpgrade = 'максимум';
  static const allBought = 'всё куплено';
  static const ammoSectionNote =
      'Чугунное — без счёта. Покупные — поштучно и тратятся; перезапуск боя возвращает выпущенные в нём';

  /// [stars] — `UPGRADE_STARS` (пороги звёзд по уровням); показываются с 3-го уровня.
  static String workshopIntro(List<int> stars) =>
      'Казну дают потопленные корабли и новые звёзды. Звёзды не тратятся: старшие уровни открываются '
      'по их числу (${[for (var i = 3; i < stars.length; i++) '$i-й — ${stars[i]} ★'].join(', ')}).';
  static String sectionFoot(bool ammo, int done, int max) =>
      '${ammo ? 'ядер' : 'уровней'}: $done из $max';
  static String canBuy(int n) => 'можно купить: $n';
  static String backToBattle(int n, String title) => 'К бою $n: $title';
  static String ammoName(String ballName) => '$ballName ядро';
  static String ammoHave(int n) => '$n шт. в запасе';
  static String ammoBuy(num price) => '+1 за ${rub(price)}';

  // ---------- Настройки ----------
  static const settingsTitle = 'Настройки';
  static const soundTitle = 'Звук';
  // В вебе дальше «M — включить или выключить в любой момент»; на телефоне клавиши нет (решение пользователя 2026-12-11).
  static const soundHint = 'Выстрелы, попадания и прибой';
  static const volumeTitle = 'Громкость';
  static const hintsTitle = 'Подсказки';
  static const hintsHint = 'Обучение по ходу боя, пока бой ещё не выигран';
  static const switchOn = 'вкл';
  static const switchOff = 'выкл';
  static const controlsTitle = 'Управление в бою';

  /// Клавиатура и мышь: (клавиши, действие).
  static const controlsKeyboard = <(String, String)>[
    ('↑ ↓ или колесо мыши', 'угол ствола'),
    ('← → или кнопки 1–5', 'заряд пороха, мешков'),
    ('Пробел или «Огонь!»', 'выстрел'),
    ('Q или кнопка ядра', 'сменить ядро (когда есть покупные)'),
    ('Esc', 'пауза'),
    ('M', 'звук вкл/выкл'),
  ];

  /// Касания: (жест или кнопка, действие).
  static const controlsTouch = <(String, String)>[
    ('Проведите пальцем вверх-вниз', 'угол ствола'),
    ('▲ ▼', 'угол точнее'),
    ('1–5', 'заряд пороха, мешков'),
    ('Кнопка ядра', 'сменить ядро (когда есть покупные)'),
    ('Огонь!', 'выстрел'),
    ('⏸ или «Назад»', 'пауза'),
  ];

  /// Те же подсказки одной строкой «жест — действие» (design п. 12).
  static const controlsTouchLines = <String>[
    'Проведите пальцем вверх-вниз — угол ствола',
    '▲ ▼ — угол точнее',
    '1–5 — заряд пороха, мешков',
    'Кнопка ядра — сменить ядро (когда есть покупные)',
    'Огонь! — выстрел',
    '⏸ или «Назад» — пауза',
  ];
  static const soundsTitle = 'Звуки';

  /// Авторы записей Freesound.
  static const credits =
      'Записи с Freesound: выстрел пушки — man (CC BY 4.0), удар о дерево — Srehpog (CC BY 3.0); '
      'qubodup, craigsmith и Kinoton — CC0. Остальное синтезировано.';
  static const done = 'Готово';

  // ---------- Пауза ----------
  static const pauseTitle = 'Пауза';
  static const pauseResume = 'Продолжить';
  static const pauseRestart = 'Начать бой заново';
  static const pauseSettings = 'Настройки';
  static const pauseQuit = 'Выйти на карту';
  // В вебе «Esc — продолжить»; на телефоне — системная «Назад».
  static const pauseNote = '«Назад» — продолжить';

  // ---------- Эпилог ----------
  static const epilogueSub = 'Петропавловский Порт · 1854–1855';

  // ---------- Итоги ----------
  static const resultWin = 'Победа';
  static const resultLose = 'Поражение';
  static const resultFinishedNote =
      'Кампания пройдена! Эскадра ушла из Авачинской губы, Петропавловск отстоял порт.';
  static const dtSunk = 'Потоплено';
  static const dtRouted = 'Отступило';
  static const dtShips = 'Корабли';
  static const dtFortress = 'Крепость';
  static const dtPowderSpent = 'Порох';
  static const dtAccuracy = 'Точность';
  static const dtTime = 'Время';
  static const dtTreasury = 'Казна';
  static const noShots = 'не стреляли';
  static const noNewStars = 'новых звёзд нет';
  static const starsAllAttempts = 'Звёзды за все попытки:';
  static const nextBattleButton = 'Следующий бой';
  static const again = 'Ещё раз';

  static String resultSub(String title, String message) => '$title · $message';
  static String chapterOpened(int n, String title) => 'Открыта глава $n · $title';
  static String chapterGate(int n, int missing) =>
      'Для главы $n нужно ещё $missing ★ — переиграйте бои ради звёзд.';

  static String sunkValue(int sunk, int total) => '$sunk из $total';
  static String routedValue(int n) => '$n — ушли разбитыми';
  static String alliesValue(int afloat, int total) => '$afloat из $total на плаву';
  static String integrityValue(int pct) => '$pct%';
  static String powderValue(int n) => '$n ${plural(n, 'мешок', 'мешка', 'мешков')}';
  static String accuracyValue(int pct, int hits, int shots) => '$pct% ($hits из $shots)';

  /// «+320 руб.» — крупная часть строки «Казна».
  static String rewardMain(num total) => '+${rub(total)}';
  static String rewardShips(num ships) => 'за корабли ${rub(ships)}';

  /// Склонение, как в JS, без «ё»: «новую звезду», «новые звезды», «новых звёзд».
  static String rewardNewStars(int n, num stars) =>
      'за $n ${plural(n, 'новую звезду', 'новые звезды', 'новых звёзд')} ${rub(stars)}';
  static String rewardDetail(String ships, String stars) => '($ships, $stars)';
  static String treasuryTotal(num treasury) => 'всего ${rub(treasury)}';
}
