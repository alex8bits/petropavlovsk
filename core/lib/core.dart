/// Ядро игры «Петропавловск» (чистый Dart).
library;

export 'src/ballistics/ballistics.dart';
export 'src/ballistics/js_math.dart';
export 'src/ballistics/terrain.dart';
export 'src/battle/entities.dart';
export 'src/battle/events.dart';
export 'src/battle/game.dart';
export 'src/battle/particles.dart';
export 'src/battle/results.dart';
export 'src/battle/tutorial.dart';
export 'src/battle/tutorial_fns.dart';
export 'src/bot/bot.dart';
export 'src/config/build_config.dart';
// ShoreConfig скрыт: имя занято пробой (src/probe/probe_config.dart), тесты пробы берут его из core.dart.
export 'src/config/game_config.dart' hide ShoreConfig;
export 'src/config/merge.dart';
export 'src/data/fn_ref.dart';
export 'src/data/game_data.dart';
export 'src/data/levels.dart';
export 'src/data/workshop_data.dart';
export 'src/physics/bricks.dart';
export 'src/physics/physics.dart';
export 'src/physics/physics_config.dart';
export 'src/probe/probe_config.dart';
export 'src/probe/probe_entities.dart';
export 'src/probe/probe_scene.dart';
export 'src/probe/scenarios.dart';
export 'src/profile/profile.dart';
export 'src/profile/settings.dart';
export 'src/profile/storage.dart';
export 'src/profile/upgrades.dart';
export 'src/text/format.dart';
