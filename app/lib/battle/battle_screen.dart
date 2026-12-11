/// Экран боя: цикл с фиксированным шагом, пауза, жизненный цикл, итоги (`startBattle`, `frame` в `js/app.js`).
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import 'controls.dart';
import 'hud.dart';
import 'hud_state.dart';
import 'perf.dart';
import 'scene_painter.dart';

/// Перерисовка по требованию цикла.
class _Repaint extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// [ScenePainter] с замером времени рисования.
class _TimedPainter extends CustomPainter {
  _TimedPainter(this.inner, this.perf, Listenable repaint)
    : super(repaint: repaint);

  final ScenePainter inner;
  final PerfMeter perf;

  @override
  void paint(Canvas canvas, Size size) {
    final sw = Stopwatch()..start();
    inner.paint(canvas, size);
    perf.paintTime(sw.elapsed);
  }

  @override
  bool shouldRepaint(_TimedPainter old) => true;
}

class BattleScreen extends StatefulWidget {
  final AppController controller;

  /// Вызывается перед каждым шагом боя (только для тестов).
  @visibleForTesting
  final void Function(Game g)? beforeStep;

  /// Предел догона за кадр, с (только для тестов).
  @visibleForTesting
  final double maxCatchUp;

  const BattleScreen({
    super.key,
    required this.controller,
    this.beforeStep,
    this.maxCatchUp = 0.1,
  });

  @override
  State<BattleScreen> createState() => BattleScreenState();
}

class BattleScreenState extends State<BattleScreen>
    with SingleTickerProviderStateMixin {
  AppController get _c => widget.controller;
  Game get game => _c.game!;

  /// Бой — для тестов.
  @visibleForTesting
  Game get currentGame => game;

  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  final _repaint = _Repaint();
  final _perf = PerfMeter();
  final ValueNotifier<String> _perfText = ValueNotifier('');
  late final ValueNotifier<HudState> hud;
  final FocusNode _focus = FocusNode(debugLabel: 'battle');

  Duration _last = Duration.zero;
  double _acc = 0;
  AppScreen _prevScreen = AppScreen.battle;

  @override
  void initState() {
    super.initState();
    hud = ValueNotifier(HudState.from(game));
    _prevScreen = _c.screen;
    _c.addListener(_onController);
    _ticker = createTicker(_onTick)..start();
    _lifecycle = AppLifecycleListener(
      onInactive: _pause,
      onHide: _pause,
      onPause: _pause,
    );
  }

  @override
  void dispose() {
    _c.removeListener(_onController);
    _ticker.dispose();
    _lifecycle.dispose();
    hud.dispose();
    _perfText.dispose();
    _focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    // Контроллер мог уже остановить бой (итоги → «Эпилог»/«На карту»), а экран боя ещё не снят.
    if (_c.game == null) return;
    final delta = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _acc += math.min(widget.maxCatchUp, delta);
    final dt = game.cfg.world.step;
    final sw = Stopwatch()..start();
    while (_acc >= dt) {
      if (game.active && !game.paused) {
        widget.beforeStep?.call(game);
        game.step(dt);
      }
      _acc -= dt;
    }
    _perf.stepTime(sw.elapsed);
    _perf.frame(delta);
    hud.value = HudState.from(game);
    _repaint.notify();
    if (_c.showPerf && _perf.ready) {
      _perfText.value = _perf.summary(game.physics.world.bodies.length);
    }
  }

  /// Возврат на экран боя (из паузы любой кнопкой) — вернуть фокус клавиатуре.
  void _onController() {
    final now = _c.screen;
    final back = now == AppScreen.battle && _prevScreen != AppScreen.battle;
    _prevScreen = now;
    if (!back) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  // ---------- Пауза ----------
  void _pause() {
    if (!mounted) return;
    _c.pause();
  }

  void _resume() {
    _c.resume();
    _focus.requestFocus();
  }

  // ---------- Клавиатура ----------
  static final _turnKeys = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.arrowUp: 'ArrowUp',
    LogicalKeyboardKey.arrowDown: 'ArrowDown',
    LogicalKeyboardKey.keyW: 'KeyW',
    LogicalKeyboardKey.keyS: 'KeyS',
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (_c.screen != AppScreen.battle && _c.screen != AppScreen.pause) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      if (e is KeyDownEvent) {
        _c.screen == AppScreen.pause ? _resume() : _pause();
      }
      return KeyEventResult.handled;
    }
    final code = _turnKeys[k];
    if (code != null) {
      if (e is KeyUpEvent) {
        game.keys.remove(code);
      } else if (!game.paused && game.state == 'play') {
        game.keys.add(code);
      }
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent || game.paused || game.state != 'play') {
      return KeyEventResult.ignored;
    }
    final c = game.cannon;
    if (c == null) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.space) {
      game.playerFire();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      c.powder = (c.powder - 1).clamp(1, game.maxPowder);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      c.powder = (c.powder + 1).clamp(1, game.maxPowder);
    } else if (k == LogicalKeyboardKey.keyQ) {
      game.cycleBall();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------- Сборка ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          autofocus: true,
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _TimedPainter(
                    ScenePainter(() => game, _repaint),
                    _perf,
                    _repaint,
                  ),
                ),
              ),
              Positioned.fill(child: buildHud(context)),
              if (_c.showPerf)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 4,
                  child: IgnorePointer(
                    child: ValueListenableBuilder<String>(
                      valueListenable: _perfText,
                      builder: (_, t, __) => Text(
                        t,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: Colors.white,
                          shadows: [Shadow(blurRadius: 2)],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_c.screen == AppScreen.battle)
                Positioned.fill(child: _endBanner()),
            ],
          ),
        ),
    );
  }

  /// Протяжка по полю под панелями, поверх канваса.
  Widget buildHud(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: AimDragLayer(game: () => game)),
        Positioned.fill(
          child: BattleHud(
            game: () => game,
            hud: hud,
            onPause: () {
              _pause();
              _focus.requestFocus();
            },
          ),
        ),
      ],
    );
  }

  /// Затемнение и крупная надпись после конца боя, до появления итогов.
  Widget _endBanner() {
    return ValueListenableBuilder<HudState>(
      valueListenable: hud,
      builder: (context, h, _) {
        if (h.state == 'play') return const SizedBox.shrink();
        final win = h.state == 'win';
        return IgnorePointer(
          child: ColoredBox(
            color: const Color(0x66000000),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    win ? 'Победа' : 'Поражение',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    h.message,
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
