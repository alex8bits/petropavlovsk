import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'iron_theme.dart';
import 'ui_sound.dart';

/// Стальной медальон с номером боя; [next] — красная эмаль.
class Medal extends StatelessWidget {
  const Medal(this.n, {super.key, this.next = false});
  final int n;
  final bool next;

  @override
  Widget build(BuildContext context) {
    final colors = next
        ? const [Color(0xFFF0CDB5), Color(0xFFB8432F), Color(0xFF6C1D12)]
        : const [Color(0xFFE5E9EC), Color(0xFF9AA2A8), Color(0xFF5D656B)];
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(center: const Alignment(-0.3, -0.4), radius: 0.96, colors: colors, stops: const [0, 0.55, 1]),
        boxShadow: const [BoxShadow(color: Color(0xFF000000), offset: Offset(0, 1), blurRadius: 2)],
      ),
      child: Text(
        '$n',
        style: TextStyle(
          fontFamily: IronTheme.titleFont,
          fontSize: 19,
          height: 1.1,
          decoration: TextDecoration.none,
          color: next ? const Color(0xFFFBE9DC) : const Color(0xFF2A2F33),
          shadows: next
              ? const [Shadow(offset: Offset(0, -1), color: Color(0xFF3A0C06))]
              : const [Shadow(offset: Offset(0, 1), color: Color(0x80FFFFFF))],
        ),
      ),
    );
  }
}

/// Звёзды: полученные — позолота, остальные — тёмные; [big] — 44 px по центру.
class Stars extends StatelessWidget {
  const Stars(this.on, {super.key, this.big = false});
  final List<bool> on;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final d = big ? 36.0 : 15.0;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < on.length; i++) ...[
          if (i > 0) SizedBox(width: big ? 6 : 2),
          CustomPaint(size: Size.square(d), painter: _StarPainter(on[i])),
        ],
      ],
    );
    if (!big) return row;
    return Padding(padding: const EdgeInsets.only(top: 6, bottom: 10), child: Center(child: row));
  }
}

/// Текст, где ★ и ☆ заменены нарисованной звездой (в шрифтах глифа нет).
Text starText(String text, {TextStyle? style, TextAlign? textAlign}) {
  return Text.rich(StarSpans.build(text, style), style: style, textAlign: textAlign);
}

abstract final class StarSpans {
  /// Размер звезды берётся из `style.fontSize` (по умолчанию 16).
  static TextSpan build(String text, TextStyle? style) {
    final d = (style?.fontSize ?? 16) * 0.85;
    final spans = <InlineSpan>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) spans.add(TextSpan(text: buf.toString()));
      buf.clear();
    }
    for (final ch in text.characters) {
      if (ch == '★' || ch == '☆') {
        flush();
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: CustomPaint(key: ValueKey(ch == '★' ? 'star-on' : 'star-off'), size: Size.square(d), painter: _StarPainter(ch == '★')),
        ));
      } else {
        buf.write(ch);
      }
    }
    flush();
    return TextSpan(children: spans);
  }
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.on);
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ro = size.width / 2, ri = ro * 0.42;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? ro : ri;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * rad;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    if (on) {
      canvas.drawPath(path.shift(const Offset(0, -1)), Paint()..color = const Color(0xFF5A3F10));
      canvas.drawPath(path.shift(const Offset(0, 1)), Paint()..color = const Color(0x40FFF0BE));
      canvas.drawPath(path, Paint()..color = IronTheme.star);
    } else {
      canvas.drawPath(path.shift(const Offset(0, 1)), Paint()..color = const Color(0x1FFFFFFF));
      canvas.drawPath(path, Paint()..color = const Color(0xFF14171A));
    }
  }

  @override
  bool shouldRepaint(_StarPainter o) => o.on != on;
}

/// Полоски уровня прокачки (14×6).
class Pips extends StatelessWidget {
  const Pips(this.lvl, this.max, {super.key});
  final int lvl;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < max; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Container(
            width: 14,
            height: 6,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(1),
              color: i < lvl ? null : IronTheme.slot,
              gradient: i < lvl ? IronTheme.goldFill : null,
              border: i < lvl ? null : const Border(top: BorderSide(color: Color(0xFF000000))),
            ),
          ),
        ],
      ],
    );
  }
}

/// Золотая полоса прогресса раздела (высота 5).
class GoldBar extends StatelessWidget {
  const GoldBar(this.fraction, {super.key});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 5,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: IronTheme.slot,
        borderRadius: BorderRadius.circular(1),
        border: const Border(top: BorderSide(color: Color(0xFF000000))),
      ),
      child: FractionallySizedBox(
        widthFactor: fraction.clamp(0.0, 1.0),
        heightFactor: 1,
        child: const DecoratedBox(decoration: BoxDecoration(gradient: IronTheme.goldFill)),
      ),
    );
  }
}

/// Переключатель: прорезь со стальной шляпкой, включён — эмаль.
class IronSwitch extends StatelessWidget {
  const IronSwitch({super.key, required this.value, required this.onChanged, this.onText = 'вкл', this.offText = 'выкл'});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String onText;
  final String offText;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          UiSound.click();
          onChanged(!value);
        },
        child: SizedBox(
          width: 62,
          height: 48,
          child: Center(
            child: SizedBox(
              width: 62,
              height: 28,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: value ? const [Color(0xFF6C1D12), Color(0xFF9B3322)] : const [Color(0xFF15181B), Color(0xFF262B30)],
                  ),
                  boxShadow: const [BoxShadow(color: Color(0x1AFFFFFF), offset: Offset(0, 1))],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        child: Align(
                          alignment: value ? Alignment.centerLeft : Alignment.centerRight,
                          child: Text(value ? onText : offText,
                              style: const TextStyle(
                                  fontFamily: IronTheme.textFont, fontSize: 12, color: Color(0xFFE3E6E8), decoration: TextDecoration.none)),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 3,
                      left: value ? 35 : 3,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: Alignment(-0.3, -0.4),
                            radius: 0.9,
                            colors: [Color(0xFFE5E9EC), Color(0xFF8B9399), Color(0xFF4A5157)],
                            stops: [0, 0.6, 1],
                          ),
                          boxShadow: [BoxShadow(color: Color(0xFF000000), offset: Offset(0, 1), blurRadius: 3)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Выбор из нескольких (место пушки): планки без заклёпок, выбранная — эмаль.
class SegToggle extends StatelessWidget {
  const SegToggle({super.key, required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return GrainBuilder(
      builder: (context, grain) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                UiSound.click();
                onSelect(i);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: CustomPaint(
                    painter: _SegPainter(on: i == selected, first: i == 0, last: i == options.length - 1, grain: grain),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: Text(options[i],
                          style: TextStyle(
                            fontFamily: IronTheme.textFont,
                            fontSize: 14,
                            decoration: TextDecoration.none,
                            color: i == selected ? const Color(0xFFFBE9DC) : const Color(0xFFE3E6E8),
                            shadows: const [
                              Shadow(offset: Offset(0, -1), color: Color(0xFF000000)),
                              Shadow(offset: Offset(0, 1), color: Color(0x24FFFFFF)),
                            ],
                          )),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegPainter extends CustomPainter {
  _SegPainter({required this.on, required this.first, required this.last, required this.grain});
  final bool on, first, last, grain;

  @override
  void paint(Canvas canvas, Size size) {
    const rad = Radius.circular(3);
    final r = RRect.fromRectAndCorners(Offset.zero & size,
        topLeft: first ? rad : Radius.zero,
        bottomLeft: first ? rad : Radius.zero,
        topRight: last ? rad : Radius.zero,
        bottomRight: last ? rad : Radius.zero);
    ironDrop(canvas, r, dy: 2, color: const Color(0xFF090B0C));
    ironFill(canvas, r, on ? IronTheme.enamel : IronTheme.ironBtn);
    ironInset(canvas, r, dy: -2, color: const Color(0x59000000));
    ironInset(canvas, r, dy: 1, color: const Color(0x4DFFFFFF));
    canvas.drawRRect(r.deflate(0.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF0C0E10));
  }

  @override
  bool shouldRepaint(_SegPainter o) => o.on != on || o.grain != grain;
}

/// Флаг в тексте: `'uk'` (Юнион Джек 1801, 22×11) или `'france'` (триколор, 18×11).
class FlagMark extends StatelessWidget {
  const FlagMark(this.kind, {super.key});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final uk = kind == 'uk';
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1),
        child: CustomPaint(size: Size(uk ? 22 : 18, 11), painter: _FlagPainter(uk)),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  _FlagPainter(this.uk);
  final bool uk;

  @override
  void paint(Canvas canvas, Size size) {
    if (!uk) {
      final w = size.width / 3;
      const cols = [Color(0xFF002395), Color(0xFFFFFFFF), Color(0xFFED2939)];
      for (var i = 0; i < 3; i++) {
        canvas.drawRect(Rect.fromLTWH(w * i, 0, w + 0.5, size.height), Paint()..color = cols[i]);
      }
      return;
    }
    // вид 60×30 растянут на весь флаг (как preserveAspectRatio="none")
    canvas.scale(size.width / 60, size.height / 30);
    const red = Color(0xFFC8102E), white = Color(0xFFFFFFFF);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 60, 30), Paint()..color = const Color(0xFF012169));
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    final diag = Path()
      ..moveTo(0, 0)
      ..lineTo(60, 30)
      ..moveTo(60, 0)
      ..lineTo(0, 30);
    final cross = Path()
      ..moveTo(30, 0)
      ..lineTo(30, 30)
      ..moveTo(0, 15)
      ..lineTo(60, 15);
    canvas.drawPath(diag, line(white, 6));
    canvas.save();
    canvas.clipPath(Path()
      ..moveTo(30, 15)..lineTo(60, 15)..lineTo(60, 30)..close()
      ..moveTo(30, 15)..lineTo(30, 30)..lineTo(0, 30)..close()
      ..moveTo(30, 15)..lineTo(0, 15)..lineTo(0, 0)..close()
      ..moveTo(30, 15)..lineTo(30, 0)..lineTo(60, 0)..close());
    canvas.drawPath(diag, line(red, 4));
    canvas.restore();
    canvas.drawPath(cross, line(white, 10));
    canvas.drawPath(cross, line(red, 6));
  }

  @override
  bool shouldRepaint(_FlagPainter o) => o.uk != uk;
}

/// Врезанная ячейка (`.upg`): тёмная, с внутренней тенью сверху.
class InsetCard extends StatelessWidget {
  const InsetCard({super.key, required this.child, this.margin = const EdgeInsets.only(bottom: 8)});
  final Widget child;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: CustomPaint(
        painter: _InsetPainter(),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: child),
      ),
    );
  }
}

class _InsetPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    // белая кромка только снизу, за пределами карточки (не просвечивает сквозь заливку)
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-2, -2, size.width + 4, size.height + 6))
      ..addRRect(r));
    ironDrop(canvas, r, dy: 1, color: const Color(0x12FFFFFF));
    canvas.restore();
    canvas.drawRRect(r, Paint()..color = const Color(0x38000000));
    ironInset(canvas, r, dy: 1, blur: 3, color: const Color(0x99000000));
  }

  @override
  bool shouldRepaint(_InsetPainter o) => false;
}

/// Строка списка определений.
class DefRow {
  const DefRow(this.label, this.value);
  DefRow.text(this.label, String text, {Color? color})
      : value = Text(text, style: IronTheme.body.copyWith(color: color ?? IronTheme.text));
  final String label;
  final Widget value;
}

/// `dl`: две колонки, подписи приглушены.
class DefList extends StatelessWidget {
  const DefList(this.rows, {super.key});
  final List<DefRow> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Table(
        columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          for (final r in rows)
            TableRow(children: [
              Padding(
                padding: const EdgeInsets.only(right: 16, top: 2, bottom: 2),
                child: Text(r.label, style: IronTheme.body.copyWith(color: IronTheme.muted)),
              ),
              Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: r.value),
            ]),
        ],
      ),
    );
  }
}

/// Историческая справка: курсив, полоса слева цвета пороха.
class HistoryBlock extends StatelessWidget {
  const HistoryBlock(this.paragraphs, {super.key, this.italic = true});
  final List<String> paragraphs;

  /// В эпилоге — прямой шрифт обычного цвета.
  final bool italic;

  @override
  Widget build(BuildContext context) {
    final style = italic ? IronTheme.sub : IronTheme.body;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.only(left: 12),
      decoration: const BoxDecoration(border: Border(left: BorderSide(color: IronTheme.powder, width: 2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < paragraphs.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == paragraphs.length - 1 ? 0 : 8),
              child: Text(paragraphs[i], style: style),
            ),
        ],
      ),
    );
  }
}
