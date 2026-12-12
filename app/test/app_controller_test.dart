import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/data/asset_data.dart';

BattleResults _win() => const BattleResults(
      win: true,
      message: 'Победа',
      sunk: 3,
      total: 3,
      sunkTypes: {'target': 3},
      routed: 0,
      routedTypes: {},
      shots: 5,
      hits: 3,
      accuracy: 0.6,
      powderSpent: 10,
      integrity: 1,
      time: 30,
      alliesAfloat: 0,
      alliesTotal: 0,
      stars: [true, true, true],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GameData data;
  late MemoryStorage storage;
  late AppController c;

  setUp(() async {
    data = await loadGameDataFromAssets();
    storage = MemoryStorage();
    c = AppController(
      data: data,
      profile: Profile(data, storage)..load(),
      settings: Settings(storage)..load(),
    );
  });

  tearDown(() => c.dispose());

  test('кампания: новая -> брифинг -> бой -> итоги записаны', () async {
    c.newCampaign();
    expect(c.screen, AppScreen.map);
    c.briefing('training');
    expect(c.screen, AppScreen.briefing);
    final treasury = c.profile.treasury;
    await c.start('training');
    expect(c.screen, AppScreen.battle);
    expect(c.game, isNotNull);
    c.game!.onEnd!(_win());
    expect(c.screen, AppScreen.results);
    expect(c.profile.levelRecord('training')['won'], isTrue);
    expect(c.profile.treasury, greaterThan(treasury));
    expect(c.results!.unlocked, isNotNull);
    c.briefing(c.results!.unlocked!.id);
    expect(c.screen, AppScreen.briefing);
    expect(c.game, isNull);
  });

  test('ядра: списание, «Ещё раз» возвращает, другой бой — новый снимок', () async {
    c.newCampaign();
    final level = data.levels.list.firstWhere((l) => l.chapter >= 2);
    // открыть бой: выиграны все предыдущие, звёзд хватает
    for (final l in data.levels.list) {
      if (l.n < level.n) {
        c.profile.data['levels'] = {
          ...(c.profile.data['levels']! as Map<String, Object?>),
          l.id: {'stars': [true, true, true], 'won': true, 'plays': 1, 'bestPowder': 1},
        };
      }
    }
    expect(c.profile.isUnlocked(level), isTrue);
    c.profile.ammo['bomb'] = 3;
    await c.startBattle(level);
    expect(c.ammoAtStart!.ammo['bomb'], 3);
    c.game!.onAmmoSpent!('bomb');
    expect(c.profile.ammo['bomb'], 2);
    c.restart();
    await pumpEventQueue();
    expect(c.profile.ammo['bomb'], 3);
    c.game!.onAmmoSpent!('bomb');
    final other = data.levels.get('training')!;
    await c.startBattle(other);
    expect(c.ammoAtStart!.id, 'training');
    expect(c.ammoAtStart!.ammo['bomb'], 2);
  });

  test('onBack по таблице', () async {
    expect(c.onBack(), isFalse);
    c.newCampaign();
    expect(c.screen, AppScreen.map);
    expect(c.onBack(), isTrue);
    expect(c.screen, AppScreen.menu);
    c.workshop();
    c.wsSection('upgrades');
    expect(c.onBack(), isTrue);
    expect(c.screen, AppScreen.workshop);
    expect(c.workshopSection, isNull);
    c.onBack();
    expect(c.screen, AppScreen.map);
    c.briefing('training');
    c.onBack();
    expect(c.screen, AppScreen.map);
    await c.start('training');
    c.onBack();
    expect(c.screen, AppScreen.pause);
    c.onBack();
    expect(c.screen, AppScreen.battle);
    c.pause();
    c.openSettings(back: AppScreen.pause);
    c.onBack();
    expect(c.screen, AppScreen.pause);
    c.quit();
    expect(c.screen, AppScreen.map);
    expect(c.game, isNull);
    c.openDebug();
    c.onBack();
    expect(c.screen, AppScreen.settings);
    c.onBack();
    expect(c.screen, AppScreen.menu);
  });

  test('сохранение читается заново', () async {
    c.newCampaign();
    await c.start('training');
    c.game!.onEnd!(_win());
    c.toggle('hints');
    final p2 = Profile(data, storage)..load();
    expect(jsonEncode(p2.data), jsonEncode(c.profile.data));
    expect(Settings(storage).load()['hints'], isFalse);
  });
}
