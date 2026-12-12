import 'dart:convert';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/audio/ambient.dart';
import 'package:petropavlovsk/audio/game_sound.dart';
import 'package:petropavlovsk/audio/sound_manifest.dart';

import 'fake_backend.dart';
import 'manifest_test.dart' show sample;

void main() {
  final def = SoundManifest.fromJson(json.decode(sample) as Map).ambient;

  test('levelFor: сумма амплитуд 0,4 -> 1, на паузе 0,6', () {
    final waves = [const WaveCfg(0.15, 10, 1), const WaveCfg(0.25, 5, 1)];
    expect(Ambient.levelFor(waves, true, def), closeTo(1, 1e-9));
    expect(Ambient.levelFor(waves, false, def), closeTo(0.6, 1e-9));
  });

  test('start: две петли с нулевой громкостью; update — k не больше 1,6', () async {
    final b = FakeAudioBackend();
    final s = GameSound(b, random: Random(1), clock: () => 0);
    await s.load(SoundManifest.fromJson(json.decode(sample) as Map), 'assets/sounds/');
    final a = Ambient();
    await a.start(s);
    final loops = b.plays.where((p) => p.loop).toList();
    expect(loops.length, 2);
    expect(loops.every((p) => p.volume == 0), isTrue);

    const ph = 3.0;
    final swell = 0.55 + 0.45 * sin(0.9 * ph) * sin(0.37 * ph + 1);
    a.update(phase: ph, level: 5);
    expect(b.fades[loops[0].voice], closeTo(0.11 * 1.6 * (0.6 + 0.4 * swell), 1e-9));
    expect(b.fades[loops[1].voice], closeTo(0.035 * 1.6 * swell * swell, 1e-9));
    a.update(phase: ph, level: 0.5);
    expect(b.fades[loops[0].voice], closeTo(0.11 * 0.5 * (0.6 + 0.4 * swell), 1e-9));
  });
}
