import 'dart:convert';
import 'dart:io';

import 'package:core/io.dart';
import 'package:core/src/bot/bot.dart';

num _median(List<num> a) {
  final s = [...a]..sort();
  final m = s.length >> 1;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

String _fmt(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

String _dataDir() {
  for (final d in ['assets/data', 'core/assets/data']) {
    if (File('$d/config.json').existsSync()) return d;
  }
  stderr.writeln('Не найден assets/data (запускайте из core/ или корня workspace)');
  exit(66);
}

void main(List<String> args) {
  String? level, outPath;
  var campaign = false, passive = false, json = false;
  var profile = 'zero', runs = 0, seed = 1;
  var balls = <String>[];
  var aimY = 0.3;
  List<String>? ids;
  for (var i = 0; i < args.length; i++) {
    String next() {
      if (i + 1 >= args.length) {
        stderr.writeln('Нет значения для ${args[i]}');
        exit(64);
      }
      return args[++i];
    }

    List<String> list(String s) => s.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    switch (args[i]) {
      case '--level':
        level = next();
      case '--campaign':
        campaign = true;
      case '--profile':
        profile = next();
      case '--runs':
        runs = int.parse(next());
      case '--passive':
        passive = true;
      case '--ball':
        balls = list(next());
      case '--aim-y':
        aimY = double.parse(next());
      case '--seed':
        seed = int.parse(next());
      case '--ids':
        ids = list(next());
      case '--json':
        json = true;
      case '--out':
        outPath = next();
      default:
        stderr.writeln('Неизвестный аргумент ${args[i]}');
        exit(64);
    }
  }
  if (level == null && !campaign) {
    stderr.writeln('Нужен --level <id> или --campaign');
    exit(64);
  }
  if (profile != 'zero' && profile != 'max') {
    stderr.writeln('--profile: zero | max');
    exit(64);
  }
  if (runs <= 0) runs = campaign ? 3 : 1;

  final data = loadGameData(_dataDir());
  final bot = Bot(data);
  final sw = Stopwatch()..start();
  // Печать — в stdout, а при --json в stdout только JSON: строки по ходу уходят в stderr
  void say(String s) => json ? stderr.writeln(s) : print(s);

  late List<BotLevel> report;
  if (campaign) {
    report = bot.campaign(
      profile: profile,
      runs: runs,
      passive: passive,
      ids: ids,
      aimY: aimY,
      seedBase: seed,
      onRun: (row, i, r) => say('${row.id} #${i + 1}: ${r.line()} (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} с всего)'),
    );
  } else {
    final lv = data.levels.get(level!);
    if (lv == null) {
      stderr.writeln('Нет уровня $level');
      exit(64);
    }
    final row = BotLevel(lv.id, lv.n);
    for (var i = 0; i < runs; i++) {
      final t0 = sw.elapsedMilliseconds;
      final r = bot.run(lv.id,
          passive: passive,
          ball: balls.isEmpty ? const ['iron'] : balls,
          profile: profile,
          aimY: aimY,
          seed: seed + i * 1000 + data.levels.list.indexOf(lv));
      row.results.add(r);
      if (r.state == 'win') row.wins++;
      say('${lv.id} #${i + 1}: ${r.line()} (${((sw.elapsedMilliseconds - t0) / 1000).toStringAsFixed(1)} с)');
    }
    report = [row];
  }

  say('\nСводка:');
  for (final row in report) {
    final integ = [for (final r in row.results) if (r.integrity != null) r.integrity!];
    say('${row.n} ${row.id}: победы ${row.wins}/${row.results.length}, '
        'порох (медиана) ${_fmt(_median([for (final r in row.results) r.powder]))}, '
        'целостность (средняя) ${integ.isEmpty ? '-' : (integ.reduce((a, b) => a + b) / integ.length).round()}, '
        'затоплено водой ${row.results.fold<int>(0, (a, r) => a + r.flooded)}');
  }
  say('Время: ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} с');

  if (json || outPath != null) {
    final text = '${const JsonEncoder.withIndent(' ').convert({
      'webCommit': 'dart',
      'profile': profile,
      'passive': passive,
      'runs': runs,
      'seedBase': seed,
      'levels': [for (final r in report) r.toJson()],
    })}\n';
    if (outPath != null) {
      final f = File(outPath);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(text);
      stderr.writeln('JSON записан: $outPath');
    }
    if (json) stdout.write(text);
  }
}
