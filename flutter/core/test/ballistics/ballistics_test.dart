import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:core/src/ballistics/ballistics.dart';
import 'package:core/src/ballistics/js_math.dart';
import 'package:core/src/config/build_config.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

const _tol = 1e-9;

double _d(Object? v) => (v! as num).toDouble();
List<Object?> _l(Object? v) => v! as List<Object?>;
Map<String, Object?> _m(Object? v) => (v! as Map).cast<String, Object?>();
Vec _v(Object? v) => (x: _d(_m(v)['x']), y: _d(_m(v)['y']));

/// Расстояние в ulp между двумя double (одного знака; иначе — большое число).
int _ulps(double a, double b) {
  if (a == b) return 0;
  final bd = ByteData(8);
  int bits(double x) {
    bd.setFloat64(0, x);
    final i = bd.getInt64(0);
    return i < 0 ? -(i & 0x7fffffffffffffff) : i;
  }

  return (bits(a) - bits(b)).abs();
}

/// Максимальное отклонение по виду — для сводки.
final _maxDev = <String, double>{};
final _counts = <String, int>{};

void _dev(String kind, double a, double b) {
  final d = (a - b).abs();
  if (d >= (_maxDev[kind] ?? 0)) _maxDev[kind] = d;
}

void _count(String kind) => _counts[kind] = (_counts[kind] ?? 0) + 1;

void _close(String kind, double actual, Object? expected, String what, {double tol = _tol}) {
  final e = _d(expected);
  _dev(kind, actual, e);
  expect((actual - e).abs() <= tol, isTrue, reason: '$what: Dart $actual, JS $e');
}

void main() {
  final ref = (jsonDecode(File('test/reference/ballistics.json').readAsStringSync()) as Map)
      .cast<String, Object?>();
  final data = loadGameData();

  tearDownAll(() {
    // ignore: avoid_print
    print('Сводка баллистики (случаев / максимальное отклонение):');
    for (final k in _counts.keys) {
      // ignore: avoid_print
      print('  $k: ${_counts[k]} / ${_maxDev[k] ?? 'совпало (bool)'}');
    }
  });

  test('jsHypot — побитно с Math.hypot', () {
    for (final raw in _l(ref['hypot'])) {
      final r = _l(raw);
      final x = _d(r[0]), y = _d(r[1]), h = _d(r[2]);
      final got = jsHypot(x, y);
      _count('hypot');
      _dev('hypot', got, h);
      // -0 в эталоне записан как 0: сравнение == считает их равными
      expect(got == h, isTrue, reason: 'hypot($x, $y): Dart $got, JS $h');
      expect(_ulps(got, h), 0, reason: 'hypot($x, $y)');
    }
    expect(jsHypot(double.nan, double.infinity), double.infinity);
    expect(jsHypot(double.nan, 1).isNaN, isTrue);
    expect(jsHypot(-0.0, 0), 0);
  });

  test('trig — расхождения libm с V8 (информативно)', () {
    final trig = _m(ref['trig']);
    var sin = 0, cos = 0, tan = 0, atan2 = 0, maxUlp = 0;
    for (final raw in _l(trig['sincostan'])) {
      final r = _l(raw);
      final th = _d(r[0]);
      final us = _ulps(math.sin(th), _d(r[1]));
      final uc = _ulps(math.cos(th), _d(r[2]));
      final ut = _ulps(math.tan(th), _d(r[3]));
      if (us > 0) sin++;
      if (uc > 0) cos++;
      if (ut > 0) tan++;
      maxUlp = [maxUlp, us, uc, ut].reduce(math.max);
    }
    for (final raw in _l(trig['atan2'])) {
      final r = _l(raw);
      final u = _ulps(math.atan2(_d(r[0]), _d(r[1])), _d(r[2]));
      if (u > 0) atan2++;
      maxUlp = math.max(maxUlp, u);
    }
    // ignore: avoid_print
    print('libm против V8: sin $sin, cos $cos, tan $tan из ${_l(trig['sincostan']).length}; '
        'atan2 $atan2 из ${_l(trig['atan2']).length}; наибольшее расхождение $maxUlp ulp');
  });

  test('dragK — точно', () {
    final c = buildConfig(data, data.levels.get('training')!, freshProfileMap());
    final b = Ballistics(c, Terrain(c));
    for (final raw in _l(ref['dragK'])) {
      final r = _l(raw);
      final got = b.dragK(r[0]! as String, r[1]! as String);
      _count('dragK');
      _dev('dragK', got, _d(r[2]));
      expect(got, _d(r[2]), reason: 'dragK(${r[0]}, ${r[1]})');
    }
    expect(b.maxPowder, 5);
  });

  final terrains = _m(ref['terrains']);
  for (final name in terrains.keys) {
    final tr = _m(terrains[name]);
    final level = tr['level']! as String;
    final cases = _m(tr['cases']);

    group('рельеф $name ($level)', () {
      late Ballistics b;
      late Terrain terrain;
      setUpAll(() {
        final c = buildConfig(data, data.levels.get(level)!, freshProfileMap());
        terrain = Terrain(c);
        b = Ballistics(c, terrain);
      });

      test('groundY', () {
        for (final raw in _l(tr['groundY'])) {
          final r = _l(raw);
          _count('groundY');
          _close('groundY', terrain.groundY(_d(r[0])), r[1], 'groundY(${r[0]})', tol: 1e-12);
        }
      });

      test('flyArc', () {
        for (final raw in _l(cases['flyArc'])) {
          final e = _m(raw);
          var steps = 0;
          final samples = <List<double>>[];
          final ret = b.flyArc(_d(e['x']), _d(e['y']), _d(e['vx']), _d(e['vy']), _d(e['k']),
              (px, py, pvx, pvy, t) {
            steps++;
            if (steps % 20 == 0) samples.add([px, py, pvx, pvy, t]);
            return py < -5;
          });
          _count('flyArc');
          final what = 'flyArc ${jsonEncode([e['x'], e['y'], e['vx'], e['vy'], e['k']])}';
          expect(steps, e['steps'], reason: '$what steps');
          final er = _m(e['ret']);
          final rj = ret.toJson();
          for (final key in ['x', 'y', 'vx', 'vy', 't']) {
            _close('flyArc', rj[key]! as double, er[key], '$what ret.$key');
          }
          final es = _l(e['samples']);
          expect(samples.length, es.length, reason: '$what samples');
          for (var i = 0; i < es.length; i++) {
            final s = _l(es[i]);
            for (var j = 0; j < 5; j++) {
              _close('flyArc', samples[i][j], s[j], '$what samples[$i][$j]');
            }
          }
        }
      });

      test('solveAngle', () {
        for (final raw in _l(cases['solveAngle'])) {
          final e = _m(raw);
          final got = b.solveAngle(_d(e['dx']), _d(e['dy']), _d(e['v']), e['high']! as bool);
          _count('solveAngle');
          final what = 'solveAngle ${jsonEncode(e)}';
          if (e['ret'] == null) {
            expect(got, isNull, reason: what);
          } else {
            expect(got, isNotNull, reason: what);
            _close('solveAngle', got!, e['ret'], what);
          }
        }
      });

      test('solveShot', () {
        for (final raw in _l(cases['solveShot'])) {
          final e = _m(raw);
          final got = b.solveShot(_v(e['pivot']), _d(e['L']), (e['dir']! as num).toInt(),
              _v(e['target']), _d(e['v']), e['high']! as bool, _d(e['k']));
          _count('solveShot');
          final what = 'solveShot ${jsonEncode({...e, 'ret': null})}';
          if (e['ret'] == null) {
            expect(got, isNull, reason: '$what: Dart ${got?.toJson()}');
          } else {
            expect(got, isNotNull, reason: what);
            final r = _m(e['ret']);
            _close('solveShot', got!.th, r['th'], '$what th');
            _close('solveShot', got.t, r['t'], '$what t');
          }
        }
      });

      test('solveFromMuzzle', () {
        for (final raw in _l(cases['solveFromMuzzle'])) {
          final e = _m(raw);
          final got = b.solveFromMuzzle(_v(e['pivot']), _d(e['L']), (e['dir']! as num).toInt(),
              _v(e['target']), _d(e['v']), e['high']! as bool, _d(e['k']));
          _count('solveFromMuzzle');
          final what = 'solveFromMuzzle ${jsonEncode(e)}';
          if (e['ret'] == null) {
            expect(got, isNull, reason: '$what: Dart $got');
          } else {
            expect(got, isNotNull, reason: what);
            _close('solveFromMuzzle', got!, e['ret'], what);
          }
        }
      });

      test('arcClears', () {
        for (final raw in _l(cases['arcClears'])) {
          final e = _m(raw);
          final got = b.arcClears(_v(e['pivot']), _d(e['L']), (e['dir']! as num).toInt(), _d(e['th']),
              _d(e['v']), _v(e['target']), _d(e['clear']), _d(e['k']));
          _count('arcClears');
          expect(got, e['ret'], reason: 'arcClears ${jsonEncode(e)}');
        }
      });

      test('aimOptions', () {
        for (final raw in _l(cases['aimOptions'])) {
          final e = _m(raw);
          final speeds = [for (final s in _l(e['speeds'])) _d(s)];
          final got = b.aimOptions(_v(e['pivot']), _d(e['L']), (e['dir']! as num).toInt(), _v(e['target']),
              (p) => speeds[p], _d(e['minTh']), _d(e['maxTh']), _d(e['k']));
          _count('aimOptions');
          final what = 'aimOptions ${jsonEncode({...e, 'ret': null})}';
          final exp = _l(e['ret']);
          expect(got.length, exp.length,
              reason: '$what: Dart ${jsonEncode([for (final o in got) o.toJson()])}, JS ${jsonEncode(exp)}');
          for (var i = 0; i < exp.length; i++) {
            final o = _m(exp[i]);
            expect(got[i].powder, o['powder'], reason: '$what [$i].powder');
            expect(got[i].high, o['high'], reason: '$what [$i].high');
            _close('aimOptions', got[i].th, o['th'], '$what [$i].th');
            _close('aimOptions', got[i].t, o['t'], '$what [$i].t');
          }
        }
      });
    });
  }
}
