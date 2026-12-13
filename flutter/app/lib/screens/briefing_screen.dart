import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../data/touch_text.dart';
import '../ui/iron/iron.dart';

/// Брифинг боя: справка, состав эскадры, поддержка, условия звёзд (`Screens.briefing` веба).
class BriefingScreen extends StatefulWidget {
  const BriefingScreen(this.c, {super.key});
  final AppController c;

  @override
  State<BriefingScreen> createState() => _BriefingScreenState();
}

class _BriefingScreenState extends State<BriefingScreen> {
  AppController get c => widget.c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Заготовки рисунка боя — в фоне, пока игрок читает брифинг.
    final level = c.briefingLevel;
    if (level != null) {
      c.prepareArtInBackground(level, MediaQuery.sizeOf(context), MediaQuery.devicePixelRatioOf(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = c.briefingLevel;
    if (level == null) return const SizedBox.shrink();
    final v = BriefingView.of(c.data, c.profile, level);
    final compact = IronTheme.isCompact(context);
    return Center(
      child: IronPanel(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(v.sub, style: IronTheme.sub),
            Text(v.title, style: compact ? IronTheme.h2.copyWith(fontSize: 22) : IronTheme.h2),
            if (v.history.isNotEmpty) HistoryBlock([for (final p in v.history) touchText(p)]),
            if (v.briefing != null) Text(touchText(v.briefing!), style: IronTheme.body),
            DefList([for (final r in v.rows) _row(r)]),
            for (final cond in v.conds)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Stars([cond.star]),
                    const SizedBox(width: 6),
                    Expanded(child: starText(cond.text, style: IronTheme.body)),
                  ],
                ),
              ),
            SizedBox(height: compact ? 10 : 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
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

  DefRow _row(BriefingRow r) {
    final fleet = r.fleet;
    if (fleet != null) {
      return DefRow(r.label, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final l in fleet) _fleetLine(l)]));
    }
    final spot = r.spot;
    if (spot != null) {
      return DefRow(
        r.label,
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('${r.spotLead ?? ''}:', style: IronTheme.body),
            SegToggle(
              options: const [UiText.spotWall, UiText.spotTower],
              selected: spot == 'tower' ? 1 : 0,
              onSelect: (i) => c.fortSpot(i == 1 ? 'tower' : 'wall'),
            ),
          ],
        ),
      );
    }
    return DefRow.text(r.label, r.value);
  }

  Widget _fleetLine(FleetLine l) {
    final flag = l.flag;
    if (flag == null || l.name == null) return Text(l.detail, style: IronTheme.body);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          FlagMark(flag),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: l.name!, style: IronTheme.body.copyWith(fontWeight: FontWeight.w700)),
              TextSpan(text: ' ${l.detail}', style: IronTheme.small),
            ])),
          ),
        ],
      ),
    );
  }
}
