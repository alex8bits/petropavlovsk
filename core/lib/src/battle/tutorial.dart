/// Обучение: подсказки по ходу боя — перенос `js/tutorial.js` 1:1.
///
/// Подсказки не останавливают бой и идут по одной: шаг появляется, когда выполнено `when`, и уходит,
/// когда выполнено `done` (но не раньше чем через [minTime] с) или вышло `after`. Функции шагов — в
/// `tutorial_fns.dart`, ищутся по id из данных уровня.
library;

import '../data/levels.dart';
import 'game.dart';
import 'tutorial_fns.dart';

/// Снимок боя в момент показа шага (`since` в JS).
typedef TutorialSnapshot = ({
  double angle,
  int powder,
  int shots,
  int hits,
  int sunk,
  String ballType,
  double time,
});

/// Подсказка для отрисовки (`current` в JS).
typedef TutorialHint = ({String text, String? focus, int n, int total, double fade});

class Tutorial {
  List<TutorialStep>? steps;
  int index = 0;
  bool shown = false;
  double t = 0;
  TutorialSnapshot? since;
  final double minTime = 1.5;

  /// В JS включение читает `Settings.data.hints` и `Profile.levelRecord(id).won`; здесь его решает вызывающий.
  void start(LevelDef level, {required bool enabled}) {
    steps = enabled && level.tutorial.isNotEmpty ? level.tutorial : null;
    index = 0;
    shown = false;
  }

  void stop() {
    steps = null;
  }

  /// Для `when`: корабль уже вышел на экран.
  static bool shipInView(Game g) =>
      g.ships.any((s) => s.alive && !s.ally && s.hull.position.x < g.cfg.world.width - 2);

  static TutorialSnapshot snapshot(Game g) {
    final c = g.cannon!;
    return (angle: c.angle, powder: c.powder, shots: g.shots, hits: g.hits, sunk: g.sunk, ballType: c.ballType, time: g.time);
  }

  void update(Game g, double dt) {
    final st = steps;
    if (st == null || index >= st.length || g.state != 'play') return;
    final step = st[index];
    if (!shown) {
      final when = step.when;
      if (when != null && !tutorialWhen(when.id)(g)) return;
      shown = true;
      t = 0;
      since = snapshot(g);
      g.events.sound('hint');
      return;
    }
    t += dt;
    if (t < minTime) return;
    final after = step.after;
    final timeUp = after != null && t >= after;
    final done = step.done;
    if (timeUp || (done != null && tutorialDone(done.id)(g, since!))) {
      index++;
      shown = false;
    }
  }

  /// Текущая подсказка для отрисовки или `null`.
  TutorialHint? current(Game g) {
    final st = steps;
    if (st == null || !shown || g.state != 'play') return null;
    final step = st[index];
    final fn = step.textFn;
    return (
      text: fn != null ? tutorialText(fn.id)(g) : (step.text ?? ''),
      focus: step.focus,
      n: index + 1,
      total: st.length,
      fade: t / 0.3 < 1 ? t / 0.3 : 1.0,
    );
  }
}
