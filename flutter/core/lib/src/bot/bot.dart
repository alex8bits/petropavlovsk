/// Бот для проверки баланса: перенос `tools/bot.js` (web) 1:1.
/// Цель — ближайший живой корабль на экране, заряд — наименьший достаточный (с упреждением), ядра — по предпочтению.
library;

import '../battle/entity_types.dart';
import '../battle/events.dart';
import '../battle/game.dart';
import '../battle/results.dart';
import '../config/build_config.dart';
import '../data/game_data.dart';

/// Результат одного прогона бота (объект `Bot.run` из JS) + зерно.
class BotRun {
  final String id;
  final bool passive;
  final String state;
  final String sunk;
  final int routed;
  final int? integrity;

  /// null — у боя нет своих кораблей (в JS поле `undefined` и в JSON не попадает).
  final String? allies;
  final int powder, time, accuracy;
  final String stars;
  final int flooded;
  final Map<String, int> ammoLeft;
  final int seed;

  const BotRun({
    required this.id,
    required this.passive,
    required this.state,
    required this.sunk,
    required this.routed,
    required this.integrity,
    required this.allies,
    required this.powder,
    required this.time,
    required this.accuracy,
    required this.stars,
    required this.flooded,
    required this.ammoLeft,
    required this.seed,
  });

  /// Строка как в `Bot.campaign` / `tools/bot-node.js`.
  String line() => '$state $sunk о$routed в$flooded к$integrity п$powder ★$stars';

  Map<String, Object?> toJson() => {
        'id': id,
        'passive': passive,
        'state': state,
        'sunk': sunk,
        'routed': routed,
        'integrity': integrity,
        if (allies != null) 'allies': allies,
        'powder': powder,
        'time': time,
        'accuracy': accuracy,
        'stars': stars,
        'flooded': flooded,
        'ammoLeft': Map.of(ammoLeft),
        'seed': seed,
      };
}

/// Сводка по бою кампании: прогоны и победы.
class BotLevel {
  final String id;
  final int n;
  final List<BotRun> results = [];
  int wins = 0;
  BotLevel(this.id, this.n);

  Map<String, Object?> toJson() => {
        'id': id,
        'n': n,
        'results': [for (final r in results) r.toJson()],
        'wins': wins,
      };
}

class Bot {
  Bot(this.data);
  final GameData data;

  List<String> _balls = const ['iron'];
  double _aimY = 0.3;

  Map<String, Object?> profileOf(String p) => p == 'max' ? maxedProfileMap(data.workshop) : freshProfileMap();

  /// Цель — ближайший живой корабль; разбитые (routed) — только если других нет.
  /// Заряд — наименьший, которым ядро долетает; выстрел — как только пушка готова и хватает пороха.
  void aim(Game g) {
    final c = g.cannon!, pc = g.cfg.playerCannon;
    if (c.reload > 0 || c.hp <= 0) return;
    Ship? target, spare;
    for (final s in g.ships) {
      if (!s.alive || s.ally) continue;
      final x = s.hull.position.x;
      if (x > g.cfg.world.width - 2) continue;
      if (s.routed) {
        if (spare == null || x < spare.hull.position.x) spare = s;
      } else if (target == null || x < target.hull.position.x) {
        target = s;
      }
    }
    final tgt = target ?? spare;
    if (tgt == null) return;
    final sp = tgt.hull.position, sv = tgt.hull.linearVelocity;
    c.ballType = pickBall(g);
    final B = g.cfg.balls[c.ballType]!;
    final k = g.dragK('player', c.ballType);
    final pivot = (x: c.pivot.x, y: c.pivot.y);
    final b = g.ballistics, L = pc.barrelLength;
    final harbour = g.cfg.scene == 'harbour';
    for (var pw = 1; pw <= g.maxPowder; pw++) {
      final v = g.cfg.powderSpeed[pw] * B.speedMul;
      final aim = (x: sp.x, y: sp.y + _aimY);
      // На берегу — только низкий корень; у ковша — низкий, затем навесной (через сопку)
      for (final high in harbour ? const [false, true] : const [false]) {
        final r0 = b.solveShot(pivot, L, 1, aim, v, high, k);
        if (r0 == null) continue;
        final lead = (x: sp.x + sv.x * r0.t, y: aim.y);
        final r = b.solveShot(pivot, L, 1, lead, v, high, k);
        if (r == null) continue;
        final th = r.th;
        final deg = th * 180 / 3.141592653589793;
        if (deg < pc.minAngle || deg > pc.maxAngle) continue;
        if (harbour && !b.arcClears(pivot, L, 1, th, v, lead, 0.3, k)) continue;
        if (g.powder < pw) return; // ждём подвоза: заряд не урезаем
        c.angle = deg;
        c.powder = pw;
        g.playerFire();
        return;
      }
    }
  }

  /// Первый тип из предпочтений, которым ещё есть чем стрелять (иначе чугунное).
  String pickBall(Game g) {
    for (final t in _balls) {
      if (g.ammoLeft(t) > 0) return t;
    }
    return 'iron';
  }

  /// [ball] — список типов по предпочтению, например `['hot', 'heavy']`.
  BotRun run(
    String id, {
    bool passive = false,
    double maxTime = 600,
    List<String> ball = const ['iron'],
    String profile = 'zero',
    double aimY = 0.3,
    int? seed,
  }) {
    final level = data.levels.get(id);
    if (level == null) throw ArgumentError('Нет уровня $id');
    final g = Game(data, seed: seed, events: const NoEvents(), effects: false);
    g.start(level, profileOf(profile));
    g.paused = true;
    _balls = ball;
    _aimY = aimY;
    g.cannon!.ballType = pickBall(g);
    final dt = g.cfg.world.step;
    while (!g.endReported && g.time < maxTime) {
      if (!passive && g.state == 'play') aim(g);
      g.step(dt);
    }
    final BattleResults r = g.results();
    final out = BotRun(
      id: id,
      passive: passive,
      state: g.state,
      sunk: '${r.sunk}/${r.total}',
      routed: r.routed,
      integrity: r.integrity == null ? null : (r.integrity! * 100).round(),
      allies: r.alliesTotal != 0 ? '${r.alliesAfloat}/${r.alliesTotal}' : null,
      powder: r.powderSpent,
      time: r.time.round(),
      accuracy: (r.accuracy * 100).round(),
      stars: r.stars.map((s) => s ? '1' : '0').join(),
      flooded: g.ships.where((s) => s.floodSunk && !s.ally).length,
      ammoLeft: Map.of(g.ammo),
      seed: g.seed,
    );
    g.stop();
    return out;
  }

  /// Прогон боёв по [runs] раз; ядра — бомбы, калёное, тяжёлое. Зерно = seedBase + run·1000 + levelIndex.
  /// [onRun] — после каждого прогона (по ходу печати).
  List<BotLevel> campaign({
    String profile = 'zero',
    int runs = 3,
    bool passive = false,
    List<String>? ids,
    double aimY = 0.3,
    int seedBase = 1,
    void Function(BotLevel level, int run, BotRun r)? onRun,
  }) {
    final report = <BotLevel>[];
    final list = data.levels.list;
    for (var li = 0; li < list.length; li++) {
      final level = list[li];
      if (ids != null && !ids.contains(level.id)) continue;
      final row = BotLevel(level.id, level.n);
      report.add(row);
      for (var i = 0; i < runs; i++) {
        final r = run(level.id,
            profile: profile,
            passive: passive,
            aimY: aimY,
            ball: const ['bomb', 'hot', 'heavy'],
            seed: seedBase + i * 1000 + li);
        row.results.add(r);
        if (r.state == 'win') row.wins++;
        onRun?.call(row, i, r);
      }
    }
    return report;
  }
}
