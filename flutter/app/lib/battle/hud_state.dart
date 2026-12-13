/// Неизменяемый снимок значений панели боя (`Render.drawHUD` в `js/render.js`).
///
/// Строится из [Game] каждый кадр; виджеты перестраиваются, только когда снимок изменился (`==`).
library;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import '../data/touch_text.dart';

/// Состояние кнопки «Огонь!».
enum FireState { ready, reloading, repair, noPowder, ended }

/// Полоса своего корабля у ковша.
@immutable
class AllyBar {
  final String name;
  final double frac;
  final bool alive;
  final bool alarm;
  const AllyBar({
    required this.name,
    required this.frac,
    required this.alive,
    required this.alarm,
  });

  @override
  bool operator ==(Object other) =>
      other is AllyBar &&
      other.name == name &&
      other.frac == frac &&
      other.alive == alive &&
      other.alarm == alarm;

  @override
  int get hashCode => Object.hash(name, frac, alive, alarm);
}

@immutable
class HudState {
  final int angle;
  final int store, capacity;
  final bool lowPowder;
  final double? resupply;
  final int charge, maxCharge;
  final String ballName;
  final int? ballCount;
  final bool canCycle;
  final FireState fire;
  final double fireFill;
  final String status;
  final String? timer;
  final bool timerAlarm;
  final double cannonHp;
  final bool cannonRepair;
  final double? fortress;
  final double fortressMin;
  final bool fortressAlarm;
  final int gunsAlive, gunsTotal;
  final String gunsLabel;
  final List<AllyBar> allies;
  final String? hintText;
  final int hintN, hintTotal;

  /// Ключ элемента, который обводит подсказка (`focus` шага), и её плавное появление (0…1, шаг 0,05).
  final String? hintFocus;
  final double hintFade;
  final String state, message;

  const HudState({
    required this.angle,
    required this.store,
    required this.capacity,
    required this.lowPowder,
    required this.resupply,
    required this.charge,
    required this.maxCharge,
    required this.ballName,
    required this.ballCount,
    required this.canCycle,
    required this.fire,
    required this.fireFill,
    required this.status,
    required this.timer,
    required this.timerAlarm,
    required this.cannonHp,
    required this.cannonRepair,
    required this.fortress,
    required this.fortressMin,
    required this.fortressAlarm,
    required this.gunsAlive,
    required this.gunsTotal,
    required this.gunsLabel,
    required this.allies,
    required this.hintText,
    required this.hintN,
    required this.hintTotal,
    this.hintFocus,
    this.hintFade = 1,
    required this.state,
    required this.message,
  });

  static double _q(double v) => (v * 50).round() / 50;

  /// `M:SS`, секунды вверх (`mmss` в JS).
  static String mmss(double t) {
    final n = t.ceil();
    return '${n ~/ 60}:${(n % 60).toString().padLeft(2, '0')}';
  }

  /// Снимок боя; ничего в [g] не меняет.
  factory HudState.from(Game g) {
    final c = g.cannon!, cfg = g.cfg, ps = cfg.powderStore;
    final harbour = cfg.scene == 'harbour';
    final enough = g.canAffordShot();
    final b = cfg.balls[c.ballType]!;
    final left = g.ammoLeft(c.ballType);
    final reloaded = c.reload <= 0;

    final FireState fire;
    if (g.state != 'play') {
      fire = FireState.ended;
    } else if (c.repair > 0) {
      fire = FireState.repair;
    } else if (!reloaded) {
      fire = FireState.reloading;
    } else if (!enough) {
      fire = FireState.noPowder;
    } else {
      fire = FireState.ready;
    }

    final drill = cfg.fleet.every((e) => e.type == 'target');
    final total = cfg.fleet.length;
    final status = drill
        ? 'Потоплено: ${g.sunk} / $total'
        : 'Побеждено: ${g.sunk + g.routed} / $total';
    final remain = g.surviveLeft(), leave = g.leaveLeft();
    final String? timer = remain != null
        ? ' · держаться ${mmss(remain)}'
        : leave != null
        ? ' · уйдёт ${mmss(leave)}'
        : null;

    final integ = g.fortressIntegrity();
    final hint = g.tutorial?.current(g);

    return HudState(
      angle: c.angle.round(),
      store: g.powder,
      capacity: ps.capacity,
      lowPowder: !enough,
      resupply: ps.resupply && g.powder < ps.capacity
          ? _q(g.powderTimer / ps.resupplyEvery)
          : null,
      charge: c.powder,
      maxCharge: g.maxPowder,
      ballName: b.name,
      ballCount: left.isFinite ? left.toInt() : null,
      canCycle: g.ballTypes().length > 1,
      fire: fire,
      fireFill: reloaded ? 1.0 : _q(1 - c.reload / b.reload),
      status: status,
      timer: timer,
      timerAlarm: leave != null && leave < 15,
      cannonHp: c.repair > 0
          ? _q(1 - c.repair / c.repairTotal)
          : _q(c.hp / c.maxHp),
      cannonRepair: c.repair > 0,
      fortress: harbour ? null : _q(integ),
      fortressMin: cfg.lose.fortressMinIntegrity,
      fortressAlarm: integ < cfg.lose.fortressMinIntegrity + 0.15,
      gunsAlive: g.fortGuns.where((f) => f.alive).length,
      gunsTotal: g.fortGuns.length,
      gunsLabel: harbour ? 'Пушки поддержки' : 'Пушки крепости',
      allies: harbour
          ? [
              for (final s in g.allies.take(2))
                AllyBar(
                  name: s.name,
                  frac: s.alive ? _q((s.hp / s.maxHp).clamp(0.0, 1.0)) : 0.0,
                  alive: s.alive,
                  alarm: s.key && s.hp / s.maxHp < 0.35,
                ),
            ]
          : const [],
      hintText: hint == null ? null : touchText(hint.text),
      hintN: hint?.n ?? 0,
      hintTotal: hint?.total ?? 0,
      hintFocus: hint?.focus,
      hintFade: hint == null ? 1.0 : (hint.fade * 20).round() / 20,
      state: g.state,
      message: g.message,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is HudState &&
      other.angle == angle &&
      other.store == store &&
      other.capacity == capacity &&
      other.lowPowder == lowPowder &&
      other.resupply == resupply &&
      other.charge == charge &&
      other.maxCharge == maxCharge &&
      other.ballName == ballName &&
      other.ballCount == ballCount &&
      other.canCycle == canCycle &&
      other.fire == fire &&
      other.fireFill == fireFill &&
      other.status == status &&
      other.timer == timer &&
      other.timerAlarm == timerAlarm &&
      other.cannonHp == cannonHp &&
      other.cannonRepair == cannonRepair &&
      other.fortress == fortress &&
      other.fortressMin == fortressMin &&
      other.fortressAlarm == fortressAlarm &&
      other.gunsAlive == gunsAlive &&
      other.gunsTotal == gunsTotal &&
      other.gunsLabel == gunsLabel &&
      listEquals(other.allies, allies) &&
      other.hintText == hintText &&
      other.hintN == hintN &&
      other.hintTotal == hintTotal &&
      other.hintFocus == hintFocus &&
      other.hintFade == hintFade &&
      other.state == state &&
      other.message == message;

  @override
  int get hashCode => Object.hashAll([
    angle,
    store,
    capacity,
    lowPowder,
    resupply,
    charge,
    maxCharge,
    ballName,
    ballCount,
    canCycle,
    fire,
    fireFill,
    status,
    timer,
    timerAlarm,
    cannonHp,
    cannonRepair,
    fortress,
    fortressMin,
    fortressAlarm,
    gunsAlive,
    gunsTotal,
    gunsLabel,
    Object.hashAll(allies),
    hintText,
    hintN,
    hintTotal,
    hintFocus,
    hintFade,
    state,
    message,
  ]);
}
