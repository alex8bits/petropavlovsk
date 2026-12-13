/// Итоги боя: перенос `Game.results()` из `js/main.js`.
library;

import '../profile/profile.dart';

class BattleResults {
  final bool win;
  final String message;
  final int sunk, total;
  final Map<String, int> sunkTypes;
  final int routed;
  final Map<String, int> routedTypes;
  final int shots, hits;
  final double accuracy;
  final int powderSpent;

  /// Целостность крепости 0…1; null — бой у ковша (крепости нет).
  final double? integrity;
  final double time;
  final int alliesAfloat, alliesTotal;

  /// 1 — победа, 2 — крепость (или все свои на плаву), 3 — порох.
  final List<bool> stars;

  const BattleResults({
    required this.win,
    required this.message,
    required this.sunk,
    required this.total,
    required this.sunkTypes,
    required this.routed,
    required this.routedTypes,
    required this.shots,
    required this.hits,
    required this.accuracy,
    required this.powderSpent,
    required this.integrity,
    required this.time,
    required this.alliesAfloat,
    required this.alliesTotal,
    required this.stars,
  });

  /// Для `Profile.recordResult` (этап 1).
  BattleResult toBattleResult() => BattleResult(
        win: win,
        stars: List.of(stars),
        powderSpent: powderSpent,
        sunkTypes: Map.of(sunkTypes),
        routedTypes: Map.of(routedTypes),
      );

  Map<String, Object?> toJson() => {
        'win': win,
        'message': message,
        'sunk': sunk,
        'total': total,
        'sunkTypes': Map.of(sunkTypes),
        'routed': routed,
        'routedTypes': Map.of(routedTypes),
        'shots': shots,
        'hits': hits,
        'accuracy': accuracy,
        'powderSpent': powderSpent,
        'integrity': integrity,
        'time': time,
        'alliesAfloat': alliesAfloat,
        'alliesTotal': alliesTotal,
        'stars': List.of(stars),
      };
}
