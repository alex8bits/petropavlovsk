import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/render/bake/sprites_bake.dart';

void _check(List<Uint8List> set, List sprites, int w, int h, String name) {
  expect(set.length, sprites.length, reason: name);
  for (final s in sprites) {
    final v = s['variant'] as int, d = set[v];
    expect(s['width'], w);
    expect(s['height'], h);
    expect(d.length, w * h * 4, reason: name);
    var sum = 0;
    for (final b in d) {
      sum += b;
    }
    final ref = (s['sum'] as num).toDouble();
    expect((sum - ref).abs() / ref, lessThan(1e-4), reason: '$name #$v sum $sum vs $ref');
    for (final p in s['samples'] as List) {
      final k = ((p['y'] as int) * w + (p['x'] as int)) * 4, rgba = p['rgba'] as List;
      for (var c = 0; c < 4; c++) {
        expect((d[k + c] - (rgba[c] as int)).abs(), lessThanOrEqualTo(1), reason: '$name #$v (${p['x']},${p['y']}) c$c');
      }
    }
  }
}

void main() {
  final ref = jsonDecode(File('test/reference/art/sprites.json').readAsStringSync()) as Map<String, dynamic>;

  test('puffSet совпадает с вебом', () {
    for (final e in ref['puffs'] as List) {
      final color = [for (final c in e['color'] as List) (c as num).toDouble()];
      _check(puffSet(color), e['sprites'] as List, puffSize, puffSize, 'puff $color');
    }
  });

  test('flameSet совпадает с вебом', () {
    final sw = Stopwatch()..start();
    final set = flameSet();
    sw.stop();
    // ignore: avoid_print
    print('flameSet: ${sw.elapsedMilliseconds} мс');
    _check(set, ref['flames'] as List, flameW, flameH, 'flame');
  });

  test('ключ цвета и список цветов дыма', () {
    expect(puffKey([228, 226, 218]), '28,28,27');
    expect(smokeColors.length, 7);
  });
}
