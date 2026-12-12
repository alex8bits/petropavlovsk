import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/audio/sound_manifest.dart';

const sample = '''
{"version":1,"sampleRate":44100,"pan":0.8,
 "variation":{"rate":0.06,"gain":0.1},"edge":{"cutoff":7000,"wet":0.5},
 "events":{
  "shot":{"gain":{"a":0.5,"b":0.4},"wet":0.55,"gap":0,
          "variants":[{"dry":"shot_0.ogg","wet":"shot_0_wet.ogg","dur":4.4}]},
  "empty":{"gain":{"a":1,"b":0},"wet":0,"gap":0.25,
           "variants":[{"dry":"empty_0.ogg","wet":null,"dur":0.05}]}},
 "ambient":{"low":"ambient_low.ogg","hiss":"ambient_hiss.ogg","lowGain":0.11,"hissGain":0.035,
            "maxLevel":1.6,"smooth":0.3,"pauseFactor":0.6,"waveNorm":0.4}}
''';

void main() {
  test('разбор образца', () {
    final m = SoundManifest.fromJson(json.decode(sample) as Map);
    expect(m.pan, 0.8);
    expect(m.edgeCutoff, 7000);
    expect(m.variationRate, 0.06);
    final shot = m.events['shot']!;
    expect(shot.gainA, 0.5);
    expect(shot.gainB, 0.4);
    expect(shot.variants.single.wet, 'shot_0_wet.ogg');
    expect(m.events['empty']!.variants.single.wet, isNull);
    expect(m.events['empty']!.gap, 0.25);
    expect(m.ambient.maxLevel, 1.6);
    expect(m.ambient.low, 'ambient_low.ogg');
  });

  test('ошибка формата — FormatException с путём', () {
    final j = json.decode(sample) as Map<String, Object?>;
    ((j['events'] as Map)['shot'] as Map)['wet'] = 'много';
    expect(
      () => SoundManifest.fromJson(j),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('events.shot.wet'))),
    );
    expect(() => SoundManifest.fromJson({}), throwsFormatException);
  });
}
