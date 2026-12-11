import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Мастерская: казна, разделы (карточки) → улучшения раздела и покупка ядер.
///
/// Прокрутка — внутри [IronPanel]; перерисовка после покупки её не сбрасывает (тот же элемент),
/// а смена раздела — сбрасывает (ключ панели — раздел).
class WorkshopScreen extends StatelessWidget {
  const WorkshopScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final v = WorkshopView.of(
      c.data,
      c.profile,
      back: c.workshopBack,
      section: c.workshopSection,
    );
    final compact = IronTheme.isCompact(context);
    final back = v.backLevel;
    final sec = v.section;
    return Center(
      child: IronPanel(
        key: ValueKey('workshop-${sec?.key}'),
        width: 820,
        compact: compact,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(v, compact),
            SizedBox(height: compact ? 6 : 10),
            if (sec == null)
              ..._sections(v, compact)
            else
              ..._section(sec, compact),
            SizedBox(height: compact ? 12 : 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                if (back != null)
                  IronButton(
                    label: v.backLabel ?? '',
                    kind: IronButtonKind.primary,
                    onTap: () => c.briefing(back.id),
                  ),
                IronButton(
                  label: UiText.toMap,
                  kind: back == null
                      ? IronButtonKind.primary
                      : IronButtonKind.normal,
                  onTap: c.map,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(WorkshopView v, bool compact) => [
    if (!compact) ...[
      Text(v.intro, style: IronTheme.sub.copyWith(fontSize: 14)),
      const SizedBox(height: 12),
    ],
    _Grid(
      minWidth: compact ? 150 : 230,
      gap: compact ? 8 : 12,
      children: [
        for (final s in v.sections)
          _SectionCard(s, compact, () => c.wsSection(s.key)),
      ],
    ),
  ];

  List<Widget> _section(WorkshopSection sec, bool compact) => [
    Row(
      children: [
        IronButton(
          label: UiText.workshopBackSections,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
          fontSize: 13,
          onTap: () => c.wsSection(null),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Text(
            sec.name,
            style: const TextStyle(
              fontFamily: IronTheme.titleFont,
              fontSize: 18,
              color: IronTheme.gold,
            ),
          ),
        ),
      ],
    ),
    SizedBox(height: compact ? 4 : 8),
    Text(sec.note, style: IronTheme.note),
    SizedBox(height: compact ? 8 : 12),
    _Grid(
      minWidth: compact ? 220 : 280,
      gap: 14,
      children: [
        for (final u in sec.upgrades)
          _UpgradeCard(u, () => c.buyUpgrade(u.key)),
        for (final a in sec.ammo) _AmmoCard(a, () => c.buyAmmo(a.type)),
      ],
    ),
  ];
}

/// Шапка: «Мастерская» и «казна · ★ всего».
class _Head extends StatelessWidget {
  const _Head(this.v, this.compact);
  final WorkshopView v;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          UiText.workshopTitle,
          style: IronTheme.h2.copyWith(fontSize: compact ? 24 : 28),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              v.treasury,
              style: IronTheme.body.copyWith(color: IronTheme.powder),
            ),
            Text(' · ', style: IronTheme.body.copyWith(color: IronTheme.muted)),
            const Stars([true]),
            Text(
              ' ${v.starsTotal}',
              style: IronTheme.body.copyWith(color: IronTheme.muted),
            ),
          ],
        ),
      ],
    );
  }
}

/// Сетка карточек равной высоты в строке; число колонок — по ширине (как `auto-fill`).
class _Grid extends StatelessWidget {
  const _Grid({
    required this.minWidth,
    required this.gap,
    required this.children,
  });
  final double minWidth;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        var cols = ((box.maxWidth + gap) / (minWidth + gap)).floor();
        if (cols < 1) cols = 1;
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final row = <Widget>[];
          for (var j = 0; j < cols; j++) {
            if (j > 0) row.add(SizedBox(width: gap));
            row.add(
              Expanded(
                child: i + j < children.length
                    ? children[i + j]
                    : const SizedBox.shrink(),
              ),
            );
          }
          if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: row,
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard(this.s, this.compact, this.onTap);
  final SectionCard s;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SectionCardButton(
      can: s.can > 0,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  s.name,
                  style: const TextStyle(
                    fontFamily: IronTheme.titleFont,
                    fontSize: 19,
                    color: IronTheme.powder,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const _Arrow(),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 6),
            Text(s.note, style: IronTheme.small),
          ],
          SizedBox(height: compact ? 4 : 6),
          GoldBar(s.pct / 100),
          SizedBox(height: compact ? 4 : 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(s.foot, style: IronTheme.small),
              if (s.badge != null)
                Text(
                  s.badge!,
                  style: IronTheme.small.copyWith(color: IronTheme.win),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Кнопка цены, «максимум» и причина отказа — общие для улучшения и ядра.
class _BuyRow extends StatelessWidget {
  const _BuyRow({
    required this.maxed,
    required this.price,
    required this.ok,
    required this.why,
    required this.onBuy,
  });
  final bool maxed;
  final String? price;
  final bool ok;
  final String? why;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          if (maxed)
            Text(
              UiText.maxedUpgrade,
              style: IronTheme.body.copyWith(
                fontSize: 14,
                color: IronTheme.win,
              ),
            )
          else
            IronButton(
              label: price ?? '',
              kind: IronButtonKind.primary,
              enabled: ok,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
              fontSize: 13,
              onTap: onBuy,
            ),
          if (!maxed && !ok && why != null)
            starText(why!, style: IronTheme.small.copyWith(color: IronTheme.lose)),
        ],
      ),
    );
  }
}

class _UpgradeCard extends StatelessWidget {
  const _UpgradeCard(this.u, this.onBuy);
  final UpgradeRow u;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    return InsetCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  u.name,
                  style: IronTheme.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Pips(u.lvl, u.max),
            ],
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: u.now),
                if (u.next != null) ...[
                  const TextSpan(text: ' '),
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: _Arrow(),
                  ),
                  const TextSpan(text: ' '),
                  TextSpan(
                    text: u.next,
                    style: const TextStyle(color: IronTheme.win),
                  ),
                ],
              ],
            ),
            style: IronTheme.body,
          ),
          Text(u.hint, style: IronTheme.small),
          _BuyRow(
            maxed: u.maxed,
            price: u.price,
            ok: u.ok,
            why: u.why,
            onBuy: onBuy,
          ),
        ],
      ),
    );
  }
}

class _AmmoCard extends StatelessWidget {
  const _AmmoCard(this.a, this.onBuy);
  final AmmoRow a;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    return InsetCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  a.name,
                  style: IronTheme.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                a.have,
                style: IronTheme.body.copyWith(
                  fontSize: 14,
                  color: IronTheme.powder,
                ),
              ),
            ],
          ),
          Text(a.hint, style: IronTheme.small),
          _BuyRow(
            maxed: a.maxed,
            price: a.price,
            ok: a.ok,
            why: a.why,
            onBuy: onBuy,
          ),
        ],
      ),
    );
  }
}

/// Стрелка «→»: в шрифтах глифа нет.
class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) => const CustomPaint(size: Size(14, 10), painter: _ArrowPainter());
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = IronTheme.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final y = size.height / 2;
    canvas.drawPath(
      Path()
        ..moveTo(1, y)
        ..lineTo(size.width - 1, y)
        ..moveTo(size.width - 5, y - 4)
        ..lineTo(size.width - 1, y)
        ..lineTo(size.width - 5, y + 4),
      p,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}
