/// Карта-лоция: PNG-основа и живые точки батарей (по `mapSvg` и `svg.map` веба).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/material.dart';

const _navy = Color(0xFF1D3550);
const _paper = Color(0xFFEFE6CF);
const _numsColor = Color(0xFF4A6078);
const _pulseColor = Color(0xFFB0281A);

/// Цвет точки по классу батареи.
const _dotColors = {
  'locked': Color(0xFF8B96A3),
  'open': Color(0xFFC99A52),
  'done': Color(0xFF4F8A3A),
  'next': Color(0xFFB0281A),
};

/// Длина периода пульса следующей батареи, с.
const mapPulsePeriod = 1.6;

class MapPainter extends CustomPainter {
  MapPainter(this.points, this.pulseT, this.base, [MapLabels? labels]) : labels = labels ?? MapLabels();

  final List<MapPoint> points;

  /// Время в секундах (фаза пульса — `pulseT % 1,6 / 1,6`).
  final double pulseT;
  final ui.Image? base;

  /// Разложенные подписи; без общего кэша — свои на один кадр (освобождаются после рисования).
  final MapLabels labels;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 600;
    final img = base;
    if (img != null) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    _frame(canvas, s);
    labels.ensure(points, s);
    for (var i = 0; i < points.length; i++) {
      _point(canvas, s, points[i], labels._items[i]);
    }
  }

  /// `rect.frame`: x3 y3 594×394, тушь 3 px, пунктир 20/20.
  void _frame(Canvas canvas, double s) {
    final path = Path()..addRect(Rect.fromLTWH(3 * s, 3 * s, 594 * s, 394 * s));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..color = _navy;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 40 * s) {
        canvas.drawPath(m.extractPath(d, math.min(d + 20 * s, m.length)), paint);
      }
    }
  }

  void _point(Canvas canvas, double s, MapPoint p, _Label label) {
    final c = Offset(p.x * s, p.y * s);
    if (p.cls == 'next') {
      final f = (pulseT % mapPulsePeriod) / mapPulsePeriod;
      // ease-out, как CSS `animation: pulse 1.6s ease-out`
      final e = Curves.easeOut.transform(f);
      canvas.drawCircle(
        c,
        13 * s * (0.6 + 0.9 * e),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s * (0.6 + 0.9 * e)
          ..color = _pulseColor.withValues(alpha: 0.9 * (1 - e)),
      );
    }
    canvas.drawCircle(c, 7.5 * s, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(
      c,
      7.5 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s
        ..color = _navy,
    );
    canvas.drawCircle(c, 5 * s, Paint()..color = _dotColors[p.cls] ?? _dotColors['locked']!);

    final left = p.side == 'left';
    final lx = p.x * s + (left ? -12 : 12) * s;
    label.name.paint(canvas, lx, (p.y - 2) * s, left);
    label.nums.paint(canvas, lx, (p.y + 13) * s, left);
  }

  @override
  bool shouldRepaint(MapPainter o) => o.pulseT != pulseT || o.base != base || !identical(o.points, points);
}

/// Подпись с обводкой цвета бумаги: два уже разложенных `TextPainter`.
class _Text {
  _Text(String text, double size, Color color)
      : stroke = _make(
          text,
          size,
          null,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size / 4
            ..strokeJoin = StrokeJoin.round
            ..color = _paper,
        ),
        fill = _make(text, size, color, null);

  final TextPainter stroke, fill;

  static TextPainter _make(String text, double size, Color? color, Paint? fg) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'PTSerif',
            fontSize: size,
            color: color,
            foreground: fg,
            decoration: TextDecoration.none,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  /// [baseline] — y базовой линии, как в SVG; [alignEnd] — текст кончается в [x].
  void paint(Canvas canvas, double x, double baseline, bool alignEnd) {
    final b = fill.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final off = Offset(alignEnd ? x - fill.width : x, baseline - b);
    stroke.paint(canvas, off);
    fill.paint(canvas, off);
  }

  void dispose() {
    stroke.dispose();
    fill.dispose();
  }
}

class _Label {
  _Label(MapPoint p, double s)
      : name = _Text(p.label, 12 * s, _navy),
        nums = _Text(p.nums, 10 * s, _numsColor);
  final _Text name, nums;
}

/// Кэш подписей точек: раскладывается заново только при смене точек или масштаба.
class MapLabels {
  List<MapPoint>? _points;
  double _s = 0;
  List<_Label> _items = const [];

  void ensure(List<MapPoint> points, double s) {
    if (s == _s && _same(points)) return;
    dispose();
    _points = points;
    _s = s;
    _items = [for (final p in points) _Label(p, s)];
  }

  bool _same(List<MapPoint> points) {
    final old = _points;
    if (old == null) return false;
    if (identical(old, points)) return true;
    if (old.length != points.length) return false;
    for (var i = 0; i < old.length; i++) {
      if (old[i].label != points[i].label || old[i].nums != points[i].nums) return false;
    }
    return true;
  }

  void dispose() {
    for (final l in _items) {
      l.name.dispose();
      l.nums.dispose();
    }
    _items = const [];
    _points = null;
  }
}

/// Карта: основа `map_base.png`, точки батарей с пульсом, касание точки.
class MapView extends StatefulWidget {
  const MapView({super.key, required this.points, required this.onTapBattery, this.fixedTime});

  final List<MapPoint> points;
  final void Function(String battery) onTapBattery;

  /// Время для снимков: пульс не идёт.
  final double? fixedTime;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  static const _asset = AssetImage('assets/ui/map_base.png');

  late final AnimationController _pulse;
  ImageStream? _stream;
  late final ImageStreamListener _listener;
  ui.Image? _base;
  final _labels = MapLabels();
  double? _dpr;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    if (widget.fixedTime == null) _pulse.repeat();
    _listener = ImageStreamListener((info, _) {
      if (mounted && !identical(_base, info.image)) setState(() => _base = info.image);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (dpr == _dpr) return;
    _dpr = dpr;
    _stream?.removeListener(_listener);
    _stream = _asset.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _pulse.dispose();
    _labels.dispose();
    super.dispose();
  }

  void _tap(Offset pos, double width) {
    final s = width / 600;
    final reach = math.max(24.0, 13 * s);
    String? best;
    var bestD = reach;
    for (final p in widget.points) {
      final d = (Offset(p.x * s, p.y * s) - pos).distance;
      if (d <= bestD) {
        bestD = d;
        best = p.battery;
      }
    }
    if (best != null) widget.onTapBattery(best);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: UiText.mapLabel,
      child: AspectRatio(
        aspectRatio: 1.5,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x24FFFFFF)),
            ),
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _tap(d.localPosition, box.maxWidth),
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => CustomPaint(
                    size: Size(box.maxWidth, box.maxHeight),
                    painter: MapPainter(
                      widget.points,
                      widget.fixedTime ?? _pulse.value * mapPulsePeriod,
                      _base,
                      _labels,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
