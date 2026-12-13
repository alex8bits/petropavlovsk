import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/data/asset_data.dart';

import 'support/snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('снимки сцены боя', () async {
    final data = await loadGameDataFromAssets();
    for (final i in const [0, 4, 6, 9, 11]) {
      final level = data.levels.list[i];
      final n = (i + 1).toString().padLeft(2, '0');
      await snapshotBattle(level.id, name: 'battle_$n.png');
    }
    await snapshotBattle(data.levels.list[2].id, name: 'battle_03.png');
    await snapshotBattle(data.levels.list[2].id, name: 'battle_03_max.png', maxed: true);
    await snapshotBattle(data.levels.list[0].id, name: 'battle_01_recoil.png', fire: true);
    // бой 2 — пароход под флагом США (на 600 шагов корабль уже в кадре)
    await snapshotBattle(data.levels.list[1].id, steps: 600, name: 'battle_02.png');
  }, skip: !snapshotsEnabled);
}
