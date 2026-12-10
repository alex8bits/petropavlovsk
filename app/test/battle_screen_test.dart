import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/battle/battle_screen.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/launcher_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BattleScreen: training строится и идёт без ошибок', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final options = BattleOptions(data: data, profile: 'zero', hints: false, showPerf: true);
    await tester.pumpWidget(MaterialApp(
      home: BattleScreen(level: data.levels.get('training')!, options: options),
    ));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('⏸'), findsOneWidget);
    await tester.tap(find.text('⏸'));
    await tester.pump();
    expect(find.text('Пауза'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('BattleScreen: бот выигрывает training, итоги и «Ещё раз»', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final bot = Bot(data);
    final key = GlobalKey<BattleScreenState>();
    final options = BattleOptions(data: data, profile: 'max', hints: false, showPerf: false);
    await tester.pumpWidget(MaterialApp(
      home: BattleScreen(
        key: key,
        level: data.levels.get('training')!,
        options: options,
        beforeStep: (g) {
          if (g.state == 'play') bot.aim(g);
        },
      ),
    ));
    final sw = Stopwatch()..start();
    var i = 0;
    while (find.text('Ещё раз').evaluate().isEmpty && i < 3000) {
      await tester.pump(const Duration(milliseconds: 100));
      i++;
    }
    final gameTime = key.currentState!.currentGame.time;
    // ignore: avoid_print
    print('training под ботом: итерации $i, время боя ${gameTime.toStringAsFixed(1)} с, реально ${sw.elapsedMilliseconds} мс');
    expect(find.textContaining('Потоплено '), findsWidgets);
    expect(find.text('Победа'), findsWidgets);
    expect(key.currentState!.currentGame.state, 'win');
    expect(find.textContaining('★'), findsOneWidget);
    expect(find.text('Ещё раз'), findsOneWidget);

    await tester.tap(find.text('Ещё раз'));
    await tester.pump();
    expect(find.text('Ещё раз'), findsNothing);
    expect(key.currentState!.currentGame.state, 'play');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('BattleScreen: сворачивание ставит бой на паузу', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final key = GlobalKey<BattleScreenState>();
    final options = BattleOptions(data: data, profile: 'zero', hints: false, showPerf: false);
    await tester.pumpWidget(MaterialApp(
      home: BattleScreen(key: key, level: data.levels.get('training')!, options: options),
    ));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final g = key.currentState!.currentGame;
    expect(g.time, greaterThan(0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(g.paused, isTrue);
    expect(find.text('Пауза'), findsOneWidget);
    final t0 = g.time;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(g.time, t0);
    await tester.pumpWidget(const SizedBox());
  });
}
