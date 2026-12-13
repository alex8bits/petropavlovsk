import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/ads/rewarded_ads.dart';
import 'package:petropavlovsk/app_controller.dart';
import 'package:petropavlovsk/data/asset_data.dart';

/// Реклама без SDK: готова сразу, исход показа задаёт тест.
class FakeAds implements RewardedAds {
  bool watched = true;
  int shown = 0;
  @override
  final ValueNotifier<bool> ready = ValueNotifier(true);
  @override
  void preload() => ready.value = true;
  @override
  Future<bool> show() async {
    shown++;
    return watched;
  }
}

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

  test('награды в приложении — 75% веба, до рубля', () async {
    final web = (await loadGameDataFromAssets(rewardScale: 1)).baseConfig['economy']! as Map;
    final app = (await loadGameDataFromAssets()).baseConfig['economy']! as Map;
    expect(app['starReward'], ((web['starReward'] as num) * 0.75).round());
    final ws = web['shipReward'] as Map, as = app['shipReward'] as Map;
    for (final k in ws.keys) {
      expect(as[k], ((ws[k] as num) * 0.75).round(), reason: k as String);
    }
  });

  group('удвоение награды', () {
    late AppController c;
    late FakeAds ads;

    setUp(() async {
      final data = await loadGameDataFromAssets();
      final storage = MemoryStorage();
      ads = FakeAds();
      c = AppController(
        data: data,
        profile: Profile(data, storage)..load(),
        settings: Settings(storage)..load(),
        ads: ads,
      );
      c.newCampaign();
      await c.start('training');
      c.game!.onEnd!(_win());
    });

    tearDown(() => c.dispose());

    test('досмотрел — казна получает награду ещё раз, один раз', () async {
      final reward = c.results!.reward['total']! as num;
      expect(reward, greaterThan(0));
      final before = c.profile.treasury;
      expect(c.doubleRewardAmount, reward);
      await c.doubleReward();
      expect(c.profile.treasury, before + reward);
      expect(c.rewardDoubled, isTrue);
      expect(c.doubleRewardAmount, 0);
      await c.doubleReward();
      expect(ads.shown, 1);
      expect(c.profile.treasury, before + reward);
    });

    test('не досмотрел — казна не меняется, можно ещё раз', () async {
      ads.watched = false;
      final before = c.profile.treasury;
      await c.doubleReward();
      expect(c.profile.treasury, before);
      expect(c.rewardDoubled, isFalse);
      expect(c.doubleRewardAmount, greaterThan(0));
    });

    test('новые итоги — удвоение снова доступно', () async {
      await c.doubleReward();
      c.restart();
      await pumpEventQueue();
      c.game?.onEnd?.call(_win());
      expect(c.rewardDoubled, isFalse);
    });
  });
}
