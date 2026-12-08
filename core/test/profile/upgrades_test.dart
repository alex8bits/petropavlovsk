import 'dart:convert';
import 'dart:io';

import 'package:core/src/data/io.dart';
import 'package:core/src/profile/upgrades.dart';
import 'package:core/src/text/format.dart';
import 'package:test/test.dart';

import '../support/json_equals.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

Map<String, Object?> _deepCopy(Map<String, Object?> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, Object?>;

void main() {
  final ws = loadGameData().workshop;
  final ref = _json('test/reference/workshop.json');
  final build = _json('test/reference/buildconfig.json');

  test('lerp совпадает с эталоном', () {
    for (final r in ref['lerp'] as List<Object?>) {
      final a = (r! as List<Object?>).cast<num>();
      expect(
        lerp(a[0], a[1], a[2], a[3]),
        closeTo(a[4].toDouble(), 1e-9),
        reason: 'lerp(${a.take(4).join(', ')})',
      );
    }
  });

  test('тексты значений улучшений совпадают с эталоном', () {
    final values = ref['values'] as List<Object?>;
    expect(values, isNotEmpty);
    for (final v in values) {
      final m = v! as Map<String, Object?>;
      final key = m['key']! as String;
      final l = (m['l']! as num).toInt();
      expect(
        upgradeFns[key]!.value(l),
        m['text'],
        reason: '$key уровень $l',
      );
    }
  });

  test('apply совпадает с эталоном (база krasny-yar, zero)', () {
    final base = (build['cases']! as List<Object?>)
        .cast<Map<String, Object?>>()
        .firstWhere((c) => c['level'] == 'krasny-yar' && c['profile'] == 'zero');
    final baseCfg = base['cfg']! as Map<String, Object?>;
    final applies = ref['apply'] as List<Object?>;
    expect(applies, isNotEmpty);
    for (final a in applies) {
      final m = a! as Map<String, Object?>;
      final key = m['key']! as String;
      final l = (m['l']! as num).toInt();
      final cfg = _deepCopy(baseCfg);
      upgradeFns[key]!.apply(cfg, l);
      for (final section in ['playerCannon', 'powderStore', 'fortGuns', 'rampart']) {
        expect(
          jsonDeepEquals(cfg[section], m[section], tol: 1e-9),
          isTrue,
          reason: '$key уровень $l: $section',
        );
      }
      final brick = m['brick']! as Map<String, Object?>;
      final cfgBrick = cfg['brick']! as Map<String, Object?>;
      for (final f in ['jointBreakForce', 'jointBreakTorque']) {
        expect(
          jsonDeepEquals(cfgBrick[f], brick[f], tol: 1e-9),
          isTrue,
          reason: '$key уровень $l: brick.$f',
        );
      }
    }
  });

  test('checkUpgradeFns на реальной выгрузке не бросает', () {
    expect(() => checkUpgradeFns(ws), returnsNormally);
  });

  test('upgradeLevel: отсутствие и выход за пределы', () {
    final up = ws.upgrades.firstWhere((u) => u.key == 'accuracy');
    expect(upgradeLevel(up, const {}), 0);
    expect(upgradeLevel(up, const {'upgrades': {'accuracy': 3}}), 3);
    expect(upgradeLevel(up, const {'upgrades': {'accuracy': 99}}), up.maxLevel);
    expect(upgradeLevel(up, const {'upgrades': {'accuracy': -2}}), 0);
  });
}
