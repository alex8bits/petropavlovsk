import 'package:core/core.dart';
import 'package:flutter/material.dart';

import '../launcher_screen.dart';
import 'battle_screen.dart';

/// Открывает экран боя.
void openBattle(BuildContext context, LevelDef level, BattleOptions options) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (ctx) => BattleScreen(level: level, options: options),
    ),
  );
}
