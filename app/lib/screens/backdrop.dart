import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_controller.dart';
import '../battle/camera.dart';

const _sky = Color(0xFF9CC3DD);
const _ground = Color(0xFFB59A6A);
const _waterFill = Color(0xAA2F6D8C);
const _waterLine = Color(0xFFD8EEF7);
const _abyss = Color(0xFF0D1620);

/// Фон экранов: небо и море с волнами; на брифинге — ещё и берег батареи этого боя.
/// Без [controller] рисует море с запасными волнами. Пока идёт бой, не рисуется (бой сам рисует сцену).
class ScreenBackdrop extends StatefulWidget {
  const ScreenBackdrop({super.key, this.controller, this.fixedTime});

  final AppController? controller;

  /// Время волн для снимков; задано — часы не идут.
  final double? fixedTime;

  @override
  State<ScreenBackdrop> createState() => _ScreenBackdropState();
}

class _ScreenBackdropState extends State<ScreenBackdrop> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);

  String? _cfgKey;
  GameConfig? _cfg;
  List<Vec>? _terrain;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    final fixed = widget.fixedTime;
    if (fixed != null) _time.value = fixed;
    widget.controller?.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(ScreenBackdrop old) {
    super.didUpdateWidget(old);
    final fixed = widget.fixedTime;
    if (fixed != null) _time.value = fixed;
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_sync);
      widget.controller?.addListener(_sync);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_sync);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  bool get _visible => widget.controller?.game == null;

  /// Часы идут только пока фон виден.
  void _sync() {
    final run = _visible && widget.fixedTime == null;
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  /// Конфигурация берега: пересобирается только при смене боя брифинга.
  void _config(AppController c) {
    final briefing = c.screen == AppScreen.briefing ? c.briefingLevel : null;
    final level = briefing ?? c.data.levels.list.first;
    final key = '${level.id}|${briefing != null}';
    if (key == _cfgKey) return;
    _cfgKey = key;
    final cfg = buildConfig(c.data, level, c.profile.data);
    _cfg = cfg;
    _terrain = briefing != null ? Terrain(cfg).points : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c == null) {
      return CustomPaint(
        size: Size.infinite,
        painter: _BackdropPainter(null, null, _time),
      );
    }
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (!_visible) return const SizedBox.expand(child: ColoredBox(color: _abyss));
        _config(c);
        return CustomPaint(
          size: Size.infinite,
          painter: _BackdropPainter(
            _cfg,
            _terrain,
            _time,
          ),
        );
      },
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.cfg, this.ground, this.time) : super(repaint: time);

  final GameConfig? cfg;
  final List<Vec>? ground;
  final ValueListenable<double> time;

  double _waterY(double x, double t) {
    final w = cfg?.water;
    if (w == null) return 0.2 * _sin(x, 16, 2, t) + 0.12 * _sin(x, 7, 1.4, t);
    var y = w.level;
    for (final v in w.waves) {
      y += v.amp * _sin(x, v.length, v.speed, t);
    }
    return y;
  }

  static double _sin(double x, double len, double speed, double t) {
    final k = 6.283185307179586 / len;
    return math.sin(k * x - k * speed * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cam = cfg != null ? BattleCamera.forGame(size, cfg!) : BattleCamera(size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _sky);

    final pts = ground;
    if (pts != null && pts.isNotEmpty) {
      final bottomY = cam.minY - 1;
      final right = math.max(cam.maxX + 1, pts.last.x);
      final path = Path()
        ..moveTo(cam.sx(cam.minX - 1), cam.sy(bottomY))
        ..lineTo(cam.sx(cam.minX - 1), cam.sy(pts.first.y));
      for (final v in pts) {
        path.lineTo(cam.sx(v.x), cam.sy(v.y));
      }
      path
        ..lineTo(cam.sx(right), cam.sy(pts.last.y))
        ..lineTo(cam.sx(right), cam.sy(bottomY))
        ..close();
      canvas.drawPath(path, Paint()..color = _ground);
    }

    final t = time.value;
    final sea = Path();
    final line = Path();
    final step = math.max(0.25, 4 / cam.scale);
    var first = true;
    for (var x = cam.minX - 1; x <= cam.maxX + 1 + step; x += step) {
      final p = cam.p(x, _waterY(x, t));
      if (first) {
        sea.moveTo(p.dx, p.dy);
        line.moveTo(p.dx, p.dy);
        first = false;
      } else {
        sea.lineTo(p.dx, p.dy);
        line.lineTo(p.dx, p.dy);
      }
    }
    sea
      ..lineTo(size.width + 4 * step * cam.scale, size.height + 2)
      ..lineTo(-4 * step * cam.scale, size.height + 2)
      ..close();
    canvas.drawPath(sea, Paint()..color = _waterFill);
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _waterLine,
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter o) => o.cfg != cfg || o.ground != ground;
}
