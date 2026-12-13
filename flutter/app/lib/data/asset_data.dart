import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

const _files = [
  'config.json',
  'batteries.json',
  'levels.json',
  'campaign.json',
  'workshop.json',
  'meta.json',
];

/// Награды в приложении ниже, чем в вебе: недостающее игрок может добрать удвоением
/// награды за просмотр рекламы (решение пользователя 2026-12-12: −25%, только Android).
/// Данные экономики по-прежнему выгружаются из веба — множитель накладывается при загрузке.
const appRewardScale = 0.75;

/// `config.json` с ценами `economy` × [scale], округлёнными до рубля.
String scaleEconomy(String configJson, double scale) {
  final cfg = jsonDecode(configJson) as Map<String, Object?>;
  final e = Map<String, Object?>.of(cfg['economy']! as Map<String, Object?>);
  final ships = e['shipReward']! as Map<String, Object?>;
  e['shipReward'] = {for (final s in ships.entries) s.key: ((s.value! as num) * scale).round()};
  e['starReward'] = ((e['starReward']! as num) * scale).round();
  cfg['economy'] = e;
  return jsonEncode(cfg);
}

/// Загружает данные игры из ассетов пакета `core`; [rewardScale] — множитель наград.
Future<GameData> loadGameDataFromAssets({AssetBundle? bundle, double rewardScale = appRewardScale}) async {
  final b = bundle ?? rootBundle;
  final files = <String, String>{
    for (final name in _files)
      name: await b.loadString('packages/core/assets/data/$name'),
  };
  if (rewardScale != 1) files['config.json'] = scaleEconomy(files['config.json']!, rewardScale);
  return GameData.parse(files);
}
