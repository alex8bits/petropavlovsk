import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/battle/battle_screen.dart';
import 'package:petropavlovsk/battle/controls.dart';
import 'package:petropavlovsk/battle/hud.dart';
import 'package:petropavlovsk/battle/hud_state.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/launcher_screen.dart';

Future<AppController> debugController(GameData data, String id, BattleOptions o) async {
  final storage = MemoryStorage();
  final c = AppController(
    data: data,
    profile: Profile(data, storage)..load(),
    settings: Settings(storage)..load(),
  );
  await c.startDebugBattle(data.levels.get(id)!, o.profileMap(), hints: o.hints, showPerf: o.showPerf);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(Game, BattleOptions)> setup(WidgetTester tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final options = BattleOptions(
      data: data,
      profile: 'zero',
      hints: false,
      showPerf: false,
    );
    final game = Game(data, events: const NoEvents());
    game.start(
      data.levels.get('training')!,
      options.profileMap(),
      hints: false,
    );
    return (game, options);
  }

  testWidgets('HoldButton держит клавишу, пока нажат', (tester) async {
    final (game, _) = await setup(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: HoldButton(label: '▲', keyCode: 'ArrowUp', game: () => game),
        ),
      ),
    );
    final g = await tester.startGesture(tester.getCenter(find.text('▲')));
    expect(game.keys.contains('ArrowUp'), isTrue);
    await g.up();
    expect(game.keys.contains('ArrowUp'), isFalse);
  });

  testWidgets('AimDragLayer: протяжка вверх на 80 px = +10°', (tester) async {
    final (game, _) = await setup(tester);
    final c = game.cannon!;
    c.angle = 20;
    await tester.pumpWidget(MaterialApp(home: AimDragLayer(game: () => game)));
    final g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(0, -80));
    await g.up();
    expect(c.angle, closeTo(30, 1e-6));
  });

  testWidgets('кнопка пороха «3» и бой 844×390 без overflow', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final options = BattleOptions(
      data: data,
      profile: 'zero',
      hints: false,
      showPerf: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(
          controller: (await tester.runAsync(() => debugController(data, 'training', options)))!,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(BattleHud), findsOneWidget);
    await tester.tap(find.text('3'));
    await tester.pump();
    expect(find.text('Огонь!'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('BattleHud: порох 3 пишется в пушку', (tester) async {
    final (game, _) = await setup(tester);
    final hud = ValueNotifier(HudState.from(game));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BattleHud(game: () => game, hud: hud, onPause: () {}),
        ),
      ),
    );
    game.cannon!.powder = 1;
    await tester.tap(find.text('3'));
    expect(game.cannon!.powder, 3);
  });

  testWidgets('HoldButton: код снимается при удалении виджета', (tester) async {
    final (game, _) = await setup(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: HoldButton(label: '▲', keyCode: 'ArrowUp', game: () => game),
        ),
      ),
    );
    await tester.startGesture(tester.getCenter(find.text('▲')));
    expect(game.keys.contains('ArrowUp'), isTrue);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(game.keys.contains('ArrowUp'), isFalse);
  });

  testWidgets('HoldButton: два пальца, код снимается с последним', (
    tester,
  ) async {
    final (game, _) = await setup(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: HoldButton(label: '▲', keyCode: 'ArrowUp', game: () => game),
        ),
      ),
    );
    final c = tester.getCenter(find.text('▲'));
    final a = await tester.startGesture(c, pointer: 1);
    final b = await tester.startGesture(c + const Offset(5, 5), pointer: 2);
    await a.up();
    expect(game.keys.contains('ArrowUp'), isTrue);
    await b.up();
    expect(game.keys.contains('ArrowUp'), isFalse);
  });

  testWidgets('AimDragLayer: протяжка переживает пересборку родителя', (
    tester,
  ) async {
    final (game, _) = await setup(tester);
    final c = game.cannon!;
    c.angle = 20;
    Widget build(int n) => MaterialApp(
      home: Column(
        children: [
          Text('$n'),
          Expanded(child: AimDragLayer(game: () => game)),
        ],
      ),
    );
    await tester.pumpWidget(build(0));
    final g = await tester.startGesture(const Offset(400, 300));
    await g.moveBy(const Offset(0, -40));
    await tester.pumpWidget(build(1));
    await g.moveBy(const Offset(0, -40));
    await g.up();
    expect(c.angle, closeTo(30, 1e-6));
  });

  testWidgets('бой у ковша 844×390: правая колонка выше «Огонь!»', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final options = BattleOptions(
      data: data,
      profile: 'max',
      hints: false,
      showPerf: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BattleScreen(
          controller: (await tester.runAsync(() => debugController(data, 'aurora-defence', options)))!,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    final guns = tester.getRect(find.textContaining('Пушки поддержки'));
    final fire = tester.getRect(find.text('Огонь!'));
    expect(guns.bottom, lessThan(fire.top));
    await tester.pumpWidget(const SizedBox());
  });
}
