import 'dart:io';

import 'game_data.dart';

/// Читает 6 файлов выгрузки из [dir] и разбирает их.
GameData loadGameData([String dir = 'assets/data']) {
  const names = [
    'config.json', 'batteries.json', 'levels.json', //
    'campaign.json', 'workshop.json', 'meta.json',
  ];
  return GameData.parse({
    for (final n in names) n: File('$dir/$n').readAsStringSync(),
  });
}
