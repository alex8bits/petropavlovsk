import 'dart:convert';
import 'dart:io';

import 'package:core/src/data/game_data.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

import '../support/json_equals.dart';

const _dir = 'assets/data';
const _names = [
  'config.json', 'batteries.json', 'levels.json', //
  'campaign.json', 'workshop.json', 'meta.json',
];

Map<String, String> _files() => {
      for (final n in _names) n: File('$_dir/$n').readAsStringSync(),
    };

// Ответы Levels.isChapterStart из веба (node tools/node-env.js).
const _chapterStart = {
  'training': true,
  'steamer': false,
  'squadron-enters': true,
  'signal-holds': true,
  'krasny-yar': false,
  'isthmus-feint': false,
  'aurora-defence': false,
  'koshka-stands': false,
  'second-feint': true,
  'fog-krasny-yar': false,
  'battery-7': false,
  'deadly-battery': false,
};

void main() {
  final data = loadGameData();

  test('загрузка и состав', () {
    expect(data.levels.list.map((l) => l.id).toList(), _chapterStart.keys.toList());
    expect(data.batteries.length, 6);
    expect([for (final k in [1, 2, 3, 4]) data.chapters[k]!.stars], [0, 2, 4, 10]);
    expect(data.workshop.upgrades.length, 9);
    expect(data.workshop.upgrades.first.key, 'accuracy');
    expect(data.workshop.upgrades.last.key, 'rampart');
    expect(data.workshop.ammo.keys.toList(), ['bomb', 'heavy', 'hot']);
    expect(data.epilogue.paragraphs, isNotEmpty);
  });

  test('next / prev / last', () {
    final t = data.levels.get('training')!;
    expect(data.levels.next(t)!.id, 'steamer');
    expect(data.levels.prev(t), isNull);
    expect(data.levels.last()!.id, 'deadly-battery');
    expect(data.levels.get('нет'), isNull);
  });

  test('isChapterStart как в вебе', () {
    for (final l in data.levels.list) {
      expect(data.levels.isChapterStart(l), _chapterStart[l.id], reason: l.id);
    }
  });

  test('бой у ковша', () {
    final l = data.levels.get('aurora-defence')!;
    expect(data.levels.batteryOf(l).id, 'aurora');
    expect(l.win.type, 'survive');
    expect(l.win.time, 60);
    expect(l.stars.allies, true);
  });

  test('обучение: функции — FnRef', () {
    final l = data.levels.get('training')!;
    final raw = (jsonDecode(File('$_dir/levels.json').readAsStringSync())
        as List<Object?>).cast<Map<String, Object?>>()
        .firstWhere((e) => e['id'] == 'training');
    final steps = raw['tutorial']! as List<Object?>;
    expect(l.tutorial.length, steps.length);
    var fns = 0;
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i]! as Map<String, Object?>;
      final t = l.tutorial[i];
      for (final f in ['when', 'done', 'text']) {
        if (s[f] is Map) {
          final ref = {'when': t.when, 'done': t.done, 'text': t.textFn}[f];
          expect(ref, isNotNull);
          expect(ref!.id, 'level/training/tutorial/$i/${f == 'text' ? 'text' : f}');
          fns++;
        }
      }
      if (s['text'] is String) expect(t.text, s['text']);
    }
    expect(fns, greaterThan(0));
  });

  test('toJson возвращает исходные карты', () {
    final levels = (jsonDecode(File('$_dir/levels.json').readAsStringSync())
        as List<Object?>).cast<Map<String, Object?>>();
    var n = 0;
    for (final lj in levels) {
      final l = data.levels.get(lj['id']! as String)!;
      final fl = lj['fleet']! as List<Object?>;
      for (var i = 0; i < fl.length; i++) {
        expect(jsonDeepEquals(l.fleet[i].toJson(), fl[i]), isTrue, reason: '${l.id} #$i');
        n++;
      }
    }
    final bats = jsonDecode(File('$_dir/batteries.json').readAsStringSync())
        as Map<String, Object?>;
    for (final e in bats.entries) {
      final cfg = (e.value! as Map<String, Object?>)['config']! as Map<String, Object?>;
      final raw = (cfg['allies'] as List<Object?>?) ?? const [];
      final parsed = data.batteries[e.key]!.allies;
      expect(parsed.length, raw.length);
      for (var i = 0; i < raw.length; i++) {
        expect(jsonDeepEquals(parsed[i].toJson(), raw[i]), isTrue, reason: e.key);
        n++;
      }
    }
    expect(n, greaterThan(30));
  });

  test('jsonDeepEquals', () {
    expect(jsonDeepEquals({'a': 1, 'b': [1, 2]}, {'b': [1.0, 2.0], 'a': 1.0}), isTrue);
    expect(jsonDeepEquals([1, 2], [2, 1]), isFalse);
    expect(jsonDeepEquals(1.0, 1.05, tol: 0.1), isTrue);
    expect(jsonDeepEquals({'a': 1}, {'a': 1, 'b': 2}), isFalse);
  });

  group('испорченные данные', () {
    Map<String, String> withLevel(void Function(Map<String, Object?>) edit) {
      final f = _files();
      final ls = (jsonDecode(f['levels.json']!) as List<Object?>).cast<Map<String, Object?>>();
      edit(ls.first);
      f['levels.json'] = jsonEncode(ls);
      return f;
    }

    test('неизвестная батарея', () {
      expect(() => GameData.parse(withLevel((l) => l['battery'] = 'nope')),
          throwsA(isA<FormatException>().having((e) => e.message, 'id', contains('training'))));
    });

    test('survive без time', () {
      expect(() => GameData.parse(withLevel((l) => l['win'] = {'type': 'survive'})),
          throwsFormatException);
    });

    test('исходные данные разбираются', () {
      expect(GameData.parse(_files()).levels.list.length, 12);
    });
  });
}
