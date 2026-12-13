import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/audio/sound_manifest.dart';

const _events = [
  'blast', 'splash', 'stone', 'wood', 'metal', 'earth', 'fortShot', 'crash', 'ignite', //
  'sink', 'empty', 'shot', 'enemyShot', 'repaired', 'win', 'lose', 'hint', 'click',
];

void main() {
  final dir = Directory('assets/sounds');
  final file = File('assets/sounds/manifest.json');
  final has = file.existsSync();

  test('манифест на диске: все события и файлы на месте', () {
    final m = SoundManifest.fromJson(json.decode(file.readAsStringSync()) as Map);
    expect(m.events.keys.toSet(), _events.toSet());
    for (final e in m.events.values) {
      for (final v in e.variants) {
        expect(File('${dir.path}/${v.dry}').existsSync(), isTrue, reason: v.dry);
        if (v.wet != null) expect(File('${dir.path}/${v.wet}').existsSync(), isTrue, reason: v.wet);
      }
    }
    expect(File('${dir.path}/${m.ambient.low}').existsSync(), isTrue);
    expect(File('${dir.path}/${m.ambient.hiss}').existsSync(), isTrue);
  }, skip: has ? false : 'assets/sounds/manifest.json ещё нет');
}
