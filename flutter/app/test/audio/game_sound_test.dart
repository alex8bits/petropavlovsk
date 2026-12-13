import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/audio/game_sound.dart';
import 'package:petropavlovsk/audio/sound_manifest.dart';

import 'fake_backend.dart';
import 'manifest_test.dart' show sample;

const _extra = '''
{"version":1,"pan":0.8,"variation":{"rate":0,"gain":0},"edge":{"cutoff":7000,"wet":0.5},
 "events":{
  "splash":{"gain":{"a":0.2,"b":0.8},"wet":0.5,"gap":0.05,
            "variants":[{"dry":"a.ogg","wet":"aw.ogg","dur":1},{"dry":"b.ogg","wet":null,"dur":1},{"dry":"c.ogg","wet":"cw.ogg","dur":1}]},
  "stone":{"gain":{"a":0,"b":1},"wet":0.5,"gap":0,"variants":[{"dry":"s.ogg","wet":null,"dur":1}]},
  "ghost":{"gain":{"a":1,"b":0},"wet":0,"gap":0,"variants":[{"dry":"missing.ogg","wet":null,"dur":1}]}},
 "ambient":{"low":"l.ogg","hiss":"h.ogg","lowGain":0.11,"hissGain":0.035,"maxLevel":1.6,"smooth":0.3,"pauseFactor":0.6,"waveNorm":0.4}}
''';

void main() {
  late FakeAudioBackend b;
  late GameSound s;
  late double now;

  Future<void> setUpSound({bool lowpass = true, String src = _extra}) async {
    b = FakeAudioBackend(lowpass: lowpass);
    now = 0;
    s = GameSound(b, random: Random(1), clock: () => now);
    await s.load(SoundManifest.fromJson(json.decode(src) as Map), 'assets/sounds/');
  }

  setUp(() => setUpSound());

  test('до загрузки и для неизвестных событий — тишина', () async {
    final s2 = GameSound(b, random: Random(1), clock: () => now);
    s2.play('stone');
    s.play('нет такого');
    s.play('ghost');
    expect(b.plays, isEmpty);
  });

  test('gap: 0,03 с — один голос, 0,1 с — второй', () {
    s.play('splash', power: 1);
    final first = b.plays.length;
    now = 0.03;
    s.play('splash');
    expect(b.plays.length, first);
    now = 0.13;
    s.play('splash');
    expect(b.plays.length, greaterThan(first));
  });

  test('вариант не повторяется подряд', () {
    final picked = <int>[];
    for (var i = 0; i < 100; i++) {
      now += 1;
      final n = b.plays.length;
      s.play('splash');
      picked.add(b.plays[n].sound);
    }
    for (var i = 1; i < picked.length; i++) {
      expect(picked[i], isNot(picked[i - 1]));
    }
  });

  test('панорама: 0 -> -0,8, ширина -> +0,8, null -> 0', () {
    s.play('stone', x: 0);
    s.play('stone', x: 48);
    s.play('stone');
    s.play('stone', x: 24);
    expect(b.plays[0].pan, closeTo(-0.8, 1e-9));
    expect(b.plays[1].pan, closeTo(0.8, 1e-9));
    expect(b.plays[2].pan, 0);
    expect(b.plays[3].pan, closeTo(0, 1e-9));
    s.play('stone', x: 30, power: 1);
    expect(b.plays.last.pan, closeTo(0.8 * (30 / 48 * 2 - 1), 1e-9));
  });

  test('хвост: громкость сухой × wet × (1 + 0,5·off), pan 0, общая скорость', () {
    // у «splash» не у всех вариантов есть хвост — крутим, пока не выпадет вариант с ним
    for (var i = 0; i < 20 && b.plays.length < 2; i++) {
      now += 1;
      b.plays.clear();
      s.play('splash', x: 0, power: 1);
    }
    expect(b.plays.length, 2);
    final dry = b.plays[0], tail = b.plays[1];
    expect(tail.pan, 0);
    expect(tail.speed, dry.speed);
    expect(tail.volume, closeTo(dry.volume * 0.5 * 1.5, 1e-9));
    expect(dry.paused, isFalse);
    expect(tail.paused, isFalse);
  });

  test('без wet в варианте — один голос', () {
    s.play('stone', x: 0);
    expect(b.plays.length, 1);
    expect(b.plays.single.paused, isFalse);
  });

  test('power: 0 -> p 0,05, 3 -> p 1', () {
    s.play('stone', power: 0);
    s.play('stone', power: 3);
    expect(b.plays[0].volume, closeTo(0.05, 1e-9));
    expect(b.plays[1].volume, closeTo(1, 1e-9));
  });

  test('applySettings: звук выключен — громкость 0 и play молчит', () {
    s.applySettings(sound: false, volume: 0.7);
    expect(b.globalVolume, 0);
    expect(s.muted, isTrue);
    s.play('stone');
    expect(b.plays, isEmpty);
    s.applySettings(sound: true, volume: 0.7);
    expect(b.globalVolume, 0.7);
    s.play('stone');
    expect(b.plays.length, 1);
  });

  test('срез к краю — только при supportsVoiceLowpass и off > 0', () async {
    s.play('stone', x: 24);
    expect(b.lowpassHz, isEmpty);
    s.play('stone', x: 0);
    expect(b.lowpassHz.values.single, closeTo(7000, 1e-6));
    await setUpSound(lowpass: false);
    s.play('stone', x: 0);
    expect(b.lowpassHz, isEmpty);
    expect(b.plays.length, 1);
  });

  test('образец манифеста тоже загружается', () async {
    await setUpSound(src: sample);
    s.play('shot', x: 24);
    expect(b.plays.length, 2);
    now += 0.01;
    s.play('empty');
    now += 0.01;
    s.play('empty');
    expect(b.plays.length, 3);
  });

  test('сухие варианты грузятся со срезом, хвосты — без', () {
    expect(b.lowpassLoaded, containsAll(['assets/sounds/a.ogg', 'assets/sounds/s.ogg']));
    expect(b.lowpassLoaded, isNot(contains('assets/sounds/aw.ogg')));
    expect(b.lowpassLoaded, isNot(contains('assets/sounds/l.ogg')));
  });

  test('без среза в движке ничего не грузится со срезом', () async {
    await setUpSound(lowpass: false);
    expect(b.lowpassLoaded, isEmpty);
  });

  test('выключенный звук и звук до загрузки — без голосов и без исключений', () async {
    s.applySettings(sound: false, volume: 0.7);
    s.play('stone');
    expect(b.plays, isEmpty);
    final s2 = GameSound(b, random: Random(1), clock: () => now);
    expect(() => s2.play('stone'), returnsNormally);
    expect(b.plays, isEmpty);
  });

  test('упавший второй голос: первый не остаётся на паузе, исключение не вылетает', () async {
    await setUpSound(src: _extra.replaceAll(
        '{"dry":"b.ogg","wet":null,"dur":1},{"dry":"c.ogg","wet":"cw.ogg","dur":1}', '{"dry":"a.ogg","wet":"aw.ogg","dur":1}'));
    b.failPlay = true;
    b.failPlayAfter = 1;
    now = 10;
    expect(() => s.play('splash'), returnsNormally);
    expect(b.plays.length, 1);
    expect(b.log, contains('stop ${b.plays.single.voice}'));
  });
}
