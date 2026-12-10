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

/// Загружает данные игры из ассетов пакета `core`.
Future<GameData> loadGameDataFromAssets({AssetBundle? bundle}) async {
  final b = bundle ?? rootBundle;
  final files = <String, String>{
    for (final name in _files)
      name: await b.loadString('packages/core/assets/data/$name'),
  };
  return GameData.parse(files);
}
