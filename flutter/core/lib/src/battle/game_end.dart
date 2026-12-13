part of 'game.dart';

/// Целостность крепости, конец боя и итоги (`js/main.js`, конец объекта `Game`).
extension GameEnd on Game {
  // main.js: fortressIntegrity — доля кирпичей, живых и не дальше 0,6 м от места постройки
  double fortressIntegrity() {
    var ok = 0;
    for (final b in fortress) {
      if (!b.alive) continue;
      final p = b.body.position;
      if (_hypot(p.x - b.home.x, p.y - b.home.y) < 0.6) ok++;
    }
    return ok / fortress.length;
  }

  // main.js: checkEnd
  void checkEnd() {
    if (state != 'play') return;
    final kl = keyLost;
    if (kl != null) {
      state = 'lose';
      final lm = kl.lostMessage;
      message = (lm != null && lm.isNotEmpty) ? lm : 'Потерян корабль «${kl.name}»';
      return;
    }
    if (cfg.scene != 'harbour' && fortressIntegrity() < cfg.lose.fortressMinIntegrity) {
      state = 'lose';
      message = 'Крепость разрушена';
      return;
    }
    if (escaped > 0 && spawnIndex >= cfg.fleet.length && sunk + routed + escaped >= cfg.fleet.length) {
      state = 'lose';
      message = escaped > 1 ? 'Корабли ушли' : 'Корабль ушёл';
      return;
    }
    if (spawnIndex >= cfg.fleet.length && sunk + routed >= cfg.fleet.length) {
      state = 'win';
      message = routed != 0 ? 'Неприятель отбит: потоплено $sunk, отступило $routed' : 'Все корабли потоплены!';
      return;
    }
    // Бой на удержание: батарея продержалась до отхода эскадры
    if (cfg.win.type == 'survive' && time >= cfg.win.time!) {
      state = 'win';
      final wm = cfg.win.message;
      message = (wm != null && wm.isNotEmpty) ? wm : 'Батарея выстояла — эскадра отходит';
      for (final s in ships) {
        if (s.alive && !s.ally) s.retreat = true;
      }
    }
  }

  // main.js: surviveLeft — сколько секунд осталось продержаться (только в бою на удержание), иначе null
  double? surviveLeft() => cfg.win.type == 'survive' ? math.max(0.0, cfg.win.time! - time) : null;

  // main.js: leaveLeft — через сколько секунд уйдёт ближайший корабль со сроком (leaveAt), иначе null
  double? leaveLeft() {
    double? left;
    for (final s in ships) {
      if (!s.alive || s.ally || s.retreat || s.leaveAt == null) continue;
      final l = math.max(0.0, s.leaveAt! - time);
      if (left == null || l < left) left = l;
    }
    return left;
  }

  // main.js: results — итоги боя и звёзды: 1 — победа, 2 — крепость цела больше чем на stars.fortress,
  // 3 — пороха потрачено не больше stars.powder. Без победы звёзд нет.
  // В бою со stars.allies вторая звезда — все свои корабли на плаву.
  BattleResults results() {
    final st = level!.stars, win = state == 'win';
    final integrity = cfg.scene == 'harbour' ? null : fortressIntegrity();
    return BattleResults(
      win: win,
      message: message,
      sunk: sunk,
      total: cfg.fleet.length,
      sunkTypes: Map.of(sunkTypes),
      routed: routed,
      routedTypes: Map.of(routedTypes),
      shots: shots,
      hits: hits,
      accuracy: shots != 0 ? hits / shots : 0,
      powderSpent: powderSpent,
      integrity: integrity,
      time: time,
      alliesAfloat: allies.where((s) => s.alive).length,
      alliesTotal: allies.length,
      stars: [
        win,
        // В JS null > x — ложь при x ≥ 0 (null → 0)
        win && (st.allies == true ? allies.every((s) => s.alive) : (integrity ?? 0) > st.fortress),
        // stars.powder нет — порога нет (в вебе Infinity)
        win && (st.powder == null || powderSpent <= st.powder!),
      ],
    );
  }
}
