import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';

import 'ads/rewarded_ads.dart';
import 'data/asset_data.dart';
import 'app_controller.dart';
import 'app_shell.dart';
import 'audio/audio_service.dart';
import 'storage/prefs_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  LicenseRegistry.addLicense(() async* {
    for (final (name, path) in const [
      ('Old Standard TT', 'assets/fonts/oldstandardtt/OFL.txt'),
      ('PT Serif', 'assets/fonts/ptserif/OFL.txt'),
      ('Playfair Display SC', 'assets/fonts/playfairdisplaysc/OFL.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString(path));
    }
  });
  final data = await loadGameDataFromAssets();
  final storage = await PrefsStorage.create(onError: (e) => debugPrint('Не удалось записать: $e'));
  final profile = Profile(data, storage, onWarn: debugPrint)..load();
  final settings = Settings(storage)..load();
  final audio = AudioService();
  final ads = YandexRewardedAds.create();
  final controller = AppController(data: data, profile: profile, settings: settings, audio: audio, ads: ads);
  runApp(PetropavlovskApp(controller));
  audio.start(data: data, settings: settings, game: () => controller.game);
}

class PetropavlovskApp extends StatelessWidget {
  final AppController controller;
  const PetropavlovskApp(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Петропавловск',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'PTSerif'),
      home: AppShell(controller),
    );
  }
}
