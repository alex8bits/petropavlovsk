import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Главное меню: доска-заголовок и три кнопки на чугунной плите.
class MenuScreen extends StatelessWidget {
  const MenuScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final v = MenuView.of(c.data, c.profile);
    final compact = IronTheme.isCompact(context);
    final gap = compact ? 8.0 : 12.0;
    return Center(
      child: IronPanel(
        width: 360,
        padding: compact
            ? const EdgeInsets.symmetric(vertical: 14, horizontal: 18)
            : const EdgeInsets.symmetric(vertical: 36, horizontal: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TitlePlate(compact: compact),
            const SizedBox(height: 4),
            const Text(UiText.menuSub, style: IronTheme.sub, textAlign: TextAlign.center),
            SizedBox(height: compact ? 6 : 18),
            if (v.hasProgress) ...[
              IronButton(label: UiText.menuContinue, kind: IronButtonKind.primary, onTap: c.map),
              SizedBox(height: gap),
            ],
            IronButton(
              label: UiText.menuNewCampaign,
              kind: v.hasProgress ? IronButtonKind.normal : IronButtonKind.primary,
              onTap: c.newCampaign,
            ),
            SizedBox(height: gap),
            IronButton(label: UiText.menuSettings, onTap: c.openSettings),
            if (v.note != null) ...[
              SizedBox(height: compact ? 8 : 14),
              Text(v.note!, style: IronTheme.note, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Памятная доска: на всю ширину панели (шире содержимого на 12 px, как в вебе).
class _TitlePlate extends StatelessWidget {
  const _TitlePlate({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = compact ? 200.0 : box.maxWidth + 12;
      return SizedBox(
        height: w / 2,
        child: OverflowBox(
          minWidth: w,
          maxWidth: w,
          child: Image.asset('assets/ui/title_plate.png', width: w, height: w / 2, fit: BoxFit.contain, semanticLabel: UiText.gameTitle),
        ),
      );
    });
  }
}
