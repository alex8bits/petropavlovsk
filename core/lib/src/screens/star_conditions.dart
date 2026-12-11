// Условия звёзд для брифинга и итогов: перенос `starConditions` из js/screens.js.

import '../data/levels.dart';
import '../text/format.dart';

/// Три строки: победа, крепость (или свои корабли), порох.
List<String> starConditions(LevelDef l) {
  final s = l.stars;
  final w = l.win;
  final first = w.type == 'survive'
      ? 'Победа: продержаться ${fmtTime(w.time!)} до отхода эскадры'
      : l.fleet.every((e) => e.type == 'target')
          ? 'Победа: потопить все щиты'
          : 'Победа: потопить все корабли или заставить отступить';
  final p = s.powder;
  return [
    first,
    s.allies == true
        ? 'Все свои корабли на плаву'
        : 'Крепость цела больше чем на ${jsRound(s.fortress * 100)}%',
    p != null && p.isFinite
        ? 'Потратить не больше ${jsNum(p)} ${plural(p.toInt(), 'мешка', 'мешков', 'мешков')} пороха'
        : 'Без ограничения пороха',
  ];
}
