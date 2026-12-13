/// Сенсорное управление боем: протяжка по полю, удерживаемые кнопки, «Огонь!» (`js/render.js:54-91`).
library;

import 'package:core/core.dart';
import 'package:flutter/material.dart';

import 'hud_state.dart';

/// Логических пикселей протяжки на градус угла (в вебе 8 px). Подобрать на телефоне.
const double kAimPxPerDeg = 8.0;

/// Полупрозрачная тёмная плашка панели боя (общая для controls и hud).
const kHudPlate = Color(0xB31E2228);
const _red = Color(0xFFB3261E);

/// Слой протяжки: палец вверх-вниз по полю меняет угол пушки; отпускание не стреляет.
class AimDragLayer extends StatefulWidget {
  /// Текущий бой (при перезапуске объект меняется).
  final Game Function() game;
  final Widget? child;

  const AimDragLayer({super.key, required this.game, this.child});

  @override
  State<AimDragLayer> createState() => _AimDragLayerState();
}

class _AimDragLayerState extends State<AimDragLayer> {
  final Map<int, double> _lastY = {};

  void _move(PointerMoveEvent e) {
    final last = _lastY[e.pointer];
    if (last == null) return;
    final y = e.position.dy;
    _lastY[e.pointer] = y;
    final g = widget.game();
    final c = g.cannon;
    if (c == null || g.paused || g.state != 'play') return;
    final pc = g.cfg.playerCannon;
    c.angle = (c.angle + (last - y) / kAimPxPerDeg).clamp(
      pc.minAngle,
      pc.maxAngle,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _lastY[e.pointer] = e.position.dy,
      onPointerMove: _move,
      onPointerUp: (e) => _lastY.remove(e.pointer),
      onPointerCancel: (e) => _lastY.remove(e.pointer),
      child: widget.child ?? const SizedBox.expand(),
    );
  }
}

/// Кнопка, пока нажата, держит клавишу поворота в `game.keys`.
class HoldButton extends StatefulWidget {
  final String label;
  final String keyCode;
  final Game Function() game;
  const HoldButton({
    super.key,
    required this.label,
    required this.keyCode,
    required this.game,
  });

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  /// Пальцы, держащие кнопку: клавиша снимается, когда отпущен последний.
  final Set<int> _pointers = {};
  Game? _heldGame;

  void _down(PointerDownEvent e) {
    final g = widget.game();
    if (g.paused || g.state != 'play') return;
    _heldGame = g;
    g.keys.add(widget.keyCode);
    setState(() => _pointers.add(e.pointer));
  }

  void _release(PointerEvent e) {
    if (!_pointers.contains(e.pointer)) return;
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      _heldGame?.keys.remove(widget.keyCode);
      _heldGame = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_pointers.isNotEmpty) _heldGame?.keys.remove(widget.keyCode);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final held = _pointers.isNotEmpty;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: held ? const Color(0xE63C4452) : kHudPlate,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: held ? Colors.white : Colors.white38,
            width: 1.5,
          ),
        ),
        child: Text(
          widget.label,
          style: const TextStyle(color: Colors.white, fontSize: 28),
        ),
      ),
    );
  }
}

/// Кнопка «Огонь!» с заливкой перезарядки; выстрел — по касанию.
class FireButton extends StatelessWidget {
  final HudState state;
  final VoidCallback onFire;

  /// Ключ кнопки для подсветки подсказкой (`focus: 'fire'`).
  final Key? highlightKey;
  const FireButton({
    super.key,
    required this.state,
    required this.onFire,
    this.highlightKey,
  });

  String get _label => switch (state.fire) {
    FireState.ready => 'Огонь!',
    FireState.reloading => 'Заряжаем',
    FireState.repair => 'Ремонт',
    FireState.noPowder => 'Мало пороха',
    FireState.ended => 'Огонь!',
  };

  @override
  Widget build(BuildContext context) {
    final ready = state.fire == FireState.ready;
    final fill = state.fireFill.clamp(0.0, 1.0);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onFire(),
      child: Container(
        key: highlightKey,
        width: 120,
        height: 72,
        decoration: BoxDecoration(
          color: ready ? _red : kHudPlate,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white54, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (!ready)
              Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: fill,
                  widthFactor: 1,
                  child: const ColoredBox(color: Color(0x668A8F99)),
                ),
              ),
            Text(
              _label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
