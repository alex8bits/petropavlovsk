/// Движок звука за интерфейсом: логика боя (`GameSound`, `Ambient`) от него не зависит,
/// тесты идут на подделке. Настоящая реализация (flutter_soloud) — отдельный файл.
library;

abstract class AudioBackend {
  Future<void> init();

  /// Загрузить звук из ассетов (один раз на ключ); возвращает id звука.
  /// `voiceLowpass` — звук будет проигрываться со срезом высоких на голос ([setVoiceLowpass]);
  /// без среза голос звучит как обычно.
  Future<int> load(String assetPath, {bool voiceLowpass = false});

  /// Запустить звук; возвращает id голоса. `speed` меняет высоту и длительность, как `playbackRate`.
  /// Два голоса синхронно: `play(paused: true)` дважды, затем `setPaused(false)` дважды подряд.
  int play(
    int sound, {
    double volume = 1,
    double pan = 0,
    double speed = 1,
    bool loop = false,
    bool paused = false,
  });

  void setPaused(int voice, bool paused);

  /// Плавно довести громкость голоса до `to` за `seconds`.
  void fadeVolume(int voice, double to, double seconds);

  void stop(int voice);

  /// Есть ли срез высоких на отдельный голос.
  bool get supportsVoiceLowpass;

  /// Срез высоких на голос; вызывать, только если [supportsVoiceLowpass].
  /// `hz` передаётся как посчитан (веб: `20000·(cutoff/20000)^off`, до 20000 Гц); реализация сама решает,
  /// как отобразить частоту выше предела движка (SoLoud: 10..8000 Гц) — например, `hz >= 8000` — без среза.
  void setVoiceLowpass(int voice, double hz);

  /// Общая громкость; `fade` — секунды плавного перехода.
  void setGlobalVolume(double v, {double fade = 0.05});

  /// Пауза и снятие паузы всех голосов (сворачивание приложения).
  void setPauseAll(bool paused);

  Future<void> dispose();
}
