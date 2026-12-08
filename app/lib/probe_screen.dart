import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:forge2d/forge2d.dart' hide Transform;

/// Экран пробы: крутит [ProbeScene] в реальном времени, рисует тела
/// многоугольниками; касание стреляет ядром, сверху — время шага физики.
class ProbeScreen extends StatefulWidget {
  const ProbeScreen({super.key});

  @override
  State<ProbeScreen> createState() => _ProbeScreenState();
}

class _ProbeScreenState extends State<ProbeScreen>
    with SingleTickerProviderStateMixin {
  static const double _dt = 1 / 60;
  static const List<(String, String)> _scenes = [
    ('S2', 'S2 стена'),
    ('S3', 'S3 фрегат'),
    ('S5', 'S5 нагрузка'),
  ];

  late final Ticker _ticker;
  final _repaint = _Repaint();
  late String _id;
  late ProbeScene _scene;
  late ScenarioRun _run;
  Duration _last = Duration.zero;
  double _acc = 0;

  // Оверлей обновляется раз в 0,5 с
  String _stats = '';
  int _frames = 0;
  double _statsAcc = 0;

  @override
  void initState() {
    super.initState();
    _load('S2');
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _load(String id) {
    _id = id;
    _scene = createScene(id, seed: 1);
    _run = buildScenario(id, _scene);
    _acc = 0;
    _frames = 0;
    _statsAcc = 0;
    _stats = '';
  }

  void _onTick(Duration elapsed) {
    final delta = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _acc += math.min(0.1, delta);
    while (_acc >= _dt) {
      _run.scheduledShots();
      _scene.step(_dt);
      _acc -= _dt;
    }
    _frames++;
    _statsAcc += delta;
    _repaint.notify();
    if (_statsAcc >= 0.5) {
      final fps = _frames / _statsAcc;
      _frames = 0;
      _statsAcc = 0;
      setState(() => _stats = _format(fps));
    }
  }

  String _format(double fps) {
    final t = _scene.timings;
    String f(double v) => v.toStringAsFixed(2);
    return 'step mean / p95: ${f(t.meanMs)} / ${f(t.p95Ms)} ms\n'
        'forces / world / joints: ${f(t.forcesMs)} / ${f(t.worldMs)} / ${f(t.jointsMs)} ms\n'
        'bodies ${_scene.physics.world.bodies.length}   joints ${_scene.jointsAlive}\n'
        'integrity ${_scene.integrity().toStringAsFixed(3)}   FPS ${fps.toStringAsFixed(0)}';
  }

  void _onTapDown(TapDownDetails d, Size size) {
    final cam = _Camera(size);
    final y = cam.worldY(d.localPosition.dy).clamp(8.5, 12.0);
    _scene.fire('iron', 14, y, -20, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) {
                final size = Size(c.maxWidth, c.maxHeight);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _onTapDown(d, size),
                  child: CustomPaint(
                    size: size,
                    painter: _ScenePainter(() => _scene, _repaint),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final (id, label) in _scenes)
                    ButtonSegment(value: id, label: Text(label)),
                ],
                selected: {_id},
                onSelectionChanged: (s) => setState(() => _load(s.first)),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.all(8),
                padding: const EdgeInsets.all(6),
                color: const Color(0x99000000),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _stats,
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    OutlinedButton(
                      onPressed: _scene.timings.reset,
                      child: const Text('Сброс замера'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Repaint extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Камера веба: мир 48 × 27 м, низ −5,5, мир по центру экрана.
class _Camera {
  _Camera(Size size)
    : scale = math.min(size.width / 48, size.height / 27),
      left = (size.width - 48 * math.min(size.width / 48, size.height / 27)) / 2,
      top = (size.height - 27 * math.min(size.width / 48, size.height / 27)) / 2;

  final double scale, left, top;

  double sx(double x) => left + x * scale;
  double sy(double y) => top + (21.5 - y) * scale;
  double worldY(double py) => 21.5 - (py - top) / scale;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, Listenable repaint) : super(repaint: repaint);

  final ProbeScene Function() scene;

  static final _sky = Paint()..color = const Color(0xFF9CC3DD);
  static final _sea = Paint()..color = const Color(0xFF2F6D8C);
  static final _brick = Paint()..color = const Color(0xFFB8AB92);
  static final _board = Paint()..color = const Color(0xFF9A6B3C);
  static final _hull = Paint()..color = const Color(0xFF4E3220);
  static final _ground = Paint()..color = const Color(0xFFD9C48C);
  static final _ball = Paint()..color = const Color(0xFF111111);
  static final _other = Paint()..color = const Color(0xFFFF00FF);

  Paint _paintFor(Body b) {
    final u = b.userData;
    if (u is Brick) return u.owner == null ? _brick : _board;
    if (u is ProbeShip) return _hull;
    if (u is Ground) return _ground;
    if (u is ProbeBall) return _ball;
    return _other;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = scene();
    final cam = _Camera(size);
    final seaY = cam.sy(2.6);

    canvas.drawRect(Offset.zero & size, _sky);
    canvas.drawRect(Rect.fromLTRB(0, seaY, size.width, size.height), _sea);

    // Линия воды волны, заливка ниже, на ширину мира
    final water = Path()..moveTo(cam.sx(0), size.height);
    for (double x = 0; x <= 48.001; x += 0.5) {
      water.lineTo(cam.sx(x), cam.sy(s.physics.waterY(x)));
    }
    water
      ..lineTo(cam.sx(48), size.height)
      ..close();
    canvas.drawPath(water, Paint()..color = const Color(0xFF3C86AA));
    canvas.drawPath(
      water,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFD8EEF7),
    );

    for (final body in s.physics.world.bodies) {
      final paint = _paintFor(body);
      for (final fix in body.fixtures) {
        final shape = fix.shape;
        if (shape is PolygonShape) {
          final path = Path();
          for (int i = 0; i < shape.vertices.length; i++) {
            final p = body.worldPoint(shape.vertices[i]);
            if (i == 0) {
              path.moveTo(cam.sx(p.x), cam.sy(p.y));
            } else {
              path.lineTo(cam.sx(p.x), cam.sy(p.y));
            }
          }
          path.close();
          canvas.drawPath(path, paint);
        } else if (shape is CircleShape) {
          final c = body.worldPoint(shape.position);
          canvas.drawCircle(
            Offset(cam.sx(c.x), cam.sy(c.y)),
            shape.radius * cam.scale,
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => true;
}
