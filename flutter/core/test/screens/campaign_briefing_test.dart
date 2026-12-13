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

void main() {
  final game = loadGameData();
  final ref = _ref();
  final byProfile = ref['byProfile']! as Map<String, Object?>;
  final profiles = ref['profiles']! as Map<String, Object?>;

  test('fmtTime и rub совпадают с эталоном', () {
    for (final r in ref['fmtTime']! as List<Object?>) {
      final a = r! as List<Object?>;
      expect(fmtTime(a[0]! as num), a[1], reason: 'fmtTime(${a[0]})');
    }
    for (final r in ref['rub']! as List<Object?>) {
      final a = r! as List<Object?>;
      expect(rub(a[0]! as num), a[1], reason: 'rub(${a[0]})');
    }
  });

  test('starConditions и fleet совпадают по всем уровням', () {
    final conds = ref['starConditions']! as Map<String, Object?>;
    final fleet = ref['fleet']! as Map<String, Object?>;
    expect(conds.length, game.levels.list.length);
    for (final l in game.levels.list) {
      expect(starConditions(l), conds[l.id], reason: 'starConditions ${l.id}');
      expect([for (final f in fleetLines(game, l)) f.plain], fleet[l.id], reason: 'fleet ${l.id}');
    }
  });

  for (final pname in byProfile.keys) {
    test('экраны для профиля $pname совпадают с эталоном', () {
      final e = byProfile[pname]! as Map<String, Object?>;
      final p = Profile(game, MemoryStorage())
        ..data = _norm(profiles[pname]) as Map<String, Object?>;

      expect(nextToPlay(game, p)?.id, e['nextToPlay'], reason: 'nextToPlay');

      final menu = e['menu']! as Map<String, Object?>;
      final mv = MenuView.of(game, p);
      expect(mv.note, menu['note'], reason: 'menu.note');
      expect(mv.hasProgress, menu['note'] != null);

      final map = e['map']! as Map<String, Object?>;
      final cv = CampaignView.of(game, p);
      _same([for (final c in cv.chapters) {'title': c.plainTitle}], map['chapters'], 'map.chapters');
      _same([
        for (final c in cv.chapters)
          for (final r in c.rows)
            {
              'id': r.locked ? null : r.id,
              'n': r.n,
              'title': r.title,
              'sub': r.sub,
              'stars': r.stars,
              'locked': r.locked,
              'next': r.next,
            },
      ], map['rows'], 'map.rows');
      _same([
        for (final pt in cv.points)
          {'battery': pt.battery, 'cls': pt.cls, 'label': pt.label, 'nums': pt.nums},
      ], map['points'], 'map.points');
      expect(cv.winNote, map['winNote'], reason: 'map.winNote');
      final nextBtn = (map['buttons']! as List<Object?>).first! as Map<String, Object?>;
      expect(cv.nextLabel, nextBtn['act'] == 'briefing' ? nextBtn['text'] : null);

      final brief = e['briefing']! as Map<String, Object?>;
      for (final l in game.levels.list) {
        final b = brief[l.id]! as Map<String, Object?>;
        final v = BriefingView.of(game, p, l);
        _same(v.sub, b['sub'], 'briefing.${l.id}.sub');
        _same(v.title, b['title'], 'briefing.${l.id}.title');
        _same(v.history, b['history'], 'briefing.${l.id}.history');
        _same(v.briefing, b['briefing'], 'briefing.${l.id}.briefing');
        _same([for (final r in v.rows) [r.label, BriefingView.plainDd(r)]], b['dl'],
            'briefing.${l.id}.dl');
        _same([for (final c in v.conds) '★ ${c.text}'], b['conds'], 'briefing.${l.id}.conds');
        final savedStars = (((_norm(profiles[pname])! as Map<String, Object?>)['levels']!
                as Map<String, Object?>)[l.id] as Map<String, Object?>?)?['stars'] as List<Object?>?;
        _same([for (final c in v.conds) c.star],
            [for (var i = 0; i < v.conds.length; i++) savedStars != null && i < savedStars.length && savedStars[i] == true],
            'briefing.${l.id}.conds.star');
        _same(v.rows.map((r) => r.spot).whereType<String>().firstOrNull, b['spot'],
            'briefing.${l.id}.spot');
        _same([
          for (final x in v.buttons)
            {'act': x.act, 'id': x.id, 'text': x.text, 'primary': x.primary, 'disabled': false},
        ], b['buttons'], 'briefing.${l.id}.buttons');
      }
    });
  }

  test('MapPoint.side/x/y совпадают с данными батарей', () {
    final p = Profile(game, MemoryStorage())..data = _norm(profiles['zero']) as Map<String, Object?>;
    final pts = CampaignView.of(game, p).points;
    expect(pts.length, game.batteries.length);
    for (final pt in pts) {
      final b = game.batteries[pt.battery]!;
      expect(pt.x, b.mapX, reason: '${pt.battery}.x');
      expect(pt.y, b.mapY, reason: '${pt.battery}.y');
      final side = (b.mapSide != null && b.mapSide!.isNotEmpty)
          ? b.mapSide
          : (b.mapX < 300 ? 'left' : 'right');
      expect(pt.side, side, reason: '${pt.battery}.side');
    }
  });

  group('tapTarget', () {
    Profile prof(String name) => Profile(game, MemoryStorage())
      ..data = _norm(profiles[name]) as Map<String, Object?>;

    test('zero: signal → training, koshka → null', () {
      final p = prof('zero');
      expect(tapTarget(game, p, 'signal')?.id, 'training');
      expect(tapTarget(game, p, 'koshka'), isNull);
    });

    test('max: бой с наибольшим n на батарее', () {
      final p = prof('max');
      final byN = game.levels.list.where((l) => l.battery == 'signal').toList()
        ..sort((a, b) => b.n.compareTo(a.n));
      expect(tapTarget(game, p, 'signal')?.id, byN.first.id);
    });

    test('mid: первый невыигранный открытый бой батареи', () {
      expect(tapTarget(game, prof('mid'), 'signal')?.id, 'signal-holds');
    });
  });
}
