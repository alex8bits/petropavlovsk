part of 'game.dart';

/// Стрельба, пушка игрока, порох и покупные ядра (`js/main.js`, раздел «Стрельба»).
extension GamePlayer on Game {
  // main.js: fireBall
  // acc — множители разброса (у пушки игрока — от прокачки точности)
  // side — чьё сопротивление воздуха (cfg.airDrag): 'player' | 'support' | 'enemy'
  Ball fireBall(
    Object owner,
    String typeKey,
    double x,
    double y,
    double angle,
    int powder, [
    ({double angle, double speed}) acc = (angle: 1.0, speed: 1.0),
    String? side,
  ]) {
    side ??= owner == 'player' ? 'player' : 'enemy';
    final b = cfg.balls[typeKey]!;
    // Разброс: ядро неровное, порох горит неодинаково. Сумма двух случайных — чаще ближе к центру.
    double r() => rng.nextDouble() + rng.nextDouble() - 1; // от -1 до 1
    angle += r() * b.spread * acc.angle * math.pi / 180;
    final v = cfg.powderSpeed[powder] * b.speedMul * (1 + r() * b.speedSpread * acc.speed);
    final dx = math.cos(angle), dy = math.sin(angle);
    final ball = entities.createBall(typeKey, owner, x, y, dx * v, dy * v, born: time);
    ball.drag = dragK(side, typeKey);
    balls.add(ball);
    particles.gunSmoke(x, y, dx, dy, powder);
    return ball;
  }

  // main.js: breakPlayerCannon — пушка игрока разбита: не стреляет, пока расчёт её не починит
  void breakPlayerCannon(PlayerCannon c) {
    c.hp = 0;
    c.repairTotal = cfg.playerCannon.repairTime;
    c.repair = c.repairTotal;
    particles.smoke(c.pivot.x, c.pivot.y, 0, 1, 12);
  }

  // main.js: canAffordShot — хватает ли пороха на выстрел с выбранным зарядом
  bool canAffordShot() => powder >= cannon!.powder;

  // main.js: playerAccuracy — прокачка задаёт разброс чугунного ядра, остальные — в той же пропорции
  ({double angle, double speed}) playerAccuracy() {
    final pc = cfg.playerCannon, iron = cfg.balls['iron']!;
    return (angle: pc.spread / iron.spread, speed: pc.speedSpread / iron.speedSpread);
  }

  // main.js: ammoLeft — сколько ядер этого типа можно выпустить (бесконечно — чугунное)
  double ammoLeft(String type) => type == 'iron' ? double.infinity : (ammo[type] ?? 0).toDouble();

  // main.js: ballTypes — чугунное и покупные (порядок AMMO), пока не кончились
  List<String> ballTypes() => ['iron', ...data.workshop.ammo.keys.where((t) => ammoLeft(t) > 0)];

  // main.js: cycleBall — следующий тип ядра (Q): по кругу среди доступных
  void cycleBall() {
    final list = ballTypes(), c = cannon!;
    c.ballType = list[(list.indexOf(c.ballType) + 1) % list.length];
  }

  // main.js: playerFire
  void playerFire() {
    final c = cannon!;
    if (state != 'play' || c.reload > 0 || c.hp <= 0) return;
    if (!canAffordShot()) {
      events.sound('empty'); // мало пороха — не стреляем, заряд не урезаем
      return;
    }
    if (ammoLeft(c.ballType) <= 0) c.ballType = 'iron';
    powder -= c.powder;
    powderSpent += c.powder;
    shots++;
    final a = c.angle * math.pi / 180;
    final l = cfg.playerCannon.barrelLength;
    final type = c.ballType;
    fireBall('player', type, c.pivot.x + math.cos(a) * l, c.pivot.y + math.sin(a) * l, a, c.powder, playerAccuracy());
    events.sound('shot', x: c.pivot.x, power: c.powder / maxPowder);
    if (type != 'iron') {
      ammo[type] = ammo[type]! - 1;
      if ((ammoGift[type] ?? 0) > 0) {
        ammoGift[type] = ammoGift[type]! - 1;
      } else {
        onAmmoSpent?.call(type);
      }
      if (ammo[type]! <= 0) c.ballType = 'iron'; // кончились — дальше чугунными
    }
    c.reload = cfg.balls[type]!.reload;
    c.recoil = 1;
  }

  // main.js: dragK — коэффициент сопротивления воздуха (1/м) для стороны и типа ядра
  double dragK(String side, String typeKey) => ballistics.dragK(side, typeKey);
}
