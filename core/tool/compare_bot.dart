// Сверка Dart-бота с веб-ботом (этап 2, Verification п. 6): пара файлов одного режима — эталон веба
// (core/test/reference/bot_web_*.json) и прогон Dart (dart run core:bot --campaign ... --out ...).
//
// Запуск (из core/):
//   dart run tool/compare_bot.dart --web test/reference/bot_web_max.json --dart build/bot/bot_dart_max.json [--md]
// Добавочные прогоны (те же бои, другие зёрна) сливаются в одну выборку: файлы через запятую,
//   --web a.json,b.json --dart c.json,d.json
// --md — таблица в Markdown (для docs/stage2-report.md).
//
// Критерий по бою:
//   - исход: веб выиграл все прогоны или ни одного — в Dart тот же исход не меньше чем в ¾ прогонов (смешанные — без требования);
//   - порох: среднее Dart в пределах ±15% от среднего веба (оба 0 — да);
//   - целостность крепости: средние в пределах ±10 п.п. (бой у ковша — без крепости, «—»);
//   - звёзды: самый частый набор совпадает (при равенстве частот — хотя бы один общий).
// По кампании: доля утонувших от воды (flooded / sunk) — того же порядка: отношение долей от ½ до 2
// или разница не больше 5 п.п.
import 'dart:convert';
import 'dart:io';

class Row {
  final String id;
  final int n;
  final List<Map<String, Object?>> runs = [];
  Row(this.id, this.n);
}

Map<String, Row> load(String paths) {
  final out = <String, Row>{};
  for (final p in paths.split(',').where((e) => e.trim().isNotEmpty)) {
    final f = File(p.trim());
    if (!f.existsSync()) {
      stderr.writeln('Нет файла $p');
      exit(66);
    }
    final d = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    for (final l in (d['levels'] as List<Object?>).cast<Map<String, Object?>>()) {
      final id = l['id'] as String;
      final row = out.putIfAbsent(id, () => Row(id, (l['n'] as num).toInt()));
      row.runs.addAll((l['results'] as List<Object?>).cast<Map<String, Object?>>());
    }
  }
  return out;
}

String meta(String paths) {
  final d = jsonDecode(File(paths.split(',').first.trim()).readAsStringSync()) as Map<String, Object?>;
  return '${d['webCommit']}, profile ${d['profile']}${d['passive'] == true ? ', passive' : ''}';
}

double mean(List<num> a) => a.isEmpty ? double.nan : a.fold<num>(0, (s, v) => s + v) / a.length;

double median(List<num> a) {
  if (a.isEmpty) return double.nan;
  final s = [...a]..sort();
  final m = s.length >> 1;
  return (s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2).toDouble();
}

List<num> nums(Row r, String k) => [for (final x in r.runs) if (x[k] is num) x[k] as num];

int wins(Row r) => r.runs.where((x) => x['state'] == 'win').length;

int sunkOf(Map<String, Object?> x) => int.parse((x['sunk'] as String).split('/').first);

/// Самые частые наборы звёзд и строка «111×3 101×1».
(Set<String>, String) stars(Row r) {
  final c = <String, int>{};
  for (final x in r.runs) {
    c[x['stars'] as String] = (c[x['stars'] as String] ?? 0) + 1;
  }
  final keys = c.keys.toList()..sort((a, b) => c[b]! != c[a]! ? c[b]! - c[a]! : b.compareTo(a));
  final top = c[keys.first]!;
  return ({for (final k in keys) if (c[k] == top) k}, keys.map((k) => '$k×${c[k]}').join(' '));
}

String f1(double v) => v.isNaN ? '—' : v.toStringAsFixed(1).replaceAll('.', ',');

String pct(double v) => v.isNaN ? '—' : '${v >= 0 ? '+' : '−'}${(v.abs() * 100).toStringAsFixed(0)}%';

void main(List<String> args) {
  String? web, dart;
  var md = false;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--web':
        web = args[++i];
      case '--dart':
        dart = args[++i];
      case '--md':
        md = true;
      default:
        stderr.writeln('Неизвестный аргумент ${args[i]}');
        exit(64);
    }
  }
  if (web == null || dart == null) {
    stderr.writeln('Нужны --web <файл[,файл]> и --dart <файл[,файл]>');
    exit(64);
  }
  final w = load(web), d = load(dart);
  final ids = w.keys.where(d.containsKey).toList()..sort((a, b) => w[a]!.n - w[b]!.n);

  final head = ['Бой', 'Победы веб/Dart', 'Порох медиана веб/Dart', 'Порох среднее веб/Dart', 'Откл.',
    'Целостность веб/Dart', 'Утонуло от воды веб/Dart', 'Звёзды веб', 'Звёзды Dart', 'Вердикт'];
  final rows = <List<String>>[];
  var pass = 0;
  var wf = 0, ws = 0, df = 0, ds = 0;
  for (final id in ids) {
    final a = w[id]!, b = d[id]!;
    final fails = <String>[];
    // Исход
    final wa = wins(a), wb = wins(b), na = a.runs.length, nb = b.runs.length;
    if (wa == na || wa == 0) {
      final same = wa == na ? wb : nb - wb;
      if (same * 4 < nb * 3) fails.add('исход');
    }
    // Порох
    final pa = mean(nums(a, 'powder')), pb = mean(nums(b, 'powder'));
    final dev = pa == 0 ? (pb == 0 ? 0.0 : double.infinity) : pb / pa - 1;
    if (dev.abs() > 0.15 + 1e-9) fails.add('порох');
    // Целостность (у ковша её нет — там полосы своих кораблей)
    final ia = mean(nums(a, 'integrity')), ib = mean(nums(b, 'integrity'));
    // Целостность есть только у одной стороны — провал пункта, а не пропуск
    if (ia.isNaN != ib.isNaN) {
      fails.add('целостность');
    } else if (!ia.isNaN && (ib - ia).abs() > 10 + 1e-9) {
      fails.add('целостность');
    }
    // Звёзды
    final (sa, ta) = stars(a);
    final (sb, tb) = stars(b);
    if (sa.intersection(sb).isEmpty) fails.add('звёзды');
    // Затопление
    final fa = nums(a, 'flooded').fold<num>(0, (s, v) => s + v).toInt();
    final fb = nums(b, 'flooded').fold<num>(0, (s, v) => s + v).toInt();
    final sa2 = a.runs.fold<int>(0, (s, x) => s + sunkOf(x)), sb2 = b.runs.fold<int>(0, (s, x) => s + sunkOf(x));
    wf += fa;
    ws += sa2;
    df += fb;
    ds += sb2;
    if (fails.isEmpty) pass++;
    rows.add([
      '${a.n} $id',
      '$wa/$na · $wb/$nb',
      '${f1(median(nums(a, 'powder')))} · ${f1(median(nums(b, 'powder')))}',
      '${f1(pa)} · ${f1(pb)}',
      dev.isInfinite ? '∞' : pct(dev),
      ia.isNaN ? '—' : '${f1(ia)} · ${f1(ib)}',
      '$fa/$sa2 · $fb/$sb2',
      ta,
      tb,
      fails.isEmpty ? 'да' : 'нет: ${fails.join(', ')}',
    ]);
  }
  final shareW = ws == 0 ? 0.0 : wf / ws, shareD = ds == 0 ? 0.0 : df / ds;
  final floodOk = (shareD - shareW).abs() <= 0.05 + 1e-9 || (shareW > 0 && shareD / shareW >= 0.5 && shareD / shareW <= 2);

  if (md) {
    print('| ${head.join(' | ')} |');
    print('|${List.filled(head.length, '---').join('|')}|');
    for (final r in rows) {
      print('| ${r.join(' | ')} |');
    }
  } else {
    print('Веб: ${meta(web)}; Dart: ${meta(dart)}');
    final widths = [for (var c = 0; c < head.length; c++) [head[c], for (final r in rows) r[c]].map((s) => s.length).reduce((x, y) => x > y ? x : y)];
    String line(List<String> r) => [for (var c = 0; c < r.length; c++) r[c].padRight(widths[c])].join('  ');
    print(line(head));
    for (final r in rows) {
      print(line(r));
    }
  }
  print('');
  print('Бои по критерию: $pass/${ids.length}. Утонуло от воды: веб $wf/$ws (${f1(shareW * 100)}%), '
      'Dart $df/$ds (${f1(shareD * 100)}%) — ${floodOk ? 'того же порядка' : 'НЕ того же порядка'}.');
  final missing = [...w.keys.where((k) => !d.containsKey(k)), ...d.keys.where((k) => !w.containsKey(k))];
  if (missing.isNotEmpty) print('Бои только в одном из файлов: ${missing.join(', ')}');
}
