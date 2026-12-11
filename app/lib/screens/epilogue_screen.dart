import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Эпилог кампании: текст из `data.epilogue`.
class EpilogueScreen extends StatelessWidget {
  const EpilogueScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final e = c.data.epilogue;
    return Center(
      child: IronPanel(
        width: 640,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(UiText.epilogueSub, style: IronTheme.sub, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(e.title, style: IronTheme.h2, textAlign: TextAlign.center),
            HistoryBlock(e.paragraphs, italic: false),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                IronButton(label: UiText.toMap, kind: IronButtonKind.primary, onTap: c.map),
                IronButton(label: UiText.toMenu, onTap: c.menu),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
