import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Итоги боя поверх идущего боя.
class ResultsScreen extends StatelessWidget {
  const ResultsScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final r = c.results;
    if (r == null) return const SizedBox.shrink();
    final v = ResultsView.of(c.data, c.profile, r);
    final reward = Text.rich(TextSpan(children: [
      TextSpan(text: v.rewardMain, style: const TextStyle(color: IronTheme.powder)),
      TextSpan(text: ' ${v.rewardDetail}', style: IronTheme.small),
      TextSpan(text: ' · ${v.treasuryTotal}'),
    ]), style: IronTheme.body);
    return Center(
      child: IronPanel(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(v.h2,
                style: IronTheme.h2.copyWith(color: v.win ? const Color(0xFFB9DF9C) : IronTheme.lose),
                textAlign: TextAlign.center),
            Text(v.sub, style: IronTheme.sub, textAlign: TextAlign.center),
            Stars(v.stars, big: true),
            if (v.note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: starText(v.note!,
                    style: IronTheme.body.copyWith(color: v.noteKind == 'gate' ? IronTheme.powder : IronTheme.win),
                    textAlign: TextAlign.center),
              ),
            for (final cnd in v.conds)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: starText('${cnd.star ? '★' : '☆'} ${cnd.text}', style: IronTheme.body.copyWith(fontSize: 15)),
              ),
            DefList([
              for (final row in v.rows)
                if (row.$1 == UiText.dtTreasury) DefRow(row.$1, reward) else DefRow.text(row.$1, row.$2),
            ]),
            if (v.allStars != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    const Text(UiText.starsAllAttempts, style: IronTheme.note),
                    Stars(v.allStars!),
                  ],
                ),
              ),
            if (c.rewardDoubled)
              Text('Награда удвоена: ${UiText.rewardMain(r.reward['total']! as num)} за просмотр рекламы',
                  style: IronTheme.body.copyWith(color: IronTheme.win), textAlign: TextAlign.center),
            if (c.doubleRewardAmount > 0)
              ValueListenableBuilder<bool>(
                valueListenable: c.ads.ready,
                builder: (context, ready, _) => !ready
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Center(
                          child: IronButton(
                            label: 'Удвоить награду: ${UiText.rewardMain(c.doubleRewardAmount)} · реклама',
                            onTap: c.doubleReward,
                          ),
                        ),
                      ),
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                for (final b in v.buttons)
                  IronButton(
                    label: b.text,
                    kind: b.primary ? IronButtonKind.primary : IronButtonKind.normal,
                    onTap: () => c.act(b.act, b.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
