/// Функции шагов обучения из `levels/*.js`: таблица id → функция (id — как в `levels.json`,
/// `level/<id>/tutorial/<i>/<поле>`). Перенос буквальный; `when` — [TutorialWhen], `done` — [TutorialDone],
/// текст-функция — [TutorialText]. Полноту проверяет `test/battle/tutorial_test.dart`.
library;

import '../text/format.dart';
import 'game.dart';
import 'tutorial.dart';

typedef TutorialWhen = bool Function(Game g);
typedef TutorialDone = bool Function(Game g, TutorialSnapshot since);
typedef TutorialText = String Function(Game g);

bool _shipInView(Game g) => Tutorial.shipInView(g);

String _num(num x) => x == x.truncate() ? x.truncate().toString() : x.toString();

final Map<String, Function> tutorialFns = {
  'level/training/tutorial/0/done': (Game g, TutorialSnapshot s) => (g.cannon!.angle - s.angle).abs() >= 5,
  'level/training/tutorial/1/done': (Game g, TutorialSnapshot s) => g.cannon!.powder != s.powder,
  'level/training/tutorial/2/done': (Game g, TutorialSnapshot s) => g.shots > s.shots,
  'level/training/tutorial/3/done': (Game g, TutorialSnapshot s) => g.hits > s.hits || g.shots >= s.shots + 3,
  'level/training/tutorial/4/text': (Game g) =>
      'Каждый мешок заряда берётся со склада, подвоз — мешок за ${fmtNum(g.cfg.powderStore.resupplyEvery)} с '
      '(полоска справа от счётчика). Не хватает пороха на заряд — пушка молчит.',
  'level/training/tutorial/5/text': (Game g) =>
      'Третья звезда — за экономию: не больше ${_num(g.level!.stars.powder ?? double.infinity)} мешков на весь бой. '
      'Ближним щитам хватает малого заряда.',
  'level/training/tutorial/6/when': (Game g) => g.sunk > 0,
  'level/steamer/tutorial/0/when': _shipInView,
  'level/steamer/tutorial/3/text': (Game g) =>
      'Пушку разбило: расчёт чинит её ${fmtNum(g.cfg.playerCannon.repairTime)} с. '
      'Пушки врага тоже чинят — попадание по ним даёт передышку.',
  'level/steamer/tutorial/3/when': (Game g) => g.cannon!.repair > 0,
  'level/steamer/tutorial/3/done': (Game g, TutorialSnapshot s) => g.cannon!.repair <= 0,
  'level/squadron-enters/tutorial/0/when': _shipInView,
  'level/squadron-enters/tutorial/1/text': (Game g) => g.fortGuns.isNotEmpty
      ? 'Пушки поддержки на крепости стреляют сами — по ближнему кораблю в пределах дальности. Враг может их разбить.'
      : 'Пушек поддержки у вас нет: их ставят в мастерской за казну, которую дают потопленные корабли.',
  'level/squadron-enters/tutorial/2/when': (Game g) => g.ships.any((s) => s.routed && s.alive),
  'level/signal-holds/tutorial/0/when': _shipInView,
  'level/krasny-yar/tutorial/0/when': (Game g) => g.ballTypes().length > 1,
  'level/krasny-yar/tutorial/0/done': (Game g, TutorialSnapshot s) => g.cannon!.ballType != s.ballType,
  'level/krasny-yar/tutorial/1/when': _shipInView,
  'level/aurora-defence/tutorial/0/when': _shipInView,
  'level/aurora-defence/tutorial/0/done': (Game g, TutorialSnapshot s) => g.shots > s.shots,
  'level/aurora-defence/tutorial/1/done': (Game g, TutorialSnapshot s) => false,
  'level/second-feint/tutorial/0/when': (Game g) => g.ammoLeft('hot') > 0,
  'level/second-feint/tutorial/0/done': (Game g, TutorialSnapshot s) => g.cannon!.ballType == 'hot',
  'level/fog-krasny-yar/tutorial/0/when': _shipInView,
};

TutorialWhen tutorialWhen(String id) => _fn<TutorialWhen>(id);
TutorialDone tutorialDone(String id) => _fn<TutorialDone>(id);
TutorialText tutorialText(String id) => _fn<TutorialText>(id);

T _fn<T>(String id) {
  final f = tutorialFns[id];
  if (f is! T) throw StateError('Нет функции шага обучения «$id» (или не та сигнатура)');
  return f as T;
}
