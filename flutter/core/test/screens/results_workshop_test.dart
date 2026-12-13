import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

import '../support/json_equals.dart';

Map<String, Object?> _ref() =>
    jsonDecode(File('test/reference/screens.json').readAsStringSync()) as Map<String, Object?>;

Object? _norm(Object? v) => jsonDecode(jsonEncode(v));

void _same(Object? actual, Object? expected, String what) {
  final diff = firstDiff(_norm(actual), expected);
  expect(diff, isNull, reason: '$what: $diff');
}

Map<String, int> _types(Object? v) =>
    {for (final e in (v! as Map<String, Object?>).entries) e.key: (e.value! as num).toInt()};

BattleResults _res(Map<String, Object?> j) => BattleResults(
      win: j['win']! as bool,
      message: j['message']! as String,
      sunk: (j['sunk']! as num).toInt(),
      total: (j['total']! as num).toInt(),
      sunkTypes: _types(j['sunkTypes']),
      routed: (j['routed']! as num).toInt(),
      routedTypes: _types(j['routedTypes']),
      shots: (j['shots']! as num).toInt(),
      hits: (j['hits']! as num).toInt(),
      accuracy: (j['accuracy']! as num).toDouble(),
      powderSpent: (j['powderSpent']! as num).toInt(),
      integrity: (j['integrity'] as num?)?.toDouble(),
      time: (j['time']! as num).toDouble(),
      alliesAfloat: (j['alliesAfloat']! as num).toInt(),
      alliesTotal: (j['alliesTotal']! as num).toInt(),
      stars: [for (final s in j['stars']! as List<Object?>) s == true],
    );

List<Object?> _buttons(ResultsView v) => [
      for (final b in v.buttons)
        {'act': b.act, 'id': b.id, 'text': b.text, 'primary': b.primary, 'disabled': false},
    ];

void _check(ResultsView v, Map<String, Object?> out, String name) {
  _same(v.h2, out['h2'], '$name h2');
  _same(v.sub, out['sub'], '$name sub');
  _same(v.note, out['note'], '$name note');
  _same([for (final c in v.conds) '★ ${c.text}'], out['conds'], '$name conds');
  _same([for (final r in v.rows) [r.$1, r.$2]], out['dl'], '$name dl');
  _same(v.allStars == null ? null : '${UiText.starsAllAttempts} ${v.allStars!.map((_) => '★').join(' ')}',
      out['recordNote'], '$name recordNote');
  _same(_buttons(v), out['buttons'], '$name buttons');
}

void main() {
  final game = loadGameData();
  final ref = _ref();
  final profiles = ref['profiles']! as Map<String, Object?>;
  final byProfile = ref['byProfile']! as Map<String, Object?>;
  final results = (ref['results']! as List<Object?>).cast<Map<String, Object?>>();

  Profile profileOf(Object? data) => Profile(game, MemoryStorage())..data = _norm(data)! as Map<String, Object?>;

  group('итоги', () {
    for (final c in results) {
      final name = c['name']! as String;
      final input = c['input']! as Map<String, Object?>;
      final out = c['out']! as Map<String, Object?>;
      final level = game.levels.get(input['levelId']! as String)!;
      final res = _res(input['res']! as Map<String, Object?>);

      test('$name: модель из record/reward эталона', () {
        final p = profileOf(input['profile']);
        final unlocked = input['unlocked'] as String?;
        final v = ResultsView.of(
          game,
          p,
          ResultsParams(
            level: level,
            res: res,
            record: input['record']! as Map<String, Object?>,
            reward: input['reward']! as Map<String, Object?>,
            unlocked: unlocked == null ? null : game.levels.get(unlocked),
            finished: input['finished']! as bool,
          ),
        );
        _check(v, out, name);
        expect(v.noteKind, out['note'] == null ? null : (v.finished || out['note'].toString().startsWith('Открыта') ? 'win' : 'gate'));
      });

      test('$name: ResultsParams.record даёт те же record/reward/unlocked/finished', () {
        final p = profileOf(input['profileBefore']);
        final r = ResultsParams.record(game, p, level, res);
        _same(r.record, input['record'], '$name record');
        _same(r.reward, input['reward'], '$name reward');
        expect(r.unlocked?.id, input['unlocked']);
        expect(r.finished, input['finished']);
        _same(p.data, input['profile'], '$name profile');
        _check(ResultsView.of(game, p, r), out, name);
      });
    }

    test('preview не меняет профиль', () {
      final c = results.first;
      final input = c['input']! as Map<String, Object?>;
      final p = profileOf(input['profileBefore']);
      final level = game.levels.get(input['levelId']! as String)!;
      final r = ResultsParams.preview(game, p, level, _res(input['res']! as Map<String, Object?>));
      _same(r.reward, input['reward'], 'reward');
      _same(p.data, input['profileBefore'], 'profile');
    });
  });

  group('мастерская', () {
    for (final pname in byProfile.keys) {
      test('профиль $pname', () {
        final e = (byProfile[pname]! as Map<String, Object?>)['workshop']! as Map<String, Object?>;
        final p = profileOf(profiles[pname]);
        final v = WorkshopView.of(game, p);
        expect(v.intro, e['intro']);
        expect(v.section, isNull);
        expect(v.backLevel, isNull);
        expect(v.treasury, rub(p.treasury));
        expect(v.starsTotal, p.totalStars());
        _same([
          for (final s in v.sections)
            {
              'key': s.key,
              'name': s.name,
              'note': s.note,
              'pct': s.pct,
              'foot': s.badge == null ? s.foot : '${s.foot} ${s.badge}',
            },
        ], e['sections'], '$pname sections');
        final rows = e['rows']! as Map<String, Object?>;
        for (final s in v.sections) {
          final w = WorkshopView.of(game, p, section: s.key).section!;
          expect(w.key, s.key);
          final got = <Object?>[
            for (final u in w.upgrades)
              {
                'name': u.name,
                'now': u.now,
                'next': u.next,
                'hint': u.hint,
                'price': u.price,
                'canBuy': u.ok,
                'why': u.why,
                'maxed': u.maxed,
                'have': null,
              },
            for (final a in w.ammo)
              {
                'name': a.name,
                'now': null,
                'next': null,
                'hint': a.hint,
                'price': a.price,
                'canBuy': a.ok,
                'why': a.why,
                'maxed': a.maxed,
                'have': a.have,
              },
          ];
          _same(got, rows[s.key], '$pname rows.${s.key}');
        }
      });
    }

    test('back задаёт возврат к бою', () {
      final p = profileOf(profiles['zero']);
      final v = WorkshopView.of(game, p, back: 'training');
      final l = game.levels.get('training')!;
      expect(v.backLevel?.id, 'training');
      expect(v.backLabel, UiText.backToBattle(l.n, l.title));
      expect(WorkshopView.of(game, p, back: 'нет такого').backLevel, isNull);
    });
  });
}
