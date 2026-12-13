import 'dart:convert';
import 'dart:io';

import 'package:core/src/text/format.dart';
import 'package:test/test.dart';

Map<String, Object?> _ref() =>
    jsonDecode(File('test/reference/workshop.json').readAsStringSync())
        as Map<String, Object?>;

void main() {
  final ref = _ref();

  test('fmtNum совпадает с эталоном (включая ничьи округления)', () {
    final rows = ref['fmtNum']! as List<Object?>;
    expect(rows, isNotEmpty);
    for (final r in rows) {
      final a = r! as List<Object?>;
      expect(
        fmtNum(a[0]! as num, (a[1]! as num).toInt()),
        a[2],
        reason: 'fmtNum(${a[0]}, ${a[1]})',
      );
    }
  });

  test('plural совпадает с эталоном', () {
    final rows = ref['plural']! as List<Object?>;
    expect(rows, isNotEmpty);
    for (final r in rows) {
      final a = r! as List<Object?>;
      final n = (a[0]! as num).toInt();
      expect(plural(n, 'корабль', 'корабля', 'кораблей'), a[1], reason: 'plural($n)');
    }
  });

  test('jsRound — как Math.round (половина вверх)', () {
    expect(jsRound(2.5), 3);
    expect(jsRound(-2.5), -2);
    expect(jsRound(2.4), 2);
    expect(jsRound(-2.6), -3);
    expect(jsRound(0), 0);
  });

  test('fmtNum: хвостовые нули, минус-ноль, запятая', () {
    expect(fmtNum(2.5), '2,5');
    expect(fmtNum(12, 2), '12');
    expect(fmtNum(-0.04), '0');
    expect(fmtNum(-0.04, 2), '-0,04');
  });

  test('lerp: крайние значения точны', () {
    expect(lerp(2.5, 1.0, 0, 5), 2.5);
    expect(lerp(2.5, 1.0, 5, 5), 1.0);
  });

  test('fmtTime и rub: границы', () {
    expect(fmtTime(0), '0:00');
    expect(fmtTime(59.9), '0:59');
    expect(fmtTime(3599), '59:59');
    expect(rub(999), '999 руб.');
    expect(rub(1000), '1\u00a0000 руб.');
    expect(rub(1234567.0), '1\u00a0234\u00a0567 руб.');
  });

  test('jsNum: целые без дробной части', () {
    expect(jsNum(50.0), '50');
    expect(jsNum(5.5), '5.5');
  });
}
