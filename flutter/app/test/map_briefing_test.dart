import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/backdrop.dart';
import 'package:petropavlovsk/screens/briefing_screen.dart';
import 'package:petropavlovsk/screens/map_painter.dart';
import 'package:petropavlovsk/screens/map_screen.dart';

import 'support/snapshot.dart';

Widget _host(AppController c, Widget screen) => MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: Material(
        type: MaterialType.transparency,
        child: Stack(children: [
          Positioned.fill(child: ScreenBackdrop(controller: c)),
          Positioned.fill(child: screen),
        ]),
      ),
    );

/// Профиль, где выиграны все бои.
Map<String, Object?> _allWon(GameData data) => {
      'levels': {
        for (final l in data.levels.list)
          l.id: {
            'stars': [true, true, true],
            'won': true,
          },
      },
    };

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

  for (final size in [const Size(640, 360), const Size(844, 390)]) {
    final label = '${size.width.toInt()}×${size.height.toInt()}';

    testWidgets('карта строится на $label', (tester) async {
      setSize(tester, size);
      for (final done in [false, true]) {
        final c = makeTestController(data, profile: done ? _allWon(data) : null);
        await tester.pumpWidget(_host(c, MapScreen(c)));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'done=$done');
        expect(find.byType(MapView), findsOneWidget);
        expect(find.text('МАСТЕРСКАЯ'), findsOneWidget);
        expect(find.text('ЭПИЛОГ'), done ? findsOneWidget : findsNothing);
      }
    });

    testWidgets('брифинг строится на $label (бои 1, 7, 12)', (tester) async {
      setSize(tester, size);
      for (final i in [0, 6, 11]) {
        final c = makeTestController(data, profile: _allWon(data));
        c.briefingLevel = data.levels.list[i];
        c.screen = AppScreen.briefing;
        await tester.pumpWidget(_host(c, BriefingScreen(c)));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'бой ${i + 1}');
        expect(find.text('В БОЙ'), findsOneWidget);
        expect(find.text(data.levels.list[i].title), findsOneWidget);
      }
    });
  }

  testWidgets('касание точки открывает брифинг; закрытая точка ничего не меняет', (tester) async {
    setSize(tester, const Size(844, 390));
    final c = makeTestController(data);
    c.screen = AppScreen.map;
    await tester.pumpWidget(_host(c, MapScreen(c)));
    await tester.pump();

    final v = CampaignView.of(data, c.profile);
    final topLeft = tester.getTopLeft(find.byType(MapView));
    final s = tester.getSize(find.byType(MapView)).width / 600;
    Offset at(String battery) {
      final p = v.points.firstWhere((p) => p.battery == battery);
      return topLeft + Offset(p.x * s, p.y * s);
    }

    expect(v.points.firstWhere((p) => p.battery == 'koshka').cls, 'locked');
    await tester.tapAt(at('koshka'));
    await tester.pump();
    expect(c.screen, AppScreen.map);
    expect(c.briefingLevel, isNull);

    await tester.tapAt(at('signal'));
    await tester.pump();
    expect(c.screen, AppScreen.briefing);
    expect(c.briefingLevel!.id, 'training');
  });

  testWidgets('выбор места пушки поддержки переключает fortSpot', (tester) async {
    setSize(tester, const Size(844, 390));
    final c = makeTestController(data, profile: {
      ..._allWon(data),
      'upgrades': {'supportCount': 1},
    });
    final level = data.levels.list.firstWhere((l) => BriefingView.of(data, c.profile, l).spotChoice);
    c.briefingLevel = level;
    c.screen = AppScreen.briefing;
    await tester.pumpWidget(_host(c, BriefingScreen(c)));
    await tester.pump();
    expect(c.profile.fortSpot, 'wall');

    await tester.ensureVisible(find.text('на башне'));
    await tester.pump();
    await tester.tap(find.text('на башне'));
    await tester.pump();
    expect(c.profile.fortSpot, 'tower');
    await tester.tap(find.text('на стене'));
    await tester.pump();
    expect(c.profile.fortSpot, 'wall');
  });
}
