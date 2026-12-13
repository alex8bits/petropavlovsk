import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/camera.dart';
import 'package:petropavlovsk/battle/hint_targets.dart';
import 'package:petropavlovsk/battle/hud.dart';
import 'package:petropavlovsk/battle/hud_state.dart';
import 'package:petropavlovsk/data/asset_data.dart';

import 'support/snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Game> battle(
    WidgetTester tester,
    String focus, {
    String level = 'training',
  }) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final g = Game(data, seed: 1, effects: false);
    g.start(data.levels.get(level)!, freshProfileMap(), hints: true);
    g.paused = true;
    final t = g.tutorial!;
    t.index = t.steps!.indexWhere((s) => s.focus == focus);
    expect(t.index, isNonNegative);
    t.shown = true;
    t.t = 1;
    return g;
  }

  Future<HintPainter> pumpHud(
    WidgetTester tester,
    Game g,
    ValueNotifier<HudState> hud, {
    bool withHud = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);
    final targets = HintTargets();
    final repaint = ValueNotifier(0);
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            if (withHud)
              Positioned.fill(
                child: BattleHud(
                  game: () => g,
                  hud: hud,
                  onPause: () {},
                  targets: targets,
                ),
              ),
            Positioned.fill(
              child: HintHighlight(
                game: () => g,
                hud: hud,
                targets: targets,
                repaint: repaint,
              ),
            ),
          ],
        ),
      ),
    );
    final cp = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is HintPainter,
      ),
    );
    return cp.painter! as HintPainter;
  }

  testWidgets('HudState несёт focus и fade (шаг 0,05)', (tester) async {
    final g = await battle(tester, 'powder');
    g.tutorial!.t = 0.1;
    final h = HudState.from(g);
    expect(h.hintFocus, 'powder');
    expect(h.hintFade, closeTo(0.35, 1e-9));
    g.tutorial!.t = 1;
    expect(HudState.from(g).hintFade, 1);
    expect(HudState.from(g), isNot(h));
  });

  for (final focus in ['powder', 'fire', 'angle', 'store', 'status']) {
    testWidgets('обводка $focus окружает элемент', (tester) async {
      final g = await battle(
        tester,
        focus,
        level: focus == 'angle' ? 'aurora-defence' : 'training',
      );
      final hud = ValueNotifier(HudState.from(g));
      final painter = await pumpHud(tester, g, hud);
      final shape = painter.shapeFor(const Size(844, 390))!;
      final probe = switch (focus) {
        'powder' => find.text('3'),
        'fire' => find.text('Огонь!'),
        'angle' => find.textContaining('Угол'),
        'store' => find.textContaining('Склад'),
        _ => find.textContaining('Потоплено'),
      };
      final r = tester.getRect(probe.first);
      expect(shape.rect!.overlaps(r), isTrue);
      expect(shape.rect!.contains(r.center), isTrue);
    });
  }

  testWidgets('cannon: круг у пушки через камеру', (tester) async {
    final g = await battle(tester, 'cannon');
    final hud = ValueNotifier(HudState.from(g));
    final painter = await pumpHud(tester, g, hud);
    const size = Size(844, 390);
    final cam = BattleCamera.forGame(size, g.cfg);
    final c = g.cannon!;
    final shape = painter.shapeFor(size)!;
    expect(shape.center, cam.p(c.pivot.x + 0.4, c.pivot.y + 0.3));
    expect(shape.r, closeTo(2.2 * cam.scale, 1e-9));
  });

  testWidgets('нет элемента на экране — ничего не рисуем', (tester) async {
    final g = await battle(tester, 'fire');
    final hud = ValueNotifier(HudState.from(g));
    // панели нет в дереве — ключ без элемента
    final painter = await pumpHud(tester, g, hud, withHud: false);
    expect(painter.shapeFor(const Size(844, 390)), isNull);
  });

  // Снимок панели с подсветкой (без сцены): `--dart-define=SNAPSHOTS=true --dart-define=SNAPSHOT_DIR=...`.
  for (final focus in ['powder', 'fire']) {
    testWidgets('снимок подсветки $focus', (tester) async {
      await loadSnapshotAssets(tester);
      final g = await battle(tester, focus);
      final hud = ValueNotifier(HudState.from(g));
      final targets = HintTargets();
      await snapshotScreen(
        tester,
        Stack(
          children: [
            Positioned.fill(
              child: BattleHud(
                game: () => g,
                hud: hud,
                onPause: () {},
                targets: targets,
              ),
            ),
            Positioned.fill(
              child: HintHighlight(
                game: () => g,
                hud: hud,
                targets: targets,
                repaint: ValueNotifier(0),
              ),
            ),
          ],
        ),
        'hint_$focus.png',
      );
    }, skip: !snapshotsEnabled);
  }
}
