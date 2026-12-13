import 'package:flutter/widgets.dart';

import 'iron_theme.dart';
import 'iron_widgets.dart';
import 'ui_sound.dart';

enum IronButtonKind { normal, primary, danger }

/// Вид планки: кнопка, строка боя, карточка раздела.
enum _Look { button, row, rowNext, section, sectionCan }

/// Чугунная планка: выпуклые буквы, заклёпки по краям, при нажатии проседает на 2 px.
class IronButton extends StatelessWidget {
  const IronButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = IronButtonKind.normal,
    this.enabled = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback? onTap;
  final IronButtonKind kind;
  final bool enabled;
  final EdgeInsets padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = IronTheme.button(
      primary: kind == IronButtonKind.primary,
      danger: kind == IronButtonKind.danger,
    ).copyWith(fontSize: fontSize);
    return _PlateTap(
      look: _Look.button,
      primary: kind == IronButtonKind.primary,
      enabled: enabled && onTap != null,
      onTap: onTap,
      padding: padding,
      child: Text(label.toUpperCase(), style: style, textAlign: TextAlign.center),
    );
  }
}

/// Строка боя (нужна ограниченная ширина): медальон с номером, название, подпись и правый край (звёзды, замок).
class LevelRowButton extends StatelessWidget {
  const LevelRowButton({
    super.key,
    required this.n,
    required this.title,
    this.info,
    this.trailing,
    this.next = false,
    this.enabled = true,
    required this.onTap,
  });

  final int n;
  final String title;
  final String? info;
  final Widget? trailing;

  /// Следующий бой: золотая обводка и красный медальон.
  final bool next;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
        child: _PlateTap(
      look: next ? _Look.rowNext : _Look.row,
      enabled: enabled && onTap != null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Medal(n, next: next),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontFamily: IronTheme.titleFont, fontSize: 17, color: IronTheme.plateText, decoration: TextDecoration.none)),
                if (info != null) Text(info!, style: IronTheme.small.copyWith(fontSize: 15)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    ));
  }
}

/// Карточка раздела мастерской (нужна ограниченная ширина): плита без заклёпок; [can] — золотая обводка.
class SectionCardButton extends StatelessWidget {
  const SectionCardButton({super.key, required this.child, required this.onTap, this.can = false});

  final Widget child;
  final VoidCallback? onTap;
  final bool can;

  @override
  Widget build(BuildContext context) {
    return _PlateTap(
      look: can ? _Look.sectionCan : _Look.section,
      enabled: onTap != null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: DefaultTextStyle(style: IronTheme.body.copyWith(color: IronTheme.plateText), child: child),
    );
  }
}

class _PlateTap extends StatefulWidget {
  const _PlateTap({
    required this.look,
    required this.enabled,
    required this.onTap,
    required this.padding,
    required this.child,
    this.primary = false,
  });

  final _Look look;
  final bool primary;
  final bool enabled;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Widget child;

  @override
  State<_PlateTap> createState() => _PlateTapState();
}

class _PlateTapState extends State<_PlateTap> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _down && widget.enabled;
    Widget plate = GrainBuilder(
      builder: (context, grain) => CustomPaint(
        painter: _PlatePainter(widget.look, widget.primary, pressed, grain),
        child: Center(widthFactor: 1, child: Padding(padding: widget.padding, child: widget.child)),
      ),
    );
    plate = Transform.translate(key: const ValueKey('iron-press'), offset: Offset(0, pressed ? 2 : 0), child: plate);
    if (!widget.enabled) {
      plate = Opacity(
        opacity: 0.7,
        child: ColorFiltered(colorFilter: _disabledFilter, child: plate),
      );
    }
    return Semantics(
      button: true,
      enabled: widget.enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => _set(true) : null,
        onTapUp: widget.enabled ? (_) => _set(false) : null,
        onTapCancel: widget.enabled ? () => _set(false) : null,
        onTap: widget.enabled
            ? () {
                UiSound.click();
                widget.onTap?.call();
              }
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: plate,
        ),
      ),
    );
  }
}

/// Насыщенность 0,3 и яркость 0,7.
const _disabledFilter = ColorFilter.matrix(<double>[
  // 0,7 · (насыщенность 0,3: R' = 0,3·R + 0,7·Y)
  0.7 * (0.3 + 0.7 * 0.2126), 0.7 * 0.7 * 0.7152, 0.7 * 0.7 * 0.0722, 0, 0,
  0.7 * 0.7 * 0.2126, 0.7 * (0.3 + 0.7 * 0.7152), 0.7 * 0.7 * 0.0722, 0, 0,
  0.7 * 0.7 * 0.2126, 0.7 * 0.7 * 0.7152, 0.7 * (0.3 + 0.7 * 0.0722), 0, 0,
  0, 0, 0, 1, 0,
]);

class _PlatePainter extends CustomPainter {
  _PlatePainter(this.look, this.primary, this.pressed, this.grain);

  final _Look look;
  final bool primary;
  final bool pressed;
  final bool grain;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    final isButton = look == _Look.button;
    final gradient = primary ? IronTheme.enamel : (isButton ? IronTheme.ironBtn : IronTheme.rowPlate);
    final gold = look == _Look.rowNext || look == _Look.sectionCan;

    if (!pressed) {
      ironDrop(canvas, r, dy: 4, blur: primary ? 10 : 8, color: Color(primary ? 0x80000000 : 0x73000000));
      ironDrop(canvas, r, dy: 2, color: const Color(0xFF090B0C));
    }
    ironFill(canvas, r, gradient);
    if (isButton) {
      ironRivet(canvas, Offset(11, size.height / 2), small: true);
      ironRivet(canvas, Offset(size.width - 11, size.height / 2), small: true);
    }
    if (pressed) {
      ironInset(canvas, r, dy: 2, blur: 6, color: const Color(0x80000000));
      ironInset(canvas, r, dy: 1, color: const Color(0x33FFFFFF));
    } else if (primary) {
      ironInset(canvas, r, dy: 4, blur: 6, color: const Color(0x40FFBEA0));
      ironInset(canvas, r, spread: 3, color: const Color(0xFF2A0F0A));
      ironInset(canvas, r, spread: 2, color: const Color(0xFF9AA2A8));
    } else {
      ironInset(canvas, r, dy: -2, color: const Color(0x59000000));
      ironInset(canvas, r, dy: 1, color: const Color(0x4DFFFFFF));
      if (gold) ironInset(canvas, r, spread: 1, color: IronTheme.gold);
    }
    // рамка 1 px: в CSS border снаружи фона
    canvas.drawRRect(r.deflate(0.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF0C0E10));
  }

  @override
  bool shouldRepaint(_PlatePainter o) =>
      o.look != look || o.primary != primary || o.pressed != pressed || o.grain != grain;
}
