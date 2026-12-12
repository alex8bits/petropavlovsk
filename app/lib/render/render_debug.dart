/// Служебные выключатели слоёв рисунка — для замеров на телефоне (счётчик кадров, касание по строке).
/// В обычной игре режим 0: рисуется всё.
library;

import 'dart:ui' as ui;

class RenderDebug {
  static const modes = [
    'all',
    'oldbands',
    'flatsky',
    '-sky',
    '-clouds',
    '-far',
    '-ground',
    '-water',
    '-wclip',
    '-wdepth',
    '-wrays',
    '-wcaus',
    '-wbands',
    '-wfoam',
    '-particles',
    '-ships',
    '-fort',
    'lowq',
  ];
  static int mode = 0;
  static String get name => modes[mode];
  static void next() => mode = (mode + 1) % modes.length;

  /// Слой [layer] выключен в текущем режиме.
  static bool off(String layer) => mode != 0 && modes[mode] == '-$layer';

  /// Время слоёв на процессоре (мкс, скользящее среднее) — для строки счётчика.
  static final Map<String, double> cpu = {};
  static final Stopwatch _sw = Stopwatch()..start();

  /// Замер времени слоёв включён (только при счётчике кадров).
  static bool timing = false;

  /// Новый бой: всё рисуется, замер — по счётчику кадров.
  static void reset({required bool perf}) {
    mode = 0;
    timing = perf;
    cpu.clear();
  }

  /// Выполняет [f] и, если замер включён, учитывает его время под именем [layer].
  static void time(String layer, void Function() f) {
    if (!timing) return f();
    final t0 = _sw.elapsedMicroseconds;
    f();
    final dt = (_sw.elapsedMicroseconds - t0).toDouble();
    cpu[layer] = (cpu[layer] ?? dt) * 0.95 + dt * 0.05;
  }

  /// Самые дорогие слои: «water 2.1 part 1.8 …» (мс).
  static String top([int k = 5]) {
    final e = cpu.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return e.take(k).map((x) => '${x.key} ${(x.value / 1000).toStringAsFixed(1)}').join(' ');
  }

  /// Качество растяжения картинок (режим `lowq` — дешёвое).
  static ui.FilterQuality fq(ui.FilterQuality q) =>
      modes[mode] == 'lowq' ? ui.FilterQuality.low : q;
}
