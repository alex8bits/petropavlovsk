import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/app_shell.dart';
import 'package:petropavlovsk/data/asset_data.dart';

AppController makeController(GameData data, {Map<String, Object?>? profile}) {
  final storage = MemoryStorage();
  final p = Profile(data, storage)..load();
  if (profile != null) p.data = {...p.data, ...profile};
  return AppController(data: data, profile: p, settings: Settings(storage)..load());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AppShell: training строится, пауза и продолжение', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final c = makeController(data);
    await tester.pumpWidget(MaterialApp(home: AppShell(c)));
    expect(find.text('НОВАЯ КАМПАНИЯ'), findsOneWidget);
    c.newCampaign();
    await tester.runAsync(() => c.start('training'));
    await tester.pump();
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('⏸'), findsOneWidget);
    await tester.tap(find.text('⏸'));
    await tester.pump();
    expect(c.screen, AppScreen.pause);
    expect(find.text('Пауза'), findsOneWidget);
    await tester.tap(find.text('ПРОДОЛЖИТЬ'));
    await tester.pump();
    expect(c.screen, AppScreen.battle);
    expect(c.game!.paused, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('AppShell: бот выигрывает training, итоги и «Ещё раз»', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final bot = Bot(data);
    final c = makeController(data);
    await tester.pumpWidget(MaterialApp(
      home: AppShell(c, beforeStep: (g) {
        if (g.state == 'play') bot.aim(g);
      }),
    ));
    c.newCampaign();
    await tester.runAsync(() => c.start('training'));
    await tester.pump();
    final first = c.game!;
    var i = 0;
    while (c.screen != AppScreen.results && i < 3000) {
      await tester.pump(const Duration(milliseconds: 100));
      i++;
    }
    expect(c.screen, AppScreen.results);
    expect(first.state, 'win');
    expect(c.profile.levelRecord('training')['won'], isTrue);
    expect(find.text('Победа'), findsWidgets);
    expect(find.text('ЕЩЁ РАЗ'), findsOneWidget);

    await tester.tap(find.text('ЕЩЁ РАЗ'));
    // заготовки под размер окна теста (земля — в изоляте) могут ещё считаться
    for (var k = 0; k < 200 && c.screen != AppScreen.battle; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pump();
    expect(find.text('ЕЩЁ РАЗ'), findsNothing);
    expect(c.screen, AppScreen.battle);
    expect(c.game, isNot(same(first)));
    expect(c.game!.state, 'play');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('AppShell: сворачивание ставит бой на паузу', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final c = makeController(data);
    await tester.pumpWidget(MaterialApp(home: AppShell(c)));
    c.newCampaign();
    await tester.runAsync(() => c.start('training'));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final g = c.game!;
    expect(g.time, greaterThan(0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(g.paused, isTrue);
    expect(c.screen, AppScreen.pause);
    expect(find.text('Пауза'), findsOneWidget);
    final t0 = g.time;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(g.time, t0);
    await tester.pumpWidget(const SizedBox());
  });
}
