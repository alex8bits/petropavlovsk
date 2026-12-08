import 'dart:convert';
import 'dart:io';

import 'package:core/src/config/build_config.dart';
import 'package:core/src/config/game_config.dart';
import 'package:core/src/config/merge.dart';
import 'package:core/src/data/io.dart';
import 'package:core/src/physics/physics_config.dart';
import 'package:test/test.dart';

import '../support/json_equals.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

void main() {
  final data = loadGameData();
  final ref = _json('test/reference/buildconfig.json');
  final profiles = (ref['profiles']! as Map).cast<String, Map<String, Object?>>();
  final cases = (ref['cases']! as List).cast<Map<String, Object?>>();

  group('deepMerge', () {
    test('массив заменяется целиком', () {
      final dst = <String, Object?>{'a': [1, 2, 3]};
      deepMerge(dst, {'a': [9]});
      expect(dst['a'], [9]);
    });

    test('null заменяет, вложенная карта сливается', () {
      final dst = <String, Object?>{
        'a': {'x': 1, 'y': 2},
        'b': {'z': 1},
      };
      deepMerge(dst, {
        'a': {'y': 5, 'w': 7},
        'b': null,
      });
      expect(dst, {
        'a': {'x': 1, 'y': 5, 'w': 7},
        'b': null,
      });
    });

    test('карта поверх не-карты заменяет; null-источник — ничего', () {
      final dst = <String, Object?>{'a': 1, 'n': null};
      deepMerge(dst, {'a': {'k': 1}, 'n': {'k': 2}});
      expect(dst, {'a': {'k': 1}, 'n': {'k': 2}});
      deepMerge(dst, null);
      expect(dst.length, 2);
    });

    test('источник не меняется после слияния', () {
      final src = <String, Object?>{
        'a': {'x': [1, 2]},
        'l': [1],
      };
      final dst = <String, Object?>{};
      deepMerge(dst, src);
      (dst['a']! as Map)['x'] = 0;
      ((dst['l']!) as List).add(5);
      deepMerge(dst, {'a': {'q': 1}});
      expect(src, {
        'a': {'x': [1, 2]},
        'l': [1],
      });
    });
  });

  group('buildConfigMap', () {
    test('36 случаев эталона совпадают с JS до 1e-9', () {
      expect(cases.length, 36);
      for (final c in cases) {
        final level = data.levels.get(c['level']! as String)!;
        final profile = profiles[c['profile']]!;
        final got = buildConfigMap(data, level, profile);
        final diff = firstDiff(got, c['cfg'], tol: 1e-9);
        expect(diff, isNull, reason: '${c['level']} / ${c['profile']}');
      }
    });

    test('GameConfig.fromJson(...).toJson() без потерь', () {
      for (final c in cases) {
        final level = data.levels.get(c['level']! as String)!;
        final m = buildConfigMap(data, level, profiles[c['profile']]!);
        final back = GameConfig.fromJson(m).toJson();
        expect(firstDiff(back, m), isNull, reason: '${c['level']} / ${c['profile']}');
      }
    });

    test('baseConfig не мутируется', () {
      final before = jsonEncode(data.baseConfig);
      buildConfigMap(data, data.levels.last()!, profiles['max']!);
      expect(jsonEncode(data.baseConfig), before);
    });

    test('config.json без слияния разбирается и возвращается без потерь', () {
      final m = jsonClone(data.baseConfig)! as Map<String, Object?>;
      m['fleet'] = <Object?>[];
      m['win'] = {'type': 'sinkAll'};
      expect(firstDiff(GameConfig.fromJson(m).toJson(), m), isNull);
    });
  });

  group('профили', () {
    test('freshProfileMap равен profiles.zero', () {
      expect(firstDiff(freshProfileMap(), profiles['zero']), isNull);
    });
    test('maxedProfileMap равен profiles.max', () {
      expect(firstDiff(maxedProfileMap(data.workshop), profiles['max']), isNull);
    });
  });

  test('physicsConfigOf(krasny-yar) равен basePhysicsConfig', () {
    // Бой krasny-yar — на батарее с базовыми волнами и гравитацией; проверено равенством ниже.
    final cfg = buildConfig(data, data.levels.get('krasny-yar')!, freshProfileMap());
    final p = physicsConfigOf(cfg);
    final b = basePhysicsConfig;
    expect(p.gravity, b.gravity);
    final w = p.water, bw = b.water;
    expect([w.level, w.seabedY, w.density, w.drag, w.dragX, w.angularDrag],
        [bw.level, bw.seabedY, bw.density, bw.drag, bw.dragX, bw.angularDrag]);
    expect(w.waves.length, bw.waves.length);
    for (var i = 0; i < w.waves.length; i++) {
      expect([w.waves[i].a, w.waves[i].len, w.waves[i].speed],
          [bw.waves[i].a, bw.waves[i].len, bw.waves[i].speed]);
    }
    for (final pair in [(p.brick.stone, b.brick.stone), (p.brick.wood, b.brick.wood)]) {
      expect([pair.$1.w, pair.$1.h, pair.$1.density, pair.$1.hp, pair.$1.friction],
          [pair.$2.w, pair.$2.h, pair.$2.density, pair.$2.hp, pair.$2.friction]);
    }
    expect(p.brick.jointBreakForce, b.brick.jointBreakForce);
    expect(p.brick.jointBreakTorque, b.brick.jointBreakTorque);
  });

  test('неизвестный ключ раздела — FormatException с путём', () {
    final m = jsonClone(data.baseConfig)! as Map<String, Object?>;
    (m['world']! as Map<String, Object?>)['foo'] = 1;
    m['fleet'] = <Object?>[];
    m['win'] = {'type': 'sinkAll'};
    expect(
      () => GameConfig.fromJson(m),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('world.foo'))),
    );
  });

  test('неизвестный ключ верхнего уровня — FormatException', () {
    final m = jsonClone(data.baseConfig)! as Map<String, Object?>;
    m['bar'] = 1;
    expect(() => GameConfig.fromJson(m), throwsFormatException);
  });
}
