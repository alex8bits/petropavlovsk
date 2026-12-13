/// Снимки мастерской, итогов, настроек, паузы и эпилога в PNG. По умолчанию пропускается.
/// Запуск: `flutter test --dart-define=SNAPSHOTS=true test/snapshots_rest_test.dart`
library;

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/epilogue_screen.dart';
import 'package:petropavlovsk/screens/pause_screen.dart';
import 'package:petropavlovsk/screens/results_screen.dart';
import 'package:petropavlovsk/screens/settings_screen.dart';
import 'package:petropavlovsk/screens/workshop_screen.dart';

import 'support/snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('снимки: мастерская, итоги, настройки, пауза, эпилог', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    await loadSnapshotAssets(tester);

    final c = makeTestController(data);
    final first = data.levels.list.first;
    for (final l in data.levels.list.take(3)) {
      c.profile.recordResult(
        l,
        const BattleResult(win: true, stars: [true, true, true], powderSpent: 10, sunkTypes: {}, routedTypes: {}),
      );
    }
    c.profile.data['treasury'] = 600;
    c.workshop(back: data.levels.list[3].id);
    await snapshotScreen(tester, WorkshopScreen(c), 'workshop_list.png');
    c.wsSection('cannon');
    await snapshotScreen(tester, WorkshopScreen(c), 'workshop_cannon.png');

    final res = BattleResults(
      win: true,
      message: 'Эскадра отбита',
      sunk: 3,
      total: 3,
      sunkTypes: const {'frigate': 3},
      routed: 0,
      routedTypes: const {},
      shots: 12,
      hits: 7,
      accuracy: 7 / 12,
      powderSpent: 30,
      integrity: 0.8,
      time: 95,
      alliesAfloat: 0,
      alliesTotal: 0,
      stars: const [true, true, false],
    );
    c.results = ResultsParams.record(data, c.profile, first, res);
    await snapshotScreen(tester, ResultsScreen(c), 'results_win.png');
    await snapshotScreen(tester, SettingsScreen(c), 'settings.png');
    await snapshotScreen(tester, PauseScreen(c), 'pause.png');
    await snapshotScreen(tester, EpilogueScreen(c), 'epilogue.png');
  }, skip: !snapshotsEnabled);
}
