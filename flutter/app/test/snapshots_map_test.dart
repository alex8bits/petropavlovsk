/// Снимки карты и брифинга в PNG. По умолчанию пропускается.
/// Запуск: `flutter test --dart-define=SNAPSHOTS=true test/snapshots_map_test.dart`.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/backdrop.dart';
import 'package:petropavlovsk/screens/briefing_screen.dart';
import 'package:petropavlovsk/screens/map_screen.dart';

import 'support/snapshot.dart';

/// Экран на своём фоне (с берегом брифинга) и с остановленным временем.
Widget _on(AppController c, Widget screen) => Stack(children: [
      Positioned.fill(child: ScreenBackdrop(controller: c, fixedTime: 3)),
      Positioned.fill(child: screen),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('снимки: карта и брифинг', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    await loadSnapshotAssets(tester);

    final zero = makeTestController(data);
    zero.screen = AppScreen.map;
    await snapshotScreen(tester, _on(zero, MapScreen(zero, mapTime: 0.5)), 'map_zero.png', backdrop: zero);

    final done = makeTestController(data, profile: {
      'treasury': 1234,
      'levels': {
        for (final l in data.levels.list)
          l.id: {
            'stars': [true, true, true],
            'won': true,
          },
      },
    });
    done.screen = AppScreen.map;
    await snapshotScreen(tester, _on(done, MapScreen(done, mapTime: 0.5)), 'map_done.png', backdrop: done);

    for (final (id, name) in [('training', 'briefing_training.png'), ('aurora-defence', 'briefing_aurora.png')]) {
      final c = makeTestController(data, profile: {
        'levels': {
          for (final l in data.levels.list)
            l.id: {
              'stars': [true, false, false],
              'won': true,
            },
        },
      });
      c.briefingLevel = data.levels.get(id);
      c.screen = AppScreen.briefing;
      await snapshotScreen(tester, _on(c, BriefingScreen(c)), name, backdrop: c);
    }
  }, skip: !snapshotsEnabled);
}
