import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/confirm_new_screen.dart';
import 'package:petropavlovsk/screens/menu_screen.dart';
import 'package:petropavlovsk/ui/iron/iron.dart';

import 'support/snapshot.dart';

Widget _host(Widget child) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: Material(type: MaterialType.transparency, child: child),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameData data;
  setUp(() async {
    data = (await loadGameDataFromAssets());
  });

  Future<void> setSize(WidgetTester tester, Size s) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = s;
    addTearDown(tester.view.reset);
  }

  for (final size in [const Size(640, 360), const Size(844, 390)]) {
    testWidgets('меню и подтверждение строятся на ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      await setSize(tester, size);
      for (final progress in [false, true]) {
        final c = makeTestController(data);
        if (progress) giveProgress(c);
        await tester.pumpWidget(_host(MenuScreen(c)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('НОВАЯ КАМПАНИЯ'), findsOneWidget);
        expect(find.text('ПРОДОЛЖИТЬ'), progress ? findsOneWidget : findsNothing);
        expect(find.textContaining('Звёзд:'), progress ? findsOneWidget : findsNothing);
        // кнопки не ниже 48
        for (final b in tester.widgetList(find.byType(IronButton))) {
          expect(tester.getSize(find.byWidget(b)).height, greaterThanOrEqualTo(48));
        }
        await tester.pumpWidget(_host(ConfirmNewScreen(c)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('СТЕРЕТЬ И НАЧАТЬ'), findsOneWidget);
      }
    });
  }

  testWidgets('«Новая кампания» при прогрессе ведёт на подтверждение', (tester) async {
    await setSize(tester, const Size(844, 390));
    final c = makeTestController(data);
    giveProgress(c);
    await tester.pumpWidget(_host(MenuScreen(c)));
    await tester.tap(find.text('НОВАЯ КАМПАНИЯ'));
    await tester.pump();
    expect(c.screen, AppScreen.confirmNew);
  });

  testWidgets('нажатая IronButton сдвигается на 2 px', (tester) async {
    await setSize(tester, const Size(844, 390));
    await tester.pumpWidget(_host(Center(child: IronButton(label: 'Тест', onTap: () {}))));
    final press = find.descendant(of: find.byKey(const ValueKey('iron-press')), matching: find.byType(CustomPaint)).first;
    final y0 = tester.getTopLeft(press).dy;
    final g = await tester.startGesture(tester.getCenter(find.byType(IronButton)));
    await tester.pump();
    expect(tester.getTopLeft(press).dy - y0, 2);
    await g.up();
    await tester.pump();
    expect(tester.getTopLeft(press).dy, y0);
  });

  testWidgets('недоступная IronButton не нажимается', (tester) async {
    await setSize(tester, const Size(844, 390));
    var taps = 0;
    await tester.pumpWidget(_host(Center(child: IronButton(label: 'Тест', enabled: false, onTap: () => taps++))));
    await tester.tap(find.byType(IronButton));
    expect(taps, 0);
  });

  testWidgets('виджеты набора строятся без переполнения', (tester) async {
    await setSize(tester, const Size(844, 390));
    await tester.pumpWidget(_host(Center(
      child: IronPanel(
        width: 820,
        child: Column(children: [
          LevelRowButton(n: 1, title: 'Бой', info: 'сегодня', trailing: const Stars([true, false, false]), next: true, onTap: () {}),
          const Row(children: [FlagMark('uk'), FlagMark('france'), Medal(3), Pips(2, 4)]),
          const GoldBar(0.5),
          Row(children: [IronSwitch(value: true, onChanged: (_) {}), SegToggle(options: const ['на стене', 'на башне'], selected: 0, onSelect: (_) {})]),
          SectionCardButton(can: true, onTap: () {}, child: const Text('Раздел')),
          const InsetCard(child: Text('Ячейка')),
          DefList([DefRow.text('Награда', '10 руб.')]),
          const HistoryBlock(['Один', 'Два']),
          const Stars([true, true, true], big: true),
          starText('нужно ещё 3 ★ и ☆'),
        ]),
      ),
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('star-on')), findsOneWidget);
    expect(find.byKey(const ValueKey('star-off')), findsOneWidget);
  });

  testWidgets('IronSwitch: подпись видна в обоих состояниях и переключается', (tester) async {
    await setSize(tester, const Size(844, 390));
    var v = false;
    await tester.pumpWidget(_host(Center(
      child: StatefulBuilder(builder: (c, set) => IronSwitch(value: v, onChanged: (x) => set(() => v = x))),
    )));
    final sw = tester.getRect(find.byType(IronSwitch));
    expect(find.text('выкл'), findsOneWidget);
    // выключен: подпись у правого края (шляпка слева), включён — у левого
    expect(tester.getTopRight(find.text('выкл')).dx, closeTo(sw.right - 9, 0.5));
    await tester.tap(find.byType(IronSwitch));
    await tester.pump();
    expect(v, isTrue);
    expect(find.text('вкл'), findsOneWidget);
    expect(tester.getTopLeft(find.text('вкл')).dx, closeTo(sw.left + 9, 0.5));
  });
}
