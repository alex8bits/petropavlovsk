import 'dart:convert';
import 'dart:io';

import 'package:core/src/data/game_data.dart';
import 'package:core/src/data/io.dart';
import 'package:core/src/profile/profile.dart';
import 'package:core/src/profile/storage.dart';
import 'package:test/test.dart';

import '../support/json_equals.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

/// Путь первого расхождения (для сообщения об ошибке).
String _diffPath(Object? a, Object? b, [String path = r'$']) {
  if (a is Map && b is Map) {
    for (final k in {...a.keys, ...b.keys}) {
      if (!a.containsKey(k) || !b.containsKey(k)) return '$path.$k';
      final d = _diffPath(a[k], b[k], '$path.$k');
      if (d.isNotEmpty) return d;
    }
    return '';
  }
  if (a is List && b is List) {
    if (a.length != b.length) return '$path.length';
    for (var i = 0; i < a.length; i++) {
      final d = _diffPath(a[i], b[i], '$path[$i]');
      if (d.isNotEmpty) return d;
    }
    return '';
  }
  return jsonDeepEquals(a, b) ? '' : path;
}

Object? _norm(Object? v) => jsonDecode(jsonEncode(v));

void main() {
  final GameData game = loadGameData();
  final ref = _json('test/reference/profile.json');

  Profile make([Storage? s, List<String>? warns]) =>
      Profile(game, s ?? MemoryStorage(), onWarn: warns?.add);

  test('сценарий эталона: ops', () {
    final p = make()..reset();
    final ops = ref['ops']! as List<Object?>;
    expect(ops, isNotEmpty);
    for (var i = 0; i < ops.length; i++) {
      final o = ops[i]! as Map<String, Object?>;
      final op = o['op']! as String;
      final args = o['args']! as Map<String, Object?>;
      final level = args['level'] is String ? game.levels.get(args['level']! as String) : null;
      Object? ret;
      switch (op) {
        case 'totalStars':
          ret = p.totalStars();
        case 'hasProgress':
          ret = p.hasProgress();
        case 'campaignDone':
          ret = p.campaignDone();
        case 'isUnlocked':
          ret = p.isUnlocked(level!);
        case 'starsMissing':
          ret = p.starsMissing(level!);
        case 'upgradeStatus':
          ret = p.upgradeStatus(args['key']! as String);
        case 'ammoStatus':
          ret = p.ammoStatus(args['type']! as String);
        case 'recordResult':
          final r = p.recordResult(
              level!, BattleResult.fromJson(args['res']! as Map<String, Object?>));
          ret = {'record': r.record, 'reward': r.reward};
        case 'buyUpgrade':
          ret = p.buyUpgrade(args['key']! as String);
        case 'buyAmmo':
          ret = p.buyAmmo(args['type']! as String);
        case 'spendAmmo':
          p.spendAmmo(args['type']! as String);
        case 'setFortSpot':
          p.setFortSpot(args['spot']! as String);
        case 'maxed':
          ret = p.maxed();
        default:
          fail('неизвестная операция $op (#$i)');
      }
      ret = _norm(ret);
      final data = _norm(p.data);
      expect(jsonDeepEquals(ret, o['ret']), isTrue,
          reason: '#$i $op ${jsonEncode(args)}: ret ${_diffPath(ret, o['ret'])}\n'
              '$ret\n${o['ret']}');
      expect(jsonDeepEquals(data, o['data']), isTrue,
          reason: '#$i $op ${jsonEncode(args)}: data ${_diffPath(data, o['data'])}');
    }
  });

  test('сценарий эталона: rewardFor', () {
    final list = ref['rewardFor']! as List<Object?>;
    expect(list, isNotEmpty);
    final p = make()..reset();
    for (var i = 0; i < list.length; i++) {
      final c = list[i]! as Map<String, Object?>;
      final ret = _norm(p.rewardFor(
          c['record']! as Map<String, Object?>,
          BattleResult.fromJson(c['res']! as Map<String, Object?>)));
      expect(jsonDeepEquals(ret, c['ret']), isTrue, reason: 'rewardFor #$i: $ret vs ${c['ret']}');
    }
  });

  test('сценарий эталона: migrate', () {
    final list = ref['migrate']! as List<Object?>;
    expect(list, isNotEmpty);
    for (var i = 0; i < list.length; i++) {
      final c = list[i]! as Map<String, Object?>;
      final warns = <String>[];
      final ret = _norm(make(null, warns).migrate(c['raw']! as String));
      expect(jsonDeepEquals(ret, c['ret']), isTrue,
          reason: 'migrate #$i ${c['raw']}: $ret vs ${c['ret']}');
    }
  });

  test('сохранение: JSON в хранилище равен data, load даёт то же', () {
    final s = MemoryStorage();
    final p = make(s)..reset();
    p.data['treasury'] = 1000;
    expect(p.buyUpgrade('accuracy'), isTrue);
    final stored = jsonDecode(s.items[saveKey]!);
    expect(jsonDeepEquals(stored, _norm(p.data)), isTrue);
    final q = make(s)..load();
    expect(jsonDeepEquals(_norm(q.data), _norm(p.data)), isTrue);
  });

  test('сбой записи: предупреждение и false', () {
    final warns = <String>[];
    final p = Profile(game, _Failing(), onWarn: warns.add)..data = make().fresh();
    expect(p.save(), isFalse);
    expect(warns, isNotEmpty);
  });

  test('повреждённое сохранение: предупреждение, свежий профиль', () {
    final warns = <String>[];
    final p = make(null, warns);
    expect(p.migrate('{bad')['version'], saveVersion);
    expect(warns, ['Сохранение повреждено — начинаем заново']);
  });
}

class _Failing implements Storage {
  @override
  String? read(String key) => null;

  @override
  bool write(String key, String value) => false;
}
