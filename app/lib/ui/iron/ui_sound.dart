/// Звук интерфейса: щелчок кнопок экранов. Подключается из `AudioService`, чтобы виджеты не зависели от `audio/`.
library;

import 'package:flutter/foundation.dart';

abstract final class UiSound {
  /// Задаётся в `AudioService.start`; без звука — пусто.
  static VoidCallback? onClick;

  static void click() => onClick?.call();
}
