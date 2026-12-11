import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Пауза поверх идущего боя.
class PauseScreen extends StatelessWidget {
  const PauseScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final compact = IronTheme.isCompact(context);
    final gap = SizedBox(height: compact ? 8 : 12);
    return Center(
      child: IronPanel(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(UiText.pauseTitle, style: IronTheme.h2, textAlign: TextAlign.center),
            SizedBox(height: compact ? 8 : 14),
            IronButton(label: UiText.pauseResume, kind: IronButtonKind.primary, onTap: c.resume),
            gap,
            IronButton(label: UiText.pauseRestart, onTap: c.restart),
            gap,
            IronButton(label: UiText.pauseSettings, onTap: () => c.openSettings(back: AppScreen.pause)),
            gap,
            IronButton(label: UiText.pauseQuit, onTap: c.quit),
            SizedBox(height: compact ? 8 : 14),
            const Text(UiText.pauseNote, style: IronTheme.note, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
