import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petropavlovsk/render/bake/noise.dart' as nz;

Map<String, dynamic> _load() =>
    jsonDecode(File('test/reference/art/noise.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  final ref = _load();

  test('hash2 совпадает с вебом точно', () {
    final list = ref['hash2'] as List;
    expect(list, isNotEmpty);
    for (final e in list) {
      expect(nz.hash2(e['i'] as int, e['j'] as int, e['seed'] as int), (e['v'] as num).toDouble(), reason: '$e');
    }
  });

  test('vnoise совпадает до 1e-12', () {
    for (final e in ref['vnoise'] as List) {
      final v = nz.vnoise((e['x'] as num).toDouble(), (e['y'] as num).toDouble(), e['P'] as int, e['seed'] as int);
      expect(v, closeTo((e['v'] as num).toDouble(), 1e-12), reason: '$e');
    }
  });

  test('fbm совпадает до 1e-12', () {
    for (final e in ref['fbm'] as List) {
      final v = nz.fbm((e['x'] as num).toDouble(), (e['y'] as num).toDouble(), e['P'] as int, e['seed'] as int,
          e['oct'] as int);
      expect(v, closeTo((e['v'] as num).toDouble(), 1e-12), reason: '$e');
    }
  });

  test('cell совпадает до 1e-12', () {
    for (final e in ref['cell'] as List) {
      final c = nz.cell((e['x'] as num).toDouble(), (e['y'] as num).toDouble(), e['seed'] as int);
      expect(c.d1, closeTo((e['d1'] as num).toDouble(), 1e-12), reason: '$e');
      expect(c.d2, closeTo((e['d2'] as num).toDouble(), 1e-12), reason: '$e');
      expect(c.id, (e['id'] as num).toDouble(), reason: '$e');
    }
  });

  test('seedOf совпадает точно', () {
    final list = ref['seedOf'] as List;
    expect(list.length, greaterThan(12));
    for (final e in list) {
      expect(nz.seedOf(e['id'] as String), e['v'] as int, reason: '$e');
    }
  });
}
