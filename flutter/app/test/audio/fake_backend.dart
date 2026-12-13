import 'package:petropavlovsk/audio/audio_backend.dart';

class PlayCall {
  PlayCall(this.voice, this.sound, this.volume, this.pan, this.speed, this.loop, this.paused);
  final int voice, sound;
  final double volume, pan, speed;
  final bool loop;
  bool paused;
}

/// Подделка движка: пишет вызовы в журнал.
class FakeAudioBackend implements AudioBackend {
  FakeAudioBackend({this.lowpass = true});

  final bool lowpass;
  final List<String> log = [];
  final List<PlayCall> plays = [];
  final Map<int, double> lowpassHz = {};
  final Map<int, double> fades = {};
  final Set<int> failLoad = {};
  final Set<String> lowpassLoaded = {};
  bool failPlay = false;
  int failPlayAfter = 0;
  double globalVolume = 1;
  int _nextSound = 1, _nextVoice = 100;
  final Map<String, int> loaded = {};

  @override
  Future<void> init() async => log.add('init');

  @override
  Future<int> load(String assetPath, {bool voiceLowpass = false}) async {
    if (voiceLowpass) lowpassLoaded.add(assetPath);
    if (assetPath.contains('missing')) throw Exception('нет файла');
    return loaded.putIfAbsent(assetPath, () => _nextSound++);
  }

  @override
  int play(int sound, {double volume = 1, double pan = 0, double speed = 1, bool loop = false, bool paused = false}) {
    if (failPlay && plays.length >= failPlayAfter) throw Exception('play упал');
    final c = PlayCall(_nextVoice++, sound, volume, pan, speed, loop, paused);
    plays.add(c);
    log.add('play ${c.voice}');
    return c.voice;
  }

  @override
  void setPaused(int voice, bool paused) {
    plays.firstWhere((p) => p.voice == voice).paused = paused;
    log.add('setPaused $voice $paused');
  }

  @override
  void fadeVolume(int voice, double to, double seconds) {
    fades[voice] = to;
    log.add('fade $voice');
  }

  @override
  void stop(int voice) {
    log.add('stop $voice');
    plays.where((p) => p.voice == voice).forEach((p) => p.paused = true);
  }

  @override
  bool get supportsVoiceLowpass => lowpass;

  @override
  void setVoiceLowpass(int voice, double hz) {
    lowpassHz[voice] = hz;
    log.add('lowpass $voice');
  }

  @override
  void setGlobalVolume(double v, {double fade = 0.05}) => globalVolume = v;

  @override
  void setPauseAll(bool paused) => log.add('pauseAll $paused');

  @override
  Future<void> dispose() async => log.add('dispose');
}
