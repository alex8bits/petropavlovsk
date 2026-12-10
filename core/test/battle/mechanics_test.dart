import 'dart:convert';
import 'dart:io';

import 'package:core/src/battle/mechanics_scenarios.dart';
import 'package:core/src/data/io.dart';
import 'package:test/test.dart';

/// Сценарии механики M1–M8 против эталона planck (tools/mechanics-node.js веба). Для скорости — 5 зёрен (1..5)
/// и допуск × 1,5; полная сверка по 20 зёрнам — `dart run bin/mechanics.dart --compare test/reference/mechanics_web.json`.
/// Среднее planck — по всем зёрнам эталона: оно точнее, а Dart-прогон по зерну детерминирован.
const _refPath = 'test/reference/mechanics_web.json';
const _seeds = [1, 2, 3, 4, 5];
const _scale = 1.5;

void main() {
  final hasRef = File(_refPath).existsSync();
  final skip = hasRef ? false : 'нет $_refPath (tools/mechanics-node.js веба)';
  final data = loadGameData();
  final ref = hasRef
      ? ((jsonDecode(File(_refPath).readAsStringSync()) as Map)['scenarios'] as Map).cast<String, Object?>()
      : const <String, Object?>{};

  for (final id in mechanicsScenarioIds) {
    test('$id: средние Dart в допуске × $_scale от planck', () {
      final metrics = ((ref[id] as Map)['metrics'] as Map).cast<String, Object?>();
      final values = runMechanics(data, seeds: _seeds, only: {id})[id]!;
      expect(values.keys.toSet(), metrics.keys.toSet(), reason: '$id: набор метрик');
      final fails = <String>[];
      values.forEach((k, vs) {
        final d = mechanicsMean(vs), p = ((metrics[k] as Map)['mean'] as num).toDouble();
        final tol = MechanicsTolerance.of(k, p);
        if (!tol.passes(d, p, scale: _scale)) {
          fails.add('$k: Dart ${d.toStringAsFixed(3)}, planck ${p.toStringAsFixed(3)}, отклонение '
              '${tol.deviation(d, p).toStringAsFixed(3)} > ${(tol.limit * _scale).toStringAsFixed(3)}'
              '${tol.absolute ? '' : ' (доля)'}');
        }
      });
      expect(fails, isEmpty, reason: fails.join('; '));
    }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));
  }
}
