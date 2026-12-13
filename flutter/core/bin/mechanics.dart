// Сценарии механики M1–M8 на Dart-бое и сверка с planck (tools/mechanics-node.js веба → test/reference/mechanics_web.json).
// Запуск (из core/): dart run bin/mechanics.dart [--only M1,M2] [--seeds 20] [--json <файл>] [--compare test/reference/mechanics_web.json]
import 'dart:convert';
import 'dart:io';

import 'package:core/io.dart';
import 'package:core/src/battle/mechanics_scenarios.dart';

String _dataDir() {
  for (final d in ['assets/data', 'core/assets/data']) {
    if (File('$d/config.json').existsSync()) return d;
  }
  stderr.writeln('Не найден assets/data (запускайте из core/ или корня workspace)');
  exit(66);
}

String _fmt(double v) => v == v.roundToDouble() && v.abs() < 1e9 ? v.toStringAsFixed(0) : v.toStringAsFixed(3);

void main(List<String> args) {
  Set<String>? only;
  var seeds = 20;
  String? jsonPath, comparePath;
  for (var i = 0; i < args.length; i++) {
    String next() {
      if (i + 1 >= args.length) {
        stderr.writeln('Нет значения для ${args[i]}');
        exit(64);
      }
      return args[++i];
    }

    switch (args[i]) {
      case '--only':
        only = next().split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
      case '--seeds':
        seeds = int.parse(next());
      case '--json':
        jsonPath = next();
      case '--compare':
        comparePath = next();
      default:
        stderr.writeln('Неизвестный аргумент ${args[i]}');
        exit(64);
    }
  }

  final data = loadGameData(_dataDir());
  final sw = Stopwatch()..start();
  final values = runMechanics(
    data,
    seeds: [for (var s = 1; s <= seeds; s++) s],
    only: only,
    onProgress: (id, seed) {
      if (seed == 1) stderr.writeln('$id… (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} с)');
    },
  );
  stderr.writeln('Готово за ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} с');

  // Формат — как у mechanics_web.json: {seeds, scenarios: {M1: {metrics: {<имя>: {mean, min, max, values}}}}}
  final result = <String, Object?>{
    'engine': 'forge2d',
    'seeds': seeds,
    'scenarios': {
      for (final e in values.entries)
        e.key: {
          'metrics': {
            for (final m in e.value.entries)
              m.key: {
                'mean': mechanicsMean(m.value),
                'min': m.value.reduce((a, b) => a < b ? a : b),
                'max': m.value.reduce((a, b) => a > b ? a : b),
                'values': m.value,
              },
          },
        },
    },
  };
  if (jsonPath != null) {
    final f = File(jsonPath);
    f.parent.createSync(recursive: true);
    f.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(result)}\n');
    stderr.writeln('JSON записан: $jsonPath');
  }

  Map<String, dynamic>? ref;
  if (comparePath != null) {
    ref = (jsonDecode(File(comparePath).readAsStringSync()) as Map<String, dynamic>)['scenarios'] as Map<String, dynamic>;
  }

  final rows = <List<String>>[
    ['сценарий', 'метрика', 'Dart', if (ref != null) ...['planck', 'отклонение', 'допуск', 'выполнено']],
  ];
  var failed = 0;
  values.forEach((id, metrics) {
    metrics.forEach((k, vs) {
      final d = mechanicsMean(vs);
      final row = [id, k, _fmt(d)];
      if (ref != null) {
        final pv = (ref[id]?['metrics']?[k]?['values'] as List?)?.cast<num>();
        if (pv == null) {
          row.addAll(['-', '-', '-', '-']);
        } else {
          // Среднее planck по тем же зёрнам (1..seeds)
          final p = mechanicsMean(pv.take(seeds).toList());
          final tol = MechanicsTolerance.of(k, p);
          final dev = tol.deviation(d, p);
          final ok = tol.passes(d, p);
          if (!ok) failed++;
          row.addAll([
            _fmt(p),
            tol.absolute ? '${dev >= 0 ? '+' : ''}${dev.toStringAsFixed(3)}' : '${dev >= 0 ? '+' : ''}${(dev * 100).toStringAsFixed(1)} %',
            tol.absolute ? '±${tol.limit}' : '±${(tol.limit * 100).toStringAsFixed(0)} %',
            ok ? 'да' : 'НЕТ',
          ]);
        }
      }
      rows.add(row);
    });
  });
  final widths = List<int>.generate(rows.first.length, (c) => rows.map((r) => r[c].length).reduce((a, b) => a > b ? a : b));
  for (final r in rows) {
    print([for (var c = 0; c < r.length; c++) r[c].padRight(widths[c])].join('  '));
  }
  if (ref != null) print(failed == 0 ? 'Все метрики в допуске' : 'Вне допуска: $failed');
}
