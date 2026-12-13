/// Корень приложения: фон, идущий бой, затемнение и текущий экран.
library;

import 'package:core/core.dart' show Game;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_controller.dart';
import 'battle/battle_screen.dart';
import 'launcher_screen.dart';
import 'screens/backdrop.dart';
import 'screens/briefing_screen.dart';
import 'screens/confirm_new_screen.dart';
import 'screens/epilogue_screen.dart';
import 'screens/licenses_screen.dart';
import 'screens/map_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/pause_screen.dart';
import 'screens/results_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/workshop_screen.dart';

class AppShell extends StatelessWidget {
  const AppShell(this.controller, {super.key, this.beforeStep});

  final AppController controller;

  /// Вызывается перед каждым шагом боя (только для тестов).
  @visibleForTesting
  final void Function(Game g)? beforeStep;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !controller.onBack()) SystemNavigator.pop();
      },
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final c = controller;
          final g = c.game;
          return Stack(
            children: [
              Positioned.fill(child: ScreenBackdrop(controller: c)),
              if (g != null)
                Positioned.fill(
                  child: BattleScreen(key: ObjectKey(g), controller: c, beforeStep: beforeStep),
                ),
              if (g != null && c.screen != AppScreen.battle)
                const Positioned.fill(child: ColoredBox(color: Color(0x80000000))),
              if (c.screen != AppScreen.battle) ...[
                // без барьера касания проходили бы к панели боя под экраном
                const Positioned.fill(child: ModalBarrier(dismissible: false)),
                Positioned.fill(child: _screen(c)),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _screen(AppController c) => switch (c.screen) {
        AppScreen.menu => MenuScreen(c),
        AppScreen.confirmNew => ConfirmNewScreen(c),
        AppScreen.map => MapScreen(c),
        AppScreen.briefing => BriefingScreen(c),
        AppScreen.workshop => WorkshopScreen(c),
        AppScreen.settings => SettingsScreen(c),
        AppScreen.licenses => LicensesScreen(c),
        AppScreen.pause => PauseScreen(c),
        AppScreen.results => ResultsScreen(c),
        AppScreen.epilogue => EpilogueScreen(c),
        AppScreen.debug => LauncherScreen(c),
        AppScreen.battle => const SizedBox.shrink(),
      };
}
