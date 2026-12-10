/// События боя, которые в вебе превращаются в звук (`Sound.event(name, {x, power})`).
library;

/// Приёмник событий боя. Ядро игры только сообщает о событии; звук, запись и
/// молчание (бот, прогон без отрисовки) — дело реализации.
///
/// Имена событий (откуда в вебе — `js/main.js`, `Sound.event`):
///
/// | имя | что произошло |
/// |---|---|
/// | `blast` | взрыв бомбы |
/// | `splash` | падение ядра в воду |
/// | `stone` | удар по камню (кладка, земля) |
/// | `wood` | удар по дереву (корпус, доски) |
/// | `metal` | удар по металлу (пушка, колесо) |
/// | `earth` | удар по земляному валу |
/// | `fortShot` | выстрел пушки крепости |
/// | `crash` | обрушение, треск мачты или колеса |
/// | `ignite` | возгорание |
/// | `sink` | корабль пошёл ко дну |
/// | `empty` | выстрела нет (не хватает пороха, перезарядка) |
/// | `shot` | выстрел игрока |
/// | `enemyShot` | выстрел корабля |
/// | `repaired` | пушка отремонтирована |
/// | `win` | победа |
/// | `lose` | поражение |
/// | `hint` | подсказка обучения |
///
/// В вебе `power` по умолчанию 1 (`Sound.play(name, {x = null, power = 1})`),
/// `x` по умолчанию нет (null).
abstract class GameEvents {
  const GameEvents();

  void sound(String name, {double? x, double power = 1});
}

/// Молчит: для бота и прогонов без звука.
class NoEvents extends GameEvents {
  const NoEvents();

  @override
  void sound(String name, {double? x, double power = 1}) {}
}

/// Записывает события в журнал (для тестов).
class RecordingEvents extends GameEvents {
  RecordingEvents();

  final List<({String name, double? x, double power})> log = [];

  @override
  void sound(String name, {double? x, double power = 1}) {
    log.add((name: name, x: x, power: power));
  }
}
