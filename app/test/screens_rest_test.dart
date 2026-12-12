import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/app_shell.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/epilogue_screen.dart';
import 'package:petropavlovsk/screens/pause_screen.dart';
import 'package:petropavlovsk/screens/results_screen.dart';
import 'package:petropavlovsk/screens/settings_screen.dart';
import 'package:petropavlovsk/screens/workshop_screen.dart';
import 'package:petropavlovsk/ui/iron/iron.dart';

import 'support/snapshot.dart';

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: Material(type: MaterialType.transparency, child: child),
    );

BattleResults _res(LevelDef level, {required bool win}) => BattleResults(
      win: win,
      message: win ? 'Эскадра отбита' : 'Крепость разрушена',
      sunk: win ? 3 : 1,
      total: 3,
      sunkTypes: const {'frigate': 1},
      routed: 0,
      routedTypes: const {},
      shots: 12,
      hits: 7,
      accuracy: 7 / 12,
      powderSpent: 30,
      integrity: level.n == 7 ? null : 0.8,
      time: 95,
      alliesAfloat: level.n == 7 ? 2 : 0,
      alliesTotal: level.n == 7 ? 2 : 0,
      stars: win ? [true, true, false] : [false, false, false],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameData data;
  setUp(() async {
    data = await loadGameDataFromAssets();
  });

  void setSize(WidgetTester tester, Size s) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = s;
    addTearDown(tester.view.reset);
  }

  AppController richController({bool maxed = false}) {
    final c = makeTestController(data);
    for (final l in data.levels.list.take(4)) {
      c.profile.recordResult(
        l,
        const BattleResult(win: true, stars: [true, true, true], powderSpent: 10, sunkTypes: {}, routedTypes: {}),
      );
    }
    c.profile.data['treasury'] = 5000;
    if (maxed) {
      final m = c.profile.maxed();
      c.profile.data['upgrades'] = m['upgrades'];
      c.profile.data['ammo'] = m['ammo'];
    }
    return c;
  }

  for (final size in [const Size(640, 360), const Size(844, 390)]) {
    final tag = '${size.width.toInt()}×${size.height.toInt()}';

    testWidgets('мастерская: список и каждый раздел без переполнения, $tag', (tester) async {
      setSize(tester, size);
      for (final maxed in [false, true]) {
        final c = richController(maxed: maxed);
        c.workshop(back: data.levels.list.first.id);
        await tester.pumpWidget(_host(WorkshopScreen(c)));
        expect(tester.takeException(), isNull);
        expect(find.text('МАСТЕРСКАЯ'), findsNothing); // заголовок — обычным регистром
        expect(find.text('Мастерская'), findsOneWidget);
        expect(find.textContaining('К БОЮ 1'), findsOneWidget);
        for (final s in WorkshopView.of(data, c.profile).sections) {
          c.wsSection(s.key);
          await tester.pumpWidget(_host(WorkshopScreen(c)));
          expect(tester.takeException(), isNull, reason: '${s.key} maxed=$maxed');
          expect(find.text('← РАЗДЕЛЫ'), findsOneWidget);
          // в шрифтах нет «→» и «★»: стрелка и звёзды рисуются, а не печатаются
          expect(find.textContaining('→', findRichText: true), findsNothing, reason: s.key);
          expect(find.textContaining('★', findRichText: true), findsNothing, reason: s.key);
          if (maxed && s.key != 'ammo') expect(find.text('максимум'), findsWidgets);
        }
        c.wsSection(null);
        await tester.pumpWidget(_host(WorkshopScreen(c)));
        if (maxed) expect(find.text('всё куплено'), findsWidgets);
      }
    });

    testWidgets('итоги: победа, поражение, бой 7, последний бой, $tag', (tester) async {
      setSize(tester, size);
      final cases = <(LevelDef, bool)>[
        (data.levels.list.first, true),
        (data.levels.list.first, false),
        (data.levels.list.firstWhere((l) => l.n == 7), true),
        (data.levels.list.last, true),
      ];
      for (final (level, win) in cases) {
        final c = richController();
        c.results = ResultsParams.record(data, c.profile, level, _res(level, win: win));
        await tester.pumpWidget(_host(ResultsScreen(c)));
        expect(tester.takeException(), isNull, reason: '${level.n} win=$win');
        expect(find.text(win ? 'Победа' : 'Поражение'), findsOneWidget);
        expect(find.text('НА КАРТУ'), findsOneWidget);
        expect(find.text('ЭПИЛОГ'), level.n == data.levels.list.last.n && win ? findsOneWidget : findsNothing);
        if (win) expect(find.text('Звёзды за все попытки:'), findsOneWidget);
      }
    });

    testWidgets('пауза, настройки, эпилог без переполнения, $tag', (tester) async {
      setSize(tester, size);
      final c = richController();
      for (final w in [PauseScreen(c), SettingsScreen(c), EpilogueScreen(c)]) {
        await tester.pumpWidget(_host(w));
        expect(tester.takeException(), isNull);
      }
      expect(find.text(data.epilogue.title), findsOneWidget);
    });
  }

  testWidgets('покупка улучшения уменьшает казну и обновляет карточку; прокрутка не сбрасывается', (tester) async {
    setSize(tester, const Size(640, 360));
    final c = richController();
    c.workshop();
    c.wsSection('cannon');
    final cardBefore = WorkshopView.of(data, c.profile, section: 'cannon').section!.upgrades.first;
    expect(cardBefore.ok, isTrue);
    final before = c.profile.treasury;
    await tester.pumpWidget(_host(ListenableBuilder(listenable: c, builder: (_, __) => WorkshopScreen(c))));
    final scrollable = find.byType(Scrollable).first;
    final ctrl = tester.state<ScrollableState>(scrollable).position;
    expect(ctrl.maxScrollExtent, greaterThan(0));
    ctrl.jumpTo(60);
    await tester.pump();
    await tester.tap(find.text(cardBefore.price!.toUpperCase()).first);
    await tester.pump();
    expect(c.profile.treasury, lessThan(before));
    expect(c.profile.upgradeStatus(cardBefore.key)['lvl'], 1);
    expect(find.text(c.profile.treasury.toString()), findsNothing); // казна — «N руб.», с пробелами
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 60);
    final after = WorkshopView.of(data, c.profile, section: 'cannon').section!.upgrades.first;
    expect(after.lvl, 1);
    expect(find.textContaining(after.now, findRichText: true), findsWidgets);
  });

  testWidgets('переключатель «Подсказки» меняет settings.hints', (tester) async {
    setSize(tester, const Size(844, 390));
    final c = makeTestController(data);
    await tester.pumpWidget(_host(ListenableBuilder(listenable: c, builder: (_, __) => SettingsScreen(c))));
    expect(c.settings.hints, isTrue);
    await tester.tap(find.byType(IronSwitch).at(1));
    await tester.pump();
    expect(c.settings.hints, isFalse);
    await tester.tap(find.byType(IronSwitch).at(0));
    await tester.pump();
    expect(c.settings.sound, isFalse);
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
  });

  testWidgets('кнопки паузы и итогов вызывают контроллер', (tester) async {
    setSize(tester, const Size(844, 390));
    final c = makeTestController(data);
    await tester.runAsync(() => c.start('training'));
    c.pause();
    await tester.pumpWidget(_host(ListenableBuilder(listenable: c, builder: (_, __) => PauseScreen(c))));
    await tester.tap(find.text('НАСТРОЙКИ'));
    await tester.pump();
    expect(c.screen, AppScreen.settings);
    expect(c.settingsBack, AppScreen.pause);
    c.back();
    expect(c.screen, AppScreen.pause);
    await tester.tap(find.text('ВЫЙТИ НА КАРТУ'));
    await tester.pump();
    expect(c.screen, AppScreen.map);
    expect(c.game, isNull);
  });

  testWidgets('Esc после «Продолжить» на экране паузы снова ставит паузу', (tester) async {
    final c = makeTestController(data);
    await tester.pumpWidget(MaterialApp(home: AppShell(c)));
    c.newCampaign();
    await tester.runAsync(() => c.start('training'));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(c.screen, AppScreen.pause);
    FocusManager.instance.primaryFocus?.unfocus(); // фокус ушёл с боя, пока шла пауза
    await tester.pump();
    await tester.tap(find.text('ПРОДОЛЖИТЬ'));
    await tester.pump();
    await tester.pump();
    expect(c.screen, AppScreen.battle);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(c.screen, AppScreen.pause);
    await tester.pumpWidget(const SizedBox());
  });
}
