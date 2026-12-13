/// Контроллер экранов приложения: аналог `App.act` из js/app.js.
library;

import 'package:core/core.dart';
import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import 'ads/rewarded_ads.dart';
import 'audio/audio_service.dart';
import 'battle/camera.dart';
import 'render/scene_art.dart';

enum AppScreen { menu, confirmNew, map, briefing, workshop, settings, licenses, pause, results, epilogue, battle, debug }

class AppController extends ChangeNotifier {
  AppController({required this.data, required this.profile, required this.settings, this.audio, RewardedAds? ads})
      : ads = ads ?? NoAds();

  final GameData data;
  final Profile profile;
  final Settings settings;

  /// Звук; в тестах null.
  final AudioService? audio;

  AppScreen screen = AppScreen.menu;

  /// Бой, чей брифинг открыт.
  LevelDef? briefingLevel;

  /// Id боя, откуда пришли в мастерскую.
  String? workshopBack;
  String? workshopSection;
  AppScreen settingsBack = AppScreen.menu;
  ResultsParams? results;

  /// Реклама за награду (в тестах — [NoAds]).
  final RewardedAds ads;

  /// Награда текущих итогов уже удвоена (или идёт показ рекламы).
  bool rewardDoubled = false;
  bool _adShowing = false;

  /// Сколько добавит удвоение: награда записанного боя; 0 — кнопки нет
  /// (служебный бой, награды нет, уже удвоено).
  num get doubleRewardAmount {
    final r = results;
    if (r == null || !r.recorded || rewardDoubled) return 0;
    return r.reward['total']! as num;
  }

  /// Показать рекламу и, если досмотрена, удвоить награду боя.
  Future<void> doubleReward() async {
    final amount = doubleRewardAmount;
    if (amount <= 0 || _adShowing) return;
    final shown = results;
    _adShowing = true;
    try {
      if (await ads.show() && identical(results, shown) && !rewardDoubled) {
        profile.addTreasury(amount);
        rewardDoubled = true;
      }
    } finally {
      _adShowing = false;
      notifyListeners();
    }
  }

  /// Идущий бой (жив и под паузой, и под итогами).
  Game? game;
  LevelDef? battleLevel;
  bool debugBattle = false;
  bool showPerf = false;

  /// Заготовки рисунка боя (готовятся при брифинге).
  final SceneArt art = SceneArt();

  /// Последний размер экрана и плотность пикселей — для подготовки к старту боя.
  Size lastViewport = const Size(844, 390);
  double lastDpr = 2;
  bool _starting = false;

  /// Готовит заготовки рисунка боя [level] под [viewport] (без ожидания на экране брифинга).
  Future<void> prepareArt(
    LevelDef level,
    Size viewport,
    double dpr, {
    Map<String, Object?>? profileMap,
  }) async {
    lastViewport = viewport;
    lastDpr = dpr;
    final cfg = buildConfig(data, level, profileMap ?? profile.data);
    final cam = BattleCamera.forGame(viewport, cfg);
    await art.prepare(cfg: cfg, levelId: level.id, cam: cam, dpr: dpr);
    await SharedArt.load();
  }

  /// Запас ядер на начало боя: «Ещё раз» возвращает его.
  ({String id, Map<String, Object?> ammo})? ammoAtStart;

  // Параметры последнего служебного боя — для его перезапуска.
  Map<String, Object?>? _debugProfile;
  bool _debugHints = false;

  /// Запуск без ожидания: ошибка не теряется.
  void _report(Future<void> f) => f.catchError((Object e, StackTrace st) {
    FlutterError.reportError(FlutterErrorDetails(exception: e, stack: st, library: 'petropavlovsk'));
  });

  /// Подготовка заготовок в фоне (брифинг, лаунчер): ошибка не теряется.
  void prepareArtInBackground(LevelDef level, Size viewport, double dpr) =>
      _report(prepareArt(level, viewport, dpr));

  // Растёт при каждой смене экрана: запуск боя, пока готовились заготовки, не стартует, если игрок ушёл.
  int _nav = 0;

  void _go(AppScreen s) {
    _nav++;
    screen = s;
    notifyListeners();
  }

  void menu() => _go(AppScreen.menu);

  void map() => _go(AppScreen.map);

  void newCampaign() {
    if (profile.hasProgress()) {
      _go(AppScreen.confirmNew);
    } else {
      profile.reset();
      _go(AppScreen.map);
    }
  }

  void confirmNew() {
    profile.reset();
    _go(AppScreen.map);
  }

  void briefing(String id) {
    _stopGame();
    final level = data.levels.get(id);
    if (level == null || !profile.isUnlocked(level)) {
      _go(AppScreen.map);
      return;
    }
    briefingLevel = level;
    _go(AppScreen.briefing);
  }

  Future<void> start(String id) async {
    final level = data.levels.get(id);
    if (level == null) {
      _go(AppScreen.map);
      return;
    }
    await startBattle(level);
  }

  void workshop({String? back}) {
    _stopGame();
    workshopBack = back;
    workshopSection = null;
    _go(AppScreen.workshop);
  }

  void wsSection(String? key) {
    workshopSection = key;
    _go(AppScreen.workshop);
  }

  void buyUpgrade(String key) {
    profile.buyUpgrade(key);
    notifyListeners();
  }

  void buyAmmo(String type) {
    profile.buyAmmo(type);
    notifyListeners();
  }

  void fortSpot(String spot) {
    profile.setFortSpot(spot);
    notifyListeners();
  }

  void openSettings({AppScreen back = AppScreen.menu}) {
    settingsBack = back;
    _go(AppScreen.settings);
  }

  void openLicenses() => _go(AppScreen.licenses);

  void toggle(String key) {
    settings.set(key, !(settings.data[key] == true));
    audio?.applySettings(settings);
    notifyListeners();
  }

  void setVolume(double v) {
    settings.set('volume', v);
    audio?.applySettings(settings);
    notifyListeners();
  }

  void back() => _go(settingsBack);

  void pause() {
    final g = game;
    if (screen != AppScreen.battle || g == null || g.state != 'play') return;
    g.paused = true;
    g.keys.clear();
    _go(AppScreen.pause);
  }

  void resume() {
    final g = game;
    if (screen != AppScreen.pause || g == null) return;
    g.paused = false;
    g.keys.clear();
    _go(AppScreen.battle);
  }

  void restart() {
    final l = battleLevel;
    if (l == null) {
      _go(AppScreen.map);
    } else if (debugBattle) {
      _report(startDebugBattle(l, _debugProfile ?? freshProfileMap(), hints: _debugHints, showPerf: showPerf));
    } else {
      _report(startBattle(l, restart: true));
    }
  }

  void quit() {
    final wasDebug = debugBattle;
    _stopGame();
    _go(wasDebug ? AppScreen.debug : AppScreen.map);
  }

  void epilogue() {
    _stopGame();
    _go(AppScreen.epilogue);
  }

  void openDebug() => _go(AppScreen.debug);

  /// Действие кнопки `BriefingButton` (брифинг и итоги): `start`, `briefing`, `workshop`, `map`, `epilogue`, `restart`.
  void act(String act, [String? id]) {
    switch (act) {
      case 'start':
        _report(start(id!));
      case 'briefing':
        briefing(id!);
      case 'workshop':
        workshop(back: id);
      case 'epilogue':
        epilogue();
      case 'restart':
        restart();
      case 'map':
        // с экрана итогов бой идёт под ним — уйти с карты значит остановить его
        game != null ? quit() : map();
    }
  }

  bool hintsFor(LevelDef l) =>
      settings.hints && l.tutorial.isNotEmpty && profile.levelRecord(l.id)['won'] != true;

  /// Запуск боя кампании (`startBattle` в js/app.js). [restart] — вернуть ядра на начало боя.
  Future<void> startBattle(LevelDef level, {bool restart = false}) async {
    if (_starting) return;
    _starting = true;
    final nav = _nav;
    try {
      await prepareArt(level, lastViewport, lastDpr);
    } finally {
      _starting = false;
    }
    if (nav != _nav) return;
    final snap = ammoAtStart;
    if (restart && snap != null && snap.id == level.id) {
      profile.data['ammo'] = {...snap.ammo};
      profile.save();
    } else {
      ammoAtStart = (id: level.id, ammo: {...profile.ammo});
    }
    _stopGame();
    final ev = audio?.newBattleEvents();
    final g = Game(data, events: ev ?? const NoEvents());
    ev?.game = g;
    g.start(level, profile.data, hints: hintsFor(level));
    g.onAmmoSpent = profile.spendAmmo;
    g.onEnd = (r) {
      results = ResultsParams.record(data, profile, level, r);
      rewardDoubled = false;
      ads.preload();
      _go(AppScreen.results);
    };
    game = g;
    battleLevel = level;
    debugBattle = false;
    showPerf = false;
    _go(AppScreen.battle);
  }

  /// Служебный бой: профиль из лаунчера, без списания ядер и записи итогов.
  Future<void> startDebugBattle(
    LevelDef level,
    Map<String, Object?> profileMap, {
    required bool hints,
    required bool showPerf,
  }) async {
    if (_starting) return;
    _starting = true;
    final nav = _nav;
    try {
      await prepareArt(level, lastViewport, lastDpr, profileMap: profileMap);
    } finally {
      _starting = false;
    }
    if (nav != _nav) return;
    _stopGame();
    final ev = audio?.newBattleEvents();
    final g = Game(data, events: ev ?? const NoEvents());
    ev?.game = g;
    g.start(level, profileMap, hints: hints);
    g.onEnd = (r) {
      results = ResultsParams.preview(data, profile, level, r);
      _go(AppScreen.results);
    };
    game = g;
    battleLevel = level;
    debugBattle = true;
    this.showPerf = showPerf;
    _debugProfile = profileMap;
    _debugHints = hints;
    _go(AppScreen.battle);
  }

  void _stopGame() {
    game?.stop();
    game = null;
  }

  /// «Назад» Android; `false` — выйти из приложения.
  bool onBack() {
    switch (screen) {
      case AppScreen.battle:
        pause();
      case AppScreen.pause:
        resume();
      case AppScreen.workshop:
        workshopSection != null ? wsSection(null) : map();
      case AppScreen.briefing || AppScreen.epilogue:
        map();
      case AppScreen.settings:
        back();
      case AppScreen.licenses:
        openSettings(back: settingsBack);
      case AppScreen.confirmNew || AppScreen.map:
        menu();
      case AppScreen.results:
        quit();
      case AppScreen.debug:
        openSettings();
      case AppScreen.menu:
        return false;
    }
    return true;
  }

  @override
  void dispose() {
    _stopGame();
    super.dispose();
  }
}
