import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Material, MaterialType, Slider, SliderTheme, SliderThemeData;
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Строки об авторских правах шрифтов (первая строка `OFL.txt` каждого) и лицензия.
const _fonts = <(String, String)>[
  ('Old Standard TT', 'Copyright 2011 The Old Standard Project Authors (amkryukov@gmail.com)'),
  ('PT Serif', 'Copyright (c) 2010, ParaType Ltd. (http://www.paratype.com/public)'),
  ('Playfair Display SC', 'Copyright 2017 The Playfair Display Project Authors (https://github.com/clauseggers/Playfair-Display)'),
];
const _fontLicense = 'SIL Open Font License 1.1';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final s = c.settings;
    final compact = IronTheme.isCompact(context);
    final credit = IronTheme.small.copyWith(height: 1.4);
    return Center(
      child: IronPanel(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(UiText.settingsTitle, style: IronTheme.h2, textAlign: TextAlign.center),
            SizedBox(height: compact ? 4 : 8),
            _ToggleRow(
              title: UiText.soundTitle,
              hint: UiText.soundHint,
              child: IronSwitch(value: s.sound, onChanged: (_) => c.toggle('sound')),
            ),
            _ToggleRow(
              title: UiText.volumeTitle,
              child: SizedBox(
                width: 200,
                child: Material(
                  type: MaterialType.transparency,
                  child: SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: IronTheme.gold,
                      inactiveTrackColor: IronTheme.slot,
                      thumbColor: const Color(0xFFC7CDD1),
                      overlayColor: const Color(0x33D7B56A),
                      disabledActiveTrackColor: const Color(0xFF5D646B),
                      disabledInactiveTrackColor: IronTheme.slot,
                      disabledThumbColor: const Color(0xFF5D646B),
                    ),
                    child: Slider(
                      min: 0,
                      max: 100,
                      divisions: 20,
                      value: (s.volume * 100).clamp(0, 100).toDouble(),
                      onChanged: s.sound ? (v) => c.setVolume(v / 100) : null,
                    ),
                  ),
                ),
              ),
            ),
            _ToggleRow(
              title: UiText.hintsTitle,
              hint: UiText.hintsHint,
              child: IronSwitch(value: s.hints, onChanged: (_) => c.toggle('hints')),
            ),
            const SizedBox(height: 14),
            Text(UiText.controlsTitle.toUpperCase(), style: IronTheme.h3),
            _Controls(UiText.controlsTouch),
            Text(UiText.soundsTitle.toUpperCase(), style: IronTheme.h3),
            const SizedBox(height: 6),
            Text(UiText.credits, style: credit),
            const SizedBox(height: 14),
            const Text('ШРИФТЫ', style: IronTheme.h3),
            const SizedBox(height: 6),
            for (final f in _fonts) Text('${f.$1}: ${f.$2}', style: credit),
            Text(_fontLicense, style: credit),
            SizedBox(height: compact ? 12 : 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                IronButton(label: UiText.done, kind: IronButtonKind.primary, onTap: c.back),
                if (!kReleaseMode) IronButton(label: 'Служебное', onTap: c.openDebug),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Строка настройки: подпись с пояснением слева, управление справа, линия снизу.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.title, this.hint, required this.child});
  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x80000000))),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: IronTheme.body.copyWith(fontWeight: FontWeight.w700)),
            if (hint != null) Text(hint!, style: IronTheme.small),
          ]),
        ),
        const SizedBox(width: 16),
        child,
      ]),
    );
  }
}

/// Таблица управления (как `DefList`): ▲ ▼ ⏸ в шрифтах нет — рисуются фигурами.
class _Controls extends StatelessWidget {
  const _Controls(this.rows);
  final List<(String, String)> rows;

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
                child: Text.rich(_withGlyphs(r.$1), style: IronTheme.body.copyWith(color: IronTheme.muted)),
              ),
              Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(r.$2, style: IronTheme.body)),
            ]),
        ],
      ),
    );
  }
}

TextSpan _withGlyphs(String label) {
  final spans = <InlineSpan>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) spans.add(TextSpan(text: buf.toString()));
    buf.clear();
  }

  for (final ch in label.characters) {
    if (ch == '▲' || ch == '▼' || ch == '⏸') {
      flush();
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: CustomPaint(size: const Size(12, 12), painter: _GlyphPainter(ch)),
      ));
    } else {
      buf.write(ch);
    }
  }
  flush();
  return TextSpan(children: spans);
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph);
  final String glyph;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = IronTheme.muted;
    switch (glyph) {
      case '▲':
        canvas.drawPath(Path()..moveTo(size.width / 2, 1)..lineTo(size.width - 1, size.height - 1)..lineTo(1, size.height - 1)..close(), p);
      case '▼':
        canvas.drawPath(Path()..moveTo(1, 1)..lineTo(size.width - 1, 1)..lineTo(size.width / 2, size.height - 1)..close(), p);
      default:
        canvas.drawRect(Rect.fromLTWH(2, 1, 3, size.height - 2), p);
        canvas.drawRect(Rect.fromLTWH(size.width - 5, 1, 3, size.height - 2), p);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph;
}
