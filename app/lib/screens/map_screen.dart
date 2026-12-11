import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';
import 'map_painter.dart';

/// Карта кампании: лоция губы с батареями и список боёв по главам (`Screens.map` веба).
class MapScreen extends StatelessWidget {
  const MapScreen(this.c, {super.key, this.mapTime});
  final AppController c;

  /// Время пульса точек для снимков; `null` — идёт само.
  final double? mapTime;

  @override
  Widget build(BuildContext context) {
    final v = CampaignView.of(c.data, c.profile);
    final size = MediaQuery.sizeOf(context);
    final compact = IronTheme.isCompact(context);
    final panelW = math.min(1040.0, size.width - 16);
    final padH = compact ? 36.0 : 56.0;
    final padV = compact ? 28.0 : 52.0;
    final innerW = panelW - padH;
    const gap = 20.0;
    // высота под карту и список: экран минус рамка панели, шапка, плашка, кнопки
    final reserved = padV + 16 + (compact ? 38 : 48) + (v.winNote != null ? (compact ? 26 : 34) : 0) + 60 + 20;
    final bodyH = math.max(140.0, math.min(size.height - reserved, size.height * 0.62));
    final mapW = math.min(innerW * 0.55, bodyH * 1.5);
    final listW = math.max(200.0, innerW - mapW - gap);
    final stacked = innerW < 520;

    final map = SizedBox(
      width: stacked ? innerW : mapW,
      child: MapView(
        points: v.points,
        fixedTime: mapTime,
        onTapBattery: (b) {
          final l = tapTarget(c.data, c.profile, b);
          if (l != null) c.briefing(l.id);
        },
      ),
    );
    final list = SizedBox(
      width: stacked ? innerW : listW,
      height: stacked ? null : bodyH,
      child: _LevelList(c, v, shrink: stacked),
    );

    return Center(
      child: IronPanel(
        width: 1040,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(UiText.campaignTitle,
                      style: compact ? IronTheme.h2.copyWith(fontSize: 22) : IronTheme.h2),
                ),
                Text(v.treasury, style: IronTheme.body.copyWith(color: IronTheme.powder)),
                Text(' · ', style: IronTheme.body.copyWith(color: IronTheme.muted)),
                const Stars([true]),
                Text(' ${v.starsTotal}', style: IronTheme.body.copyWith(color: IronTheme.muted)),
              ],
            ),
            if (v.winNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(v.winNote!, style: IronTheme.body.copyWith(color: IronTheme.win, fontSize: compact ? 14 : 16)),
              ),
            SizedBox(height: compact ? 8 : 14),
            if (stacked) ...[map, const SizedBox(height: 12), list]
            else Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [map, const SizedBox(width: gap), list],
            ),
            SizedBox(height: compact ? 10 : 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                if (v.next != null)
                  IronButton(
                    label: v.nextLabel!,
                    kind: IronButtonKind.primary,
                    onTap: () => c.briefing(v.next!.id),
                  ),
                if (v.done) IronButton(label: UiText.epilogue, onTap: c.epilogue),
                IronButton(label: UiText.workshop, onTap: c.workshop),
                IronButton(label: UiText.toMenu, onTap: c.menu),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Бои по главам; прокручивается сама.
class _LevelList extends StatelessWidget {
  const _LevelList(this.c, this.v, {required this.shrink});
  final AppController c;
  final CampaignView v;
  final bool shrink;

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: shrink,
      primary: false,
      padding: const EdgeInsets.only(right: 4),
      physics: shrink ? const NeverScrollableScrollPhysics() : const ClampingScrollPhysics(),
      children: [
        for (var i = 0; i < v.chapters.length; i++) ...[
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(UiText.chapterTitle(v.chapters[i].n, v.chapters[i].title).toUpperCase(), style: IronTheme.h3),
                if (v.chapters[i].missing != null)
                  starText(
                    UiText.gate(v.chapters[i].missing!),
                    style: IronTheme.small.copyWith(color: IronTheme.lose),
                  ),
              ],
            ),
          ),
          for (final r in v.chapters[i].rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: LevelRowButton(
                n: r.n,
                title: r.title,
                info: r.sub,
                next: r.next,
                enabled: !r.locked,
                onTap: r.locked ? null : () => c.briefing(r.id),
                trailing: r.locked
                    ? Text(UiText.locked, style: IronTheme.small)
                    : Stars(r.stars ?? const [false, false, false]),
              ),
            ),
        ],
      ],
    );
  }
}
