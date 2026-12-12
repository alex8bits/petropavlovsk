/// Снимки экранов в PNG. По умолчанию пропускается.
/// Запуск: `flutter test --dart-define=SNAPSHOTS=true test/snapshots_test.dart`
/// (папка — `--dart-define=SNAPSHOT_DIR=...`, по умолчанию scratchpad/stage4).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/asset_data.dart';
import 'package:petropavlovsk/screens/confirm_new_screen.dart';
import 'package:petropavlovsk/screens/menu_screen.dart';
import 'package:petropavlovsk/ui/iron/iron.dart';

import 'support/snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('снимки: меню и подтверждение', (tester) async {
    final data = (await tester.runAsync(loadGameDataFromAssets))!;
    await loadSnapshotAssets(tester);

    final fresh = makeTestController(data);
    await snapshotScreen(tester, MenuScreen(fresh), 'menu.png', backdrop: fresh);

    final c = makeTestController(data);
    giveProgress(c);
    await snapshotScreen(tester, MenuScreen(c), 'menu_progress.png', backdrop: c);
    await snapshotScreen(tester, ConfirmNewScreen(c), 'confirm.png', backdrop: c);
    await snapshotScreen(
      tester,
      Center(
        child: IronPanel(
          width: 360,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Звук'),
              IronSwitch(value: true, onChanged: (_) {}),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Подсказки'),
              IronSwitch(value: false, onChanged: (_) {}),
            ]),
            const SizedBox(height: 8),
            starText('Для главы 2 нужно ещё 3 ★'),
            const SizedBox(height: 8),
            const Stars([true, true, false]),
            const SizedBox(height: 8),
            const InsetCard(child: Text('Врезанная ячейка')),
          ]),
        ),
      ),
      'switch.png',
    );
  }, skip: !snapshotsEnabled);
}
