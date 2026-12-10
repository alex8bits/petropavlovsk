/// Экран боя: цикл с фиксированным шагом, пауза, жизненный цикл, итоги (`startBattle`, `frame` в `js/app.js`).
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../launcher_screen.dart';
import 'controls.dart';
import 'hud.dart';
import 'hud_state.dart';
import 'perf.dart';
import 'scene_painter.dart';

const _panel = Color(0xCC1E2228);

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
  final LevelDef level;
  final BattleOptions options;
  /// Вызывается перед каждым шагом боя (только для тестов).
  @visibleForTesting
  final void Function(Game g)? beforeStep;

  /// Предел догона за кадр, с (только для тестов).
  @visibleForTesting
  final double maxCatchUp;

  const BattleScreen({
    super.key,
    required this.level,
    required this.options,
    this.beforeStep,
    this.maxCatchUp = 0.1,
  });

  @override
  State<BattleScreen> createState() => BattleScreenState();
}

class BattleScreenState extends State<BattleScreen>
    with SingleTickerProviderStateMixin {
  late Game game;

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

  BattleResults? results;
  Duration _last = Duration.zero;
  double _acc = 0;

  @override
  void initState() {
    super.initState();
    _startGame();
    hud = ValueNotifier(HudState.from(game));
    _ticker = createTicker(_onTick)..start();
    _lifecycle = AppLifecycleListener(
      onInactive: _pause,
      onHide: _pause,
      onPause: _pause,
    );
  }

  void _startGame() {
    game = Game(widget.options.data, events: const NoEvents());
    game.start(
      widget.level,
      widget.options.profileMap(),
      hints: widget.options.hints,
    );
    game.onEnd = (r) {
      if (mounted) setState(() => results = r);
    };
  }

  @override
  void dispose() {
    _ticker.dispose();
    _lifecycle.dispose();
    game.stop();
    hud.dispose();
    _perfText.dispose();
    _focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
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
    if (widget.options.showPerf && _perf.ready) {
      _perfText.value = _perf.summary(game.physics.world.bodies.length);
    }
  }

  // ---------- Пауза ----------
  void _pause() {
    if (!mounted || game.state != 'play' || game.paused) return;
    game.paused = true;
    game.keys.clear();
    setState(() {});
  }

  void _resume() {
    if (!game.paused) return;
    game.paused = false;
    game.keys.clear();
    setState(() {});
    _focus.requestFocus();
  }

  void _restart() {
    game.stop();
    _startGame();
    results = null;
    _acc = 0;
    hud.value = HudState.from(game);
    setState(() {});
    _focus.requestFocus();
  }

  void _exit() => Navigator.of(context).pop();

  void _onPop() {
    if (results != null || game.state != 'play') {
      _exit();
    } else if (game.paused) {
      _resume();
    } else {
      _pause();
    }
  }

  // ---------- Клавиатура ----------
  static final _turnKeys = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.arrowUp: 'ArrowUp',
    LogicalKeyboardKey.arrowDown: 'ArrowDown',
    LogicalKeyboardKey.keyW: 'KeyW',
    LogicalKeyboardKey.keyS: 'KeyS',
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      if (e is KeyDownEvent && results == null && game.state == 'play') {
        game.paused ? _resume() : _pause();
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onPop();
      },
      child: Scaffold(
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
              if (widget.options.showPerf)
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
              if (results == null) Positioned.fill(child: _endBanner()),
              if (game.paused && results == null)
                Positioned.fill(child: _pauseOverlay()),
              if (results != null)
                Positioned.fill(child: _resultsOverlay(results!)),
            ],
          ),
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

  Widget _button(String label, VoidCallback onTap) {
    return SizedBox(
      height: 48,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(160, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: onTap,
        child: Text(label),
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Stack(
      children: [
        const ModalBarrier(dismissible: false, color: Color(0x66000000)),
        Center(
          child: SingleChildScrollView(
            child: Material(
              color: _panel,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: DefaultTextStyle(
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pauseOverlay() {
    return _card([
      const Text(
        'Пауза',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      _button('Продолжить', _resume),
      const SizedBox(height: 8),
      _button('Начать бой заново', _restart),
      const SizedBox(height: 8),
      _button('К выбору боя', _exit),
    ]);
  }

  Widget _resultsOverlay(BattleResults r) {
    final lines = <String>[
      'Потоплено ${r.sunk} из ${r.total}${r.routed > 0 ? ' (ушли разбитыми: ${r.routed})' : ''}',
      'Точность ${(r.accuracy * 100).round()}%',
      'Порох ${r.powderSpent}',
      r.integrity != null
          ? 'Крепость ${(r.integrity! * 100).round()}%'
          : 'Свои на плаву ${r.alliesAfloat} / ${r.alliesTotal}',
    ];
    return _card([
      Text(
        r.win ? 'Победа' : 'Поражение',
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      if (r.message.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.message)),
      const SizedBox(height: 8),
      for (final l in lines) Text(l),
      const SizedBox(height: 8),
      Text(
        r.stars.map((s) => s ? '★' : '☆').join(' '),
        style: const TextStyle(fontSize: 32, color: Color(0xFFE8B84A)),
      ),
      const SizedBox(height: 12),
      _button('Ещё раз', _restart),
      const SizedBox(height: 8),
      _button('К выбору боя', _exit),
    ]);
  }
}
