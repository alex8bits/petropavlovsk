import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/app_shell.dart';
import 'package:petropavlovsk/data/asset_data.dart';

/// Нажатие на кнопку: прокрутка до неё (панели экранов прокручиваются на 844×390), затем касание.
Future<void> tapButton(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

/// Бот с порядком ядер как у `Bot.campaign` (бомбы, калёное, тяжёлое): базовый бот берёт только чугунное.
class _ShellBot extends Bot {
  _ShellBot(super.data);

  @override
  String pickBall(Game g) {
    for (final t in const ['bomb', 'hot', 'heavy']) {
      if (g.ammoLeft(t) > 0) return t;
    }
    return 'iron';
  }
}

/// Сквозной проход кампании: меню → карта → бой 12 (бот) → итоги → эпилог → карта → сохранение.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('кампания: от меню до эпилога, прогресс читается заново', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);

    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    final bot = _ShellBot(data);
    final storage = MemoryStorage();
    final profile = Profile(data, storage)..load();
    final last = data.levels.last()!;
    // бои 1–11 выиграны на три звезды; улучшения и полный запас — для победы бота в бою 12
    final maxed = profile.maxed();
    profile.data = {
      ...profile.data,
      'treasury': 0,
      'levels': <String, Object?>{
        for (final l in data.levels.list)
          if (l.id != last.id) l.id: <String, Object?>{'stars': [true, true, true], 'won': true, 'plays': 1, 'bestPowder': 1},
      },
      'upgrades': maxed['upgrades'],
      'ammo': maxed['ammo'],
    };
    final c = AppController(data: data, profile: profile, settings: Settings(storage)..load());
    addTearDown(c.dispose);

    await tester.pumpWidget(MaterialApp(
      home: AppShell(c, beforeStep: (g) {
        if (g.state == 'play') bot.aim(g);
      }),
    ));

    // меню → карта
    expect(find.text('ПРОДОЛЖИТЬ'), findsOneWidget);
    await tapButton(tester, find.text('ПРОДОЛЖИТЬ'));
    await tester.pump();
    expect(c.screen, AppScreen.map);

    // карта → брифинг боя 12
    final next = find.textContaining('БОЙ ${last.n}:');
    expect(next, findsOneWidget);
    await tapButton(tester, next);
    await tester.pump();
    expect(c.screen, AppScreen.briefing);
    expect(c.briefingLevel!.id, last.id);

    // брифинг → бой
    await tapButton(tester, find.text('В БОЙ'));
    // заготовки неба считаются в изоляте — ждём в настоящем времени
    for (var i = 0; i < 200 && c.screen != AppScreen.battle; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pump();
    expect(c.screen, AppScreen.battle);
    expect(c.game, isNotNull);

    // бот ведёт бой до итогов (на каждом кадре — 100 мс игрового времени)
    final sw = Stopwatch()..start();
    var frames = 0;
    while (c.screen != AppScreen.results && frames < 6000) {
      await tester.pump(const Duration(milliseconds: 100));
      frames++;
    }
    expect(c.screen, AppScreen.results, reason: 'бой не закончился за $frames кадров');
    expect(c.game!.state, 'win');
    expect(sw.elapsed, lessThan(const Duration(minutes: 3)), reason: 'бой 12 идёт дольше 3 мин');
    expect(c.results!.finished, isTrue);
    expect(profile.levelRecord(last.id)['won'], isTrue);

    // итоги → эпилог → карта
    expect(find.text('ЭПИЛОГ'), findsOneWidget);
    await tapButton(tester, find.text('ЭПИЛОГ'));
    await tester.pump();
    expect(c.screen, AppScreen.epilogue);
    expect(c.game, isNull);
    expect(find.text(data.epilogue.title), findsOneWidget);

    await tapButton(tester, find.text('НА КАРТУ'));
    await tester.pump();
    expect(c.screen, AppScreen.map);
    expect(find.text('ЭПИЛОГ'), findsOneWidget);
    expect(find.textContaining('БОЙ ${last.n}:'), findsNothing);

    // прогресс — в хранилище: новый профиль видит кампанию пройденной
    final again = Profile(data, storage)..load();
    expect(again.campaignDone(), isTrue);
    expect(again.treasury, greaterThan(0));
  });
}
