/// Реклама за награду (Yandex Mobile Ads): удвоение награды в итогах боя.
library;

import 'package:flutter/foundation.dart';
import 'package:yandex_mobileads/mobile_ads.dart';

/// Блок рекламы задаётся при сборке: `--dart-define=YANDEX_REWARDED_ID=R-M-…`.
/// Без него отладочная сборка показывает тестовую рекламу Яндекса, а выпускная — никакой
/// (кнопка удвоения не появляется).
const _adUnitFromEnv = String.fromEnvironment('YANDEX_REWARDED_ID');
const demoRewardedId = 'demo-rewarded-yandex';

String? rewardedAdUnitId() {
  if (_adUnitFromEnv.isNotEmpty) return _adUnitFromEnv;
  return kReleaseMode ? null : demoRewardedId;
}

/// Показ рекламы за награду. [ready] — реклама загружена и её можно показать.
abstract class RewardedAds {
  ValueListenable<bool> get ready;

  /// Загрузить рекламу заранее (если ещё не загружена или не грузится).
  void preload();

  /// Показать; `true` — игрок досмотрел и заслужил награду.
  Future<bool> show();
}

/// Без рекламы: тесты и выпуск без блока рекламы.
class NoAds implements RewardedAds {
  @override
  final ValueListenable<bool> ready = ValueNotifier(false);
  @override
  void preload() {}
  @override
  Future<bool> show() async => false;
}

class YandexRewardedAds implements RewardedAds {
  YandexRewardedAds._(this.adUnitId);

  final String adUnitId;
  final _ready = ValueNotifier(false);
  late final _loader = RewardedAdLoader();
  RewardedAd? _ad;
  bool _loading = false;
  bool _showing = false;

  late final Future<bool> _init = YandexAds.initialize().then((_) => true, onError: (Object e) {
    debugPrint('Реклама: не удалось запустить SDK: $e');
    return false;
  });

  /// Без блока рекламы — [NoAds]; SDK запускается в фоне, первая реклама грузится сразу.
  static RewardedAds create() {
    final id = rewardedAdUnitId();
    if (id == null) return NoAds();
    return YandexRewardedAds._(id)..preload();
  }

  @override
  ValueListenable<bool> get ready => _ready;

  @override
  void preload() {
    if (_ad != null || _loading || _showing) return;
    _loading = true;
    _load().whenComplete(() => _loading = false);
  }

  Future<void> _load() async {
    if (!await _init) return;
    try {
      _ad = await _loader.loadAd(adRequest: AdRequest(adUnitId: adUnitId));
      _ready.value = true;
    } catch (e) {
      debugPrint('Реклама не загрузилась: $e');
    }
  }

  @override
  Future<bool> show() async {
    final ad = _ad;
    if (ad == null || _showing) return false;
    _ad = null;
    _ready.value = false;
    _showing = true;
    var rewarded = false;
    try {
      await ad.setAdEventListener(
        eventListener: RewardedAdEventListener(
          onAdFailedToShow: (e) => debugPrint('Реклама не показалась: ${e.description}'),
          onRewarded: (_) => rewarded = true,
        ),
      );
      final done = ad.waitForDismiss(); // ждёт закрытия или отказа показа
      await ad.show();
      await done;
    } catch (e) {
      debugPrint('Реклама: ошибка показа: $e');
    } finally {
      ad.destroy();
      _showing = false;
      preload(); // следующая — к следующим итогам
    }
    return rewarded;
  }
}
