import 'fn_ref.dart';
import 'json_util.dart';

/// Корабль эскадры уровня.
class FleetEntry {
  static const _known = {
    't', 'type', 'stopX', 'x0', 'name', 'flag', 'battleFlag', //
    'speedMul', 'hpMul', 'leaveAt',
  };

  final double t;
  final String type;
  final double stopX;
  final double? x0;
  final String? name;
  final String? flag;
  final String? battleFlag;
  final double? speedMul;
  final double? hpMul;
  final double? leaveAt;
  final Map<String, Object?> extra;

  const FleetEntry({
    required this.t,
    required this.type,
    required this.stopX,
    this.x0,
    this.name,
    this.flag,
    this.battleFlag,
    this.speedMul,
    this.hpMul,
    this.leaveAt,
    this.extra = const {},
  });

  factory FleetEntry.fromJson(Map<String, Object?> j) => FleetEntry(
        t: numD(j['t']),
        type: j['type']! as String,
        stopX: numD(j['stopX']),
        x0: numDOpt(j['x0']),
        name: j['name'] as String?,
        flag: j['flag'] as String?,
        battleFlag: j['battleFlag'] as String?,
        speedMul: numDOpt(j['speedMul']),
        hpMul: numDOpt(j['hpMul']),
        leaveAt: numDOpt(j['leaveAt']),
        extra: extraOf(j, _known),
      );

  Map<String, Object?> toJson() => {
        't': t,
        'type': type,
        'stopX': stopX,
        if (x0 != null) 'x0': x0,
        if (name != null) 'name': name,
        if (flag != null) 'flag': flag,
        if (battleFlag != null) 'battleFlag': battleFlag,
        if (speedMul != null) 'speedMul': speedMul,
        if (hpMul != null) 'hpMul': hpMul,
        if (leaveAt != null) 'leaveAt': leaveAt,
        ...extra,
      };
}

/// Свой корабль на сцене `harbour` (запись `allies` в config батареи).
class AllyDef {
  static const _known = {
    'type', 'x', 'name', 'flag', 'facing', 'key', 'player', 'support', //
    'aimWeight', 'lostMessage', 'hpMul',
  };

  final String type;
  final double x;
  final String name;
  final String flag;
  final double? facing;
  final bool? key;
  final bool? player;
  final bool? support;
  final double? aimWeight;
  final String? lostMessage;
  final double? hpMul;
  final Map<String, Object?> extra;

  const AllyDef({
    required this.type,
    required this.x,
    required this.name,
    required this.flag,
    this.facing,
    this.key,
    this.player,
    this.support,
    this.aimWeight,
    this.lostMessage,
    this.hpMul,
    this.extra = const {},
  });

  factory AllyDef.fromJson(Map<String, Object?> j) => AllyDef(
        type: j['type']! as String,
        x: numD(j['x']),
        name: j['name']! as String,
        flag: j['flag']! as String,
        facing: numDOpt(j['facing']),
        key: j['key'] as bool?,
        player: j['player'] as bool?,
        support: j['support'] as bool?,
        aimWeight: numDOpt(j['aimWeight']),
        lostMessage: j['lostMessage'] as String?,
        hpMul: numDOpt(j['hpMul']),
        extra: extraOf(j, _known),
      );

  Map<String, Object?> toJson() => {
        'type': type,
        'x': x,
        'name': name,
        'flag': flag,
        if (facing != null) 'facing': facing,
        if (key != null) 'key': key,
        if (player != null) 'player': player,
        if (support != null) 'support': support,
        if (aimWeight != null) 'aimWeight': aimWeight,
        if (lostMessage != null) 'lostMessage': lostMessage,
        if (hpMul != null) 'hpMul': hpMul,
        ...extra,
      };
}

/// Условие победы: `sinkAll` или `survive`.
class WinRule {
  final String type;
  final double? time;
  final String? message;

  const WinRule({required this.type, this.time, this.message});

  factory WinRule.fromJson(Map<String, Object?> j) => WinRule(
        type: j['type']! as String,
        time: numDOpt(j['time']),
        message: j['message'] as String?,
      );

  Map<String, Object?> toJson() => {
        'type': type,
        if (time != null) 'time': time,
        if (message != null) 'message': message,
      };
}

/// Пороги звёзд. `powder == null` — без порога (в вебе Infinity).
class StarRules {
  final double fortress;
  final double? powder;
  final bool? allies;

  const StarRules({this.fortress = 0.75, this.powder, this.allies});

  factory StarRules.fromJson(Map<String, Object?> j) => StarRules(
        fortress: j['fortress'] == null ? 0.75 : numD(j['fortress']),
        powder: numDOpt(j['powder']),
        allies: j['allies'] as bool?,
      );
}

/// Подсказка обучения. Функции — ссылками [FnRef].
class TutorialStep {
  final String? focus;
  final double? after;
  final String? text;
  final FnRef? textFn;
  final FnRef? when;
  final FnRef? done;

  const TutorialStep({
    this.focus,
    this.after,
    this.text,
    this.textFn,
    this.when,
    this.done,
  });

  factory TutorialStep.fromJson(Map<String, Object?> j) {
    final text = j['text'];
    return TutorialStep(
      focus: j['focus'] as String?,
      after: numDOpt(j['after']),
      text: text is String ? text : null,
      textFn: FnRef.tryParse(text),
      when: FnRef.tryParse(j['when']),
      done: FnRef.tryParse(j['done']),
    );
  }
}

class LevelDef {
  final String id;
  final int n;
  final int chapter;
  final String battery;
  final String title;
  final String? date;
  final String? briefing;
  final List<String> history;

  /// Сырые переопределения конфига (для глубокого слияния).
  final Map<String, Object?> config;
  final List<FleetEntry> fleet;
  final WinRule win;
  final StarRules stars;
  final List<TutorialStep> tutorial;

  const LevelDef({
    required this.id,
    required this.n,
    required this.chapter,
    required this.battery,
    required this.title,
    this.date,
    this.briefing,
    this.history = const [],
    this.config = const {},
    required this.fleet,
    required this.win,
    required this.stars,
    this.tutorial = const [],
  });

  factory LevelDef.fromJson(Map<String, Object?> j) {
    final h = j['history'];
    final w = j['win'];
    return LevelDef(
      id: j['id']! as String,
      n: (j['n']! as num).toInt(),
      chapter: (j['chapter']! as num).toInt(),
      battery: j['battery']! as String,
      title: j['title']! as String,
      date: j['date'] as String?,
      briefing: j['briefing'] as String?,
      history: h == null
          ? const []
          : h is String
              ? [h]
              : [for (final p in h as List<Object?>) p! as String],
      config: j['config'] == null ? const {} : mapOf(j['config']),
      fleet: [
        for (final e in j['fleet']! as List<Object?>)
          FleetEntry.fromJson(mapOf(e)),
      ],
      win: w == null
          ? const WinRule(type: 'sinkAll')
          : w is String
              ? WinRule(type: w)
              : WinRule.fromJson(mapOf(w)),
      stars: StarRules.fromJson(j['stars'] == null ? {} : mapOf(j['stars'])),
      tutorial: [
        for (final s in (j['tutorial'] as List<Object?>? ?? const []))
          TutorialStep.fromJson(mapOf(s)),
      ],
    );
  }
}

class Battery {
  final String id;
  final String name;
  final String place;
  final String commander;
  final String guns;
  final double mapX;
  final double mapY;
  final String? mapSide;

  /// Сырой config батареи (рельеф, кладка, свои корабли).
  final Map<String, Object?> config;

  const Battery({
    required this.id,
    required this.name,
    required this.place,
    required this.commander,
    required this.guns,
    required this.mapX,
    required this.mapY,
    this.mapSide,
    required this.config,
  });

  factory Battery.fromJson(String id, Map<String, Object?> j) {
    final m = mapOf(j['map']);
    return Battery(
      id: id,
      name: j['name']! as String,
      place: j['place']! as String,
      commander: j['commander']! as String,
      guns: j['guns']! as String,
      mapX: numD(m['x']),
      mapY: numD(m['y']),
      mapSide: m['side'] as String?,
      config: mapOf(j['config']),
    );
  }

  /// Свои корабли (`config.allies`); пусто, если нет.
  List<AllyDef> get allies => [
        for (final a in (config['allies'] as List<Object?>? ?? const []))
          AllyDef.fromJson(mapOf(a)),
      ];
}

class Chapter {
  final String title;
  final int stars;

  const Chapter({required this.title, required this.stars});

  factory Chapter.fromJson(Map<String, Object?> j) => Chapter(
        title: j['title']! as String,
        stars: (j['stars']! as num).toInt(),
      );
}

class Epilogue {
  final String title;
  final List<String> paragraphs;

  const Epilogue({required this.title, required this.paragraphs});

  factory Epilogue.fromJson(Map<String, Object?> j) => Epilogue(
        title: j['title']! as String,
        paragraphs: [
          for (final p in j['paragraphs']! as List<Object?>) p! as String,
        ],
      );
}
