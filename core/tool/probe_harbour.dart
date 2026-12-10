// Пробник боя у ковша (Dart): то же, что tool/reference/probe_harbour_web.js.
// Запуск (из core/): dart run tool/probe_harbour.dart <profile> <passive 0|1> <from> <count> [id]
// Вывод — JSON по строке на зерно (stdout); сохранять в build/bot/ (см. docs/stage2-report.md, «Воспроизведение»).
import 'dart:convert';
import 'dart:io';

import 'package:core/io.dart';
import 'package:core/src/battle/events.dart';
import 'package:core/src/battle/game.dart';
import 'package:core/src/bot/bot.dart';

String _dataDir() {
  for (final d in ['assets/data', 'core/assets/data']) {
    if (File('$d/config.json').existsSync()) return d;
  }
  stderr.writeln('Не найден assets/data (запускайте из core/ или корня workspace)');
  exit(66);
}

void main(List<String> a) {
  final profile = a.isNotEmpty ? a[0] : 'zero';
  final passive = (a.length > 1 ? a[1] : '1') == '1';
  final from = int.parse(a.length > 2 ? a[2] : '1'), count = int.parse(a.length > 3 ? a[3] : '8');
  final id = a.length > 4 ? a[4] : 'aurora-defence';
  final data = loadGameData(_dataDir());
  final bot = Bot(data);
  final li = data.levels.list.indexWhere((l) => l.id == id);
  for (var i = 0; i < count; i++) {
    final seed = from + i * 1000 + li;
    bot.run(id, maxTime: 0, ball: const ['bomb', 'hot', 'heavy'], profile: profile, seed: seed);
    final g = Game(data, seed: seed, events: const NoEvents(), effects: false);
    g.start(data.levels.get(id)!, bot.profileOf(profile));
    g.paused = true;
    final marks = [15, 30, 45, 60];
    var mi = 0;
    final deaths = <String, Object>{}, minHp = <String, double>{}, maxW = <String, double>{};
    final snaps = []; final en = <String, String>{};
    g.cannon!.ballType = bot.pickBall(g);
    while (!g.endReported && g.time < 600) {
      if (!passive && g.state == 'play') bot.aim(g);
      g.step(g.cfg.world.step);
      for (final s in g.ships) {
        if (s.ally) continue;
        if (!s.alive && !en.containsKey('${s.name}†')) en['${s.name}†'] = '${g.time.toStringAsFixed(1)}${s.floodSunk ? 'w' : ''}';
        if (s.routed && !en.containsKey('${s.name}↩')) en['${s.name}↩'] = g.time.toStringAsFixed(1);
      }
      for (final s in g.allies) {
        final k = s.name;
        if (!s.alive && !deaths.containsKey(k)) deaths[k] = {'t': double.parse(g.time.toStringAsFixed(1)), 'flood': s.floodSunk};
        if (s.alive) {
          minHp[k] = (minHp[k] ?? 1) < s.hp / s.maxHp ? minHp[k]! : s.hp / s.maxHp;
          maxW[k] = (maxW[k] ?? 0) > s.water / s.holdArea ? maxW[k]! : s.water / s.holdArea;
        }
      }
      if (mi < marks.length && g.time >= marks[mi]) {
        snaps.add({'t': marks[mi], 'a': g.allies.map((s) => '${s.name}:${(s.hp / s.maxHp).toStringAsFixed(2)}:${(s.water / s.holdArea).toStringAsFixed(2)}:${s.men}:${s.leaks.length}').join(' ')});
        mi++;
      }
    }
    print(jsonEncode({'seed': seed, 'state': g.state, 'en': en, 'powder': g.results().powderSpent, 'deaths': deaths, 'minHp': minHp, 'maxW': maxW, 'snaps': snaps}));
  }
}
