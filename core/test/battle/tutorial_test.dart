import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

void main() {
  final data = loadGameData();
  LevelDef lvl(String id) => data.levels.get(id)!;

  Game started(String id, {bool hints = true, GameEvents events = const NoEvents()}) {
    final g = Game(data, seed: 1, effects: false, events: events);
    g.start(lvl(id), freshProfileMap(), hints: hints);
    g.paused = true;
    return g;
  }

  /// Шагает [sec] секунд боя.
  void run(Game g, double sec) {
    final dt = g.cfg.world.step;
    for (var i = 0; i < (sec / dt).round(); i++) {
      g.step(dt);
    }
  }

  test('у каждой функции шага есть реализация, лишних нет', () {
    final used = <String>{};
    for (final level in data.levels.list) {
      for (final s in level.tutorial) {
        final w = s.when, d = s.done, tf = s.textFn;
        if (w != null) {
          used.add(w.id);
          expect(tutorialFns[w.id], isA<TutorialWhen>(), reason: w.id);
        }
        if (d != null) {
          used.add(d.id);
          expect(tutorialFns[d.id], isA<TutorialDone>(), reason: d.id);
        }
        if (tf != null) {
          used.add(tf.id);
          expect(tutorialFns[tf.id], isA<TutorialText>(), reason: tf.id);
        }
      }
    }
    expect(tutorialFns.keys.toSet(), used);
  });

  test('бой 1: шаги идут по очереди, hint звучит на каждом', () {
    final ev = RecordingEvents();
    final g = started('training', events: ev);
    final tu = g.tutorial!;
    final c = g.cannon!;
    expect(tu.steps!.length, 7);
    final seen = <int>[];
    void note() {
      if (tu.shown && (seen.isEmpty || seen.last != tu.index)) seen.add(tu.index);
    }

    void until(bool Function() ok, {double max = 30}) {
      final dt = g.cfg.world.step;
      for (var i = 0; i < max / dt && !ok(); i++) {
        g.step(dt);
        note();
      }
    }

    // шаг 0: показан, ждёт поворота на 5°
    until(() => tu.shown);
    expect(tu.index, 0);
    run(g, 2);
    expect(tu.index, 0);
    c.angle += 6;
    until(() => tu.index == 1);
    expect(tu.index, 1);
    // шаг 1: порох
    until(() => tu.shown);
    run(g, 2);
    expect(tu.index, 1);
    c.powder += 1;
    until(() => tu.index == 2);
    // шаг 2: выстрел
    until(() => tu.shown);
    run(g, 2);
    expect(tu.index, 2);
    g.playerFire();
    until(() => tu.index == 3);
    // шаг 3: after 20
    until(() => tu.shown);
    final t3 = tu.t;
    until(() => tu.index == 4, max: 25);
    expect(tu.index, 4);
    expect(t3, lessThan(1));
    // шаги 4–5 — по after 9
    until(() => tu.shown);
    expect(tu.current(g)!.text, contains(fmtNum(g.cfg.powderStore.resupplyEvery)));
    until(() => tu.index == 5, max: 12);
    until(() => tu.shown);
    expect(tu.current(g)!.text, contains('${g.level!.stars.powder!.toInt()} мешков'));
    until(() => tu.index == 6, max: 12);
    // шаг 6: when sunk > 0
    run(g, 3);
    expect(tu.shown, isFalse);
    g.killShip(g.ships.first);
    until(() => tu.shown);
    expect(tu.index, 6);
    until(() => tu.index == 7, max: 10);
    expect(tu.index, 7);
    expect(seen, [0, 1, 2, 3, 4, 5, 6]);
    expect(ev.log.where((e) => e.name == 'hint').length, 7);
  });

  test('шаг показывает current: номер, фокус, нарастание', () {
    final g = started('training');
    final tu = g.tutorial!;
    final dt = g.cfg.world.step;
    for (var i = 0; i < 5 && !tu.shown; i++) {
      g.step(dt);
    }
    g.step(dt);
    final h = tu.current(g)!;
    expect((h.n, h.total, h.focus), (1, 7, 'cannon'));
    expect(h.fade, inInclusiveRange(0, 1));
  });

  test('hints: false — подсказок нет', () {
    final g = started('training', hints: false);
    run(g, 20);
    expect(g.tutorial!.steps, isNull);
    expect(g.tutorial!.current(g), isNull);
  });

  test('после конца боя current() — null', () {
    final g = started('training');
    final tu = g.tutorial!;
    final dt = g.cfg.world.step;
    for (var i = 0; i < 600 && !tu.shown; i++) {
      g.step(dt);
    }
    expect(tu.current(g), isNotNull);
    g.state = 'win';
    expect(tu.current(g), isNull);
  });
}
