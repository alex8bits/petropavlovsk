// Сборка конфигурации боя: как `Levels.buildConfig` (js/levels.js) и `Profile.fresh/maxed` (js/profile.js).

import '../data/game_data.dart';
import '../data/levels.dart';
import '../data/workshop_data.dart';
import '../profile/upgrades.dart';
import 'game_config.dart';
import 'merge.dart';

/// База + батарея + уровень + эскадра и условие победы + профиль — в виде карты, как в вебе.
Map<String, Object?> buildConfigMap(
  GameData data,
  LevelDef level,
  Map<String, Object?> profile,
) {
  final cfg = jsonClone(data.baseConfig)! as Map<String, Object?>;
  deepMerge(cfg, data.batteries[level.battery]?.config);
  deepMerge(cfg, level.config);
  // Устойчивая сортировка по времени появления: при равенстве — исходный порядок.
  final idx = List<int>.generate(level.fleet.length, (i) => i);
  idx.sort((a, b) {
    final c = level.fleet[a].t.compareTo(level.fleet[b].t);
    return c != 0 ? c : a.compareTo(b);
  });
  cfg['fleet'] = <Object?>[for (final i in idx) level.fleet[i].toJson()];
  cfg['win'] = level.win.toJson();
  applyModifiers(cfg, profile, data.workshop);
  return cfg;
}

GameConfig buildConfig(
  GameData data,
  LevelDef level,
  Map<String, Object?> profile,
) =>
    GameConfig.fromJson(buildConfigMap(data, level, profile));

/// Чистый профиль, как `Profile.fresh()`.
Map<String, Object?> freshProfileMap() => <String, Object?>{
      'version': 3,
      'treasury': 0,
      'levels': <String, Object?>{},
      'upgrades': <String, Object?>{},
      'ammo': <String, Object?>{},
      'fortSpot': 'wall',
    };

/// Профиль со всеми улучшениями и полным запасом ядер, как `Profile.maxed()`.
Map<String, Object?> maxedProfileMap(WorkshopData ws) {
  final p = freshProfileMap();
  final up = p['upgrades']! as Map<String, Object?>;
  final ammo = p['ammo']! as Map<String, Object?>;
  for (final u in ws.upgrades) {
    up[u.key] = u.maxLevel;
  }
  for (final a in ws.ammo.values) {
    ammo[a.key] = a.max;
  }
  return p;
}
