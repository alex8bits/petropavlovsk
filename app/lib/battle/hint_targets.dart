/// Подсветка элементов панели боя подсказками обучения (`drawHint` и `Render.hud[focus]` в `js/render.js`).
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'camera.dart';
import 'hud_state.dart';

/// Ключи `focus` шагов обучения (`js/tutorial.js`), кроме `cannon` — тот обводит пушку на поле.
const kHintKeys = [
  'angle',
  'store',
  'powder',
  'ball',
  'fire',
  'status',
  'cannonHp',
  'fortress',
  'fortGuns',
  'allies',
];

/// Ключи элементов панели: HUD ставит их на свои виджеты, [HintHighlight] находит по ним прямоугольники.
class HintTargets {
  final Map<String, GlobalKey> keys = {
    for (final k in kHintKeys) k: GlobalKey(debugLabel: 'hint:$k'),
  };

  /// Ключ элемента для `Widget.key`.
  GlobalKey key(String focus) => keys[focus]!;

  /// Прямоугольник элемента в координатах [layer] или `null`, если его нет на экране.
  Rect? rectIn(String focus, RenderBox layer) {
    final ro = keys[focus]?.currentContext?.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize || !layer.attached) {
      return null;
    }
    final topLeft = layer.globalToLocal(ro.localToGlobal(Offset.zero));
    final bottomRight = layer.globalToLocal(
      ro.localToGlobal(ro.size.bottomRight(Offset.zero)),
    );
    return Rect.fromPoints(topLeft, bottomRight);
  }
}

/// Золотая пульсирующая обводка элемента, названного в подсказке. Не ловит касания.
class HintHighlight extends StatefulWidget {
  final Game Function() game;
  final ValueListenable<HudState> hud;
  final HintTargets targets;

  /// Перерисовка каждый кадр боя.
  final Listenable repaint;

  const HintHighlight({
    super.key,
    required this.game,
    required this.hud,
    required this.targets,
    required this.repaint,
  });

  @override
  State<HintHighlight> createState() => _HintHighlightState();
}

class _HintHighlightState extends State<HintHighlight> {
  final _layer = GlobalKey(debugLabel: 'hint:layer');

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        key: _layer,
        size: Size.infinite,
        painter: HintPainter(
          game: widget.game,
          hud: widget.hud,
          targets: widget.targets,
          layer: () {
            final ro = _layer.currentContext?.findRenderObject();
            return ro is RenderBox ? ro : null;
          },
          repaint: widget.repaint,
        ),
      ),
    );
  }
}

/// Рисует обводку; [shapeFor] — форма для тестов.
class HintPainter extends CustomPainter {
  final Game Function() game;
  final ValueListenable<HudState> hud;
  final HintTargets targets;
  final RenderBox? Function() layer;

  HintPainter({
    required this.game,
    required this.hud,
    required this.targets,
    required this.layer,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const _pad = 4.0, _radius = 6.0, _width = 3.0;

  /// Круг (`cannon`) или скруглённый прямоугольник обводки; `null` — рисовать нечего.
  ({Rect? rect, Offset? center, double r})? shapeFor(Size size) {
    final h = hud.value, focus = h.hintFocus;
    final g = game();
    if (focus == null || h.hintText == null) return null;
    if (focus == 'cannon') {
      final c = g.cannon;
      if (c == null) return null;
      final cam = BattleCamera.forGame(size, g.cfg);
      return (
        rect: null,
        center: cam.p(c.pivot.x + 0.4, c.pivot.y + 0.3),
        r: 2.2 * cam.scale,
      );
    }
    final lay = layer();
    if (lay == null) return null;
    final r = targets.rectIn(focus, lay);
    if (r == null) return null;
    return (rect: r.inflate(_pad), center: null, r: 0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shape = shapeFor(size);
    if (shape == null) return;
    final pulse = 0.65 + 0.35 * math.sin(game().physics.time * 6);
    final alpha = (pulse * hud.value.hintFade).clamp(0.0, 1.0);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..color = const Color(0xFFF0C060).withValues(alpha: alpha);
    if (shape.center != null) {
      canvas.drawCircle(shape.center!, shape.r, paint);
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(shape.rect!, const Radius.circular(_radius)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(HintPainter old) => true;
}
