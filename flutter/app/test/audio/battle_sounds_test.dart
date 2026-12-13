import 'dart:convert';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/audio/game_sound.dart';
import 'package:petropavlovsk/audio/sound_manifest.dart';
import 'package:petropavlovsk/data/asset_data.dart';

import 'fake_backend.dart';

const _m = '''
{"version":1,"pan":0.8,"variation":{"rate":0,"gain":0},"edge":{"cutoff":7000,"wet":0.5},
 "events":{"shot":{"gain":{"a":1,"b":0},"wet":0,"gap":0,"variants":[{"dry":"s.ogg","wet":null,"dur":1}]}},
 "ambient":{"low":"l.ogg","hiss":"h.ogg","lowGain":0.11,"hissGain":0.035,"maxLevel":1.6,"smooth":0.3,"pauseFactor":0.6,"waveNorm":0.4}}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('молчит при паузе и вне боя, иначе играет', () async {
    final data = await loadGameDataFromAssets();
    final b = FakeAudioBackend();
    final s = GameSound(b, random: Random(1), clock: () => 0);
    await s.load(SoundManifest.fromJson(json.decode(_m) as Map), 'assets/sounds/');
    final ev = BattleSounds(s);
    ev.sound('shot', x: 10);
    expect(b.plays, isEmpty, reason: 'game == null');

    final g = Game(data, seed: 1, effects: false, events: ev);
    ev.game = g;
    ev.sound('shot', x: 10);
    expect(b.plays, isEmpty, reason: '!active');

    g.start(data.levels.get('training')!, freshProfileMap());
    expect(g.active, isTrue);
    g.paused = true;
    ev.sound('shot', x: 10);
    expect(b.plays, isEmpty, reason: 'paused');

    g.paused = false;
    ev.sound('shot', x: 10);
    expect(b.plays.length, 1);
  });
}
