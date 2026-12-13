/// Панель боя виджетами (`Render.drawHUD` в `js/render.js`). Строится только из [HudState].
library;

import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/material.dart';

import 'controls.dart';
import 'hint_targets.dart';
import 'hud_state.dart';

const _alarm = Color(0xFFFF6B5E);
const _gold = Color(0xFFE8B84A);

class BattleHud extends StatelessWidget {
  final Game Function() game;
  final ValueNotifier<HudState> hud;
  final VoidCallback onPause;

  /// Ключи элементов для подсветки подсказками; без них подсветки нет.
  final HintTargets? targets;
  const BattleHud({
    super.key,
    required this.game,
    required this.hud,
    required this.onPause,
    this.targets,
  });

  /// Элемент панели, на который может указывать подсказка.
  Widget _target(String focus, Widget child) => targets == null
      ? child
      : KeyedSubtree(key: targets!.key(focus), child: child);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HudState>(
      valueListenable: hud,
      builder: (context, h, _) {
        final play = h.state == 'play';
        return SafeArea(
          minimum: const EdgeInsets.all(8),
          child: LayoutBuilder(
            builder: (context, box) {
              // Плашка подсказки по центру: между левой колонкой (ряд пороха,
              // 48 + 4 на кнопку) и правой (200); не шире половины экрана.
              final left = math.max(h.maxCharge * 52.0, 170.0);
              final side = math.max(left, 200.0);
              final free = box.maxWidth - 2 * side - 16;
              final cramped = free < 160;
              final hintW = math.min(box.maxWidth * 0.5, math.max(160.0, free));
              return Stack(
                children: [
                  Positioned(left: 0, top: 0, child: _leftColumn(h)),
                  Positioned(right: 0, top: 0, child: _rightColumn(h)),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: Material(
                              color: kHudPlate,
                              borderRadius: BorderRadius.circular(8),
                              child: InkWell(
                                canRequestFocus: false,
                                borderRadius: BorderRadius.circular(8),
                                onTap: onPause,
                                child: const Center(
                                  child: Text(
                                    '⏸',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (h.hintText != null) ...[
                            // Места по бокам нет — плашка ниже левой колонки.
                            SizedBox(height: cramped ? 190 : 6),
                            Opacity(
                              opacity: h.hintFade,
                              child: IgnorePointer(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: hintW),
                                  child: _box(
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          h.hintText!,
                                          textAlign: TextAlign.center,
                                          style: _t(),
                                        ),
                                        if (h.hintTotal > 0)
                                          Text(
                                            '${h.hintN} / ${h.hintTotal}',
                                            style: _t(color: Colors.white70),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (play) ...[
                    Positioned(
                      left: 0,
                      bottom: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HoldButton(
                            label: '▲',
                            keyCode: 'ArrowUp',
                            game: game,
                          ),
                          const SizedBox(height: 6),
                          HoldButton(
                            label: '▼',
                            keyCode: 'ArrowDown',
                            game: game,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: FireButton(
                        highlightKey: targets?.key('fire'),
                        state: h,
                        onFire: () {
                          final g = game();
                          if (!g.paused && g.state == 'play') g.playerFire();
                        },
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        );
      },
    );
  }

  static TextStyle _t({Color color = Colors.white, FontWeight? weight}) =>
      TextStyle(color: color, fontSize: 14, fontWeight: weight, height: 1.2);

  static Widget _box(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: kHudPlate,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: child,
    ),
  );

  static Widget _bar(double frac, Color color, {double? mark}) {
    return SizedBox(
      height: 6,
      child: LayoutBuilder(
        builder: (_, c) => Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Colors.white24)),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: c.maxWidth * frac.clamp(0.0, 1.0),
              child: ColoredBox(color: color),
            ),
            if (mark != null)
              Positioned(
                left: c.maxWidth * mark.clamp(0.0, 1.0) - 1,
                top: 0,
                bottom: 0,
                width: 2,
                child: const ColoredBox(color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  Widget _leftColumn(HudState h) {
    final play = h.state == 'play';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IgnorePointer(
          child: _box(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _target(
                  'angle',
                  Text('Угол ${h.angle}°', style: _t(weight: FontWeight.bold)),
                ),
                _target(
                  'store',
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Склад ${h.store} / ${h.capacity} меш.',
                        style: _t(color: h.lowPowder ? _alarm : Colors.white),
                      ),
                      if (h.resupply != null)
                        SizedBox(
                          width: 130,
                          child: _bar(h.resupply!, Colors.white54),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (play) ...[
          const SizedBox(height: 4),
          _target(
            'powder',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 1; i <= h.maxCharge; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Material(
                        color: i <= h.charge
                            ? const Color(0xE6B3261E)
                            : kHudPlate,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          canRequestFocus: false,
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            final c = game().cannon;
                            if (c != null) c.powder = i;
                          },
                          child: Center(
                            child: Text(
                              '$i',
                              style: _t(weight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _target(
            'ball',
            SizedBox(
              height: 48,
              child: Material(
                color: kHudPlate,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  canRequestFocus: false,
                  borderRadius: BorderRadius.circular(8),
                  onTap: h.canCycle ? () => game().cycleBall() : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        h.ballCount == null
                            ? h.ballName
                            : '${h.ballName} × ${h.ballCount}',
                        style: _t(
                          color: h.canCycle ? Colors.white : Colors.white54,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _rightColumn(HudState h) {
    return IgnorePointer(
      child: SizedBox(
        width: 200,
        child: _box(
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _target(
                'status',
                Text(
                  h.timer == null ? h.status : '${h.status}${h.timer}',
                  style: _t(color: h.timerAlarm ? _alarm : Colors.white),
                ),
              ),
              const SizedBox(height: 4),
              _target(
                'cannonHp',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(h.cannonRepair ? 'Ремонт' : 'Пушка', style: _t()),
                    _bar(h.cannonHp, h.cannonRepair ? Colors.grey : _gold),
                  ],
                ),
              ),
              if (h.fortress != null) ...[
                const SizedBox(height: 4),
                _target(
                  'fortress',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Крепость', style: _t()),
                      _bar(
                        h.fortress!,
                        h.fortressAlarm ? _alarm : _gold,
                        mark: h.fortressMin,
                      ),
                    ],
                  ),
                ),
              ],
              if (h.allies.isNotEmpty)
                _target(
                  'allies',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final a in h.allies) ...[
                        const SizedBox(height: 4),
                        Text(
                          a.alive ? a.name : '${a.name} — на дне',
                          style: _t(color: a.alarm ? _alarm : Colors.white),
                        ),
                        _bar(a.frac, a.alarm ? _alarm : _gold),
                      ],
                    ],
                  ),
                ),
              if (h.gunsTotal > 0) ...[
                const SizedBox(height: 4),
                _target(
                  'fortGuns',
                  Text(
                    '${h.gunsLabel} ${h.gunsAlive} / ${h.gunsTotal}',
                    style: _t(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
