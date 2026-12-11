import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

/// Подтверждение «Новая кампания» при наличии прогресса.
class ConfirmNewScreen extends StatelessWidget {
  const ConfirmNewScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: IronPanel(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(UiText.confirmTitle, style: IronTheme.h2),
            const SizedBox(height: 8),
            const Text(UiText.confirmText),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                IronButton(label: UiText.confirmYes, kind: IronButtonKind.danger, onTap: c.confirmNew),
                IronButton(label: UiText.confirmNo, onTap: c.menu),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
