import 'package:flutter/widgets.dart';

import 'iron_theme.dart';

/// Чугунная плита: фаска в три линии, заклёпки по углам, зерно отливки (`.panel`).
class IronPanel extends StatelessWidget {
  const IronPanel({
    super.key,
    this.width = 360,
    required this.child,
    this.compact,
    this.padding,
  });

  /// Ширина: 360 | 560 | 640 | 820 | 1040 (не больше экрана − 16).
  final double width;
  final Widget child;

  /// `null` — по высоте экрана (< 520).
  final bool? compact;

  /// Свои отступы (меню — 36×32).
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isCompact = compact ?? IronTheme.isCompact(context);
    final pad = padding ??
        (isCompact ? const EdgeInsets.symmetric(vertical: 14, horizontal: 18) : const EdgeInsets.symmetric(vertical: 26, horizontal: 28));
    final w = width < size.width - 16 ? width : size.width - 16;
    return GrainBuilder(
      builder: (context, grain) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height - 16),
        child: SizedBox(
          width: w,
          child: CustomPaint(
            painter: _PanelPainter(grain),
            child: ListView(
              shrinkWrap: true,
              padding: pad,
              physics: const ClampingScrollPhysics(),
              children: [DefaultTextStyle(style: IronTheme.body.copyWith(color: IronTheme.plateText), child: child)],
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelPainter extends CustomPainter {
  _PanelPainter(this.grain);
  final bool grain;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5));
    ironDrop(canvas, r, dy: 16, blur: 44, color: const Color(0x8C000000));
    ironDrop(canvas, r, spread: 1, color: const Color(0xFF0A0C0E));
    ironFill(canvas, r, IronTheme.plateGradient);
    for (final c in [
      const Offset(13, 13),
      Offset(size.width - 13, 13),
      Offset(13, size.height - 13),
      Offset(size.width - 13, size.height - 13),
    ]) {
      ironRivet(canvas, c);
    }
    // блик сверху и фаска (первая в списке CSS — сверху)
    ironInset(canvas, r, dy: 18, blur: 30, spread: -20, color: const Color(0x40FFFFFF));
    ironInset(canvas, r, spread: 5, color: const Color(0x14FFFFFF));
    ironInset(canvas, r, spread: 4, color: const Color(0xFF121518));
    ironInset(canvas, r, spread: 3, color: const Color(0xFF6B737A));
  }

  @override
  bool shouldRepaint(_PanelPainter old) => old.grain != grain;
}
