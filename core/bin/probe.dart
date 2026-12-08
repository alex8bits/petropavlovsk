import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';

/// Ключи, отклонение по которым — абсолютное: единица измерения.
const _absUnits = {
  'integrity': 'п.п.',
  'hullYMean': 'м',
  'rollRmsDeg': '°',
  'rollMaxDeg': '°',
  'rollRms1': '°',
  'rollRms2': '°',
};

String _fmt(num v) {
  if (v is int) return '$v';
  if (v == v.roundToDouble() && v.abs() < 1e9) return v.toStringAsFixed(0);
  return v.toStringAsFixed(4);
}

String _deviation(String key, num f, num p) {
  final unit = _absUnits[key];
  if (unit != null) {
    final d = key == 'integrity' ? (f - p) * 100 : f - p;
    return '${d >= 0 ? '+' : ''}${d.toStringAsFixed(3)} $unit';
  }
  if (p == 0) return f == 0 ? '0 %' : 'n/a';
  final d = (f - p) / p * 100;
  return '${d >= 0 ? '+' : ''}${d.toStringAsFixed(1)} %';
}

String _pad(String s, int w) => s.padRight(w);

void main(List<String> args) {
  var ids = allScenarioIds;
  var runs = 1, seed = 1;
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
      case '--all':
        ids = allScenarioIds;
      case '--scenario':
        ids = next().split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      case '--runs':
        runs = int.parse(next());
      case '--seed':
        seed = int.parse(next());
      case '--json':
        jsonPath = next();
      case '--compare':
        comparePath = next();
      default:
        stderr.writeln('Неизвестный аргумент ${args[i]}');
        exit(64);
    }
  }

  final result = runAll(
    ids,
    runs: runs,
    seed: seed,
    onProgress: (id, run) => stderr.writeln('$id: прогон ${run + 1}'),
  );

  if (jsonPath != null) {
    final f = File(jsonPath);
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(result));
    stderr.writeln('JSON записан: $jsonPath');
  }

  Map<String, dynamic>? ref;
  if (comparePath != null) {
    final data = jsonDecode(File(comparePath).readAsStringSync()) as Map<String, dynamic>;
    ref = data['scenarios'] as Map<String, dynamic>;
  }

  final rows = <List<String>>[
    ['сценарий', 'ключ', 'Forge2D', if (ref != null) ...['planck', 'отклонение']],
  ];
  final scenarios = result['scenarios'] as Map<String, Object>;
  scenarios.forEach((id, v) {
    final mean = (v as Map)['mean'] as Map<String, num>;
    final pMean = ref?[id]?['mean'] as Map<String, dynamic>?;
    mean.forEach((k, f) {
      final row = [id, k, _fmt(f)];
      if (ref != null) {
        final p = pMean?[k] as num?;
        row.add(p == null ? '-' : _fmt(p));
        row.add(p == null ? '-' : _deviation(k, f, p));
      }
      rows.add(row);
    });
  });
  final widths = List<int>.generate(
    rows.first.length,
    (c) => rows.map((r) => r[c].length).reduce((a, b) => a > b ? a : b),
  );
  for (final r in rows) {
    print([for (var c = 0; c < r.length; c++) _pad(r[c], widths[c])].join('  '));
  }
}
