import 'package:flutter/material.dart' show showLicensePage;
import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../ui/iron/iron.dart';

const _appName = 'Петропавловск';
const _copyright = '© 2026 Алексей Балобанов';
const _privacyUrl = 'https://petropavlovsk.godnocode.ru/privacy.html';

/// Строки об авторских правах шрифтов (первая строка `OFL.txt` каждого) и лицензия.
const _fonts = <(String, String)>[
  ('Old Standard TT', 'Copyright 2011 The Old Standard Project Authors (amkryukov@gmail.com)'),
  ('PT Serif', 'Copyright (c) 2010, ParaType Ltd. (http://www.paratype.com/public)'),
  ('Playfair Display SC', 'Copyright 2017 The Playfair Display Project Authors (https://github.com/clauseggers/Playfair-Display)'),
];
const _fontLicense = 'SIL Open Font License 1.1';

/// Записи звуков: название, автор, лицензия, страница на Freesound.
const _sounds = <(String, String, String, String)>[
  ('Cannon Shot', 'qubodup', 'CC0 1.0', 'https://freesound.org/people/qubodup/sounds/187767/'),
  ('6 inch navel cannon fired up close', 'craigsmith', 'CC0 1.0', 'https://freesound.org/people/craigsmith/sounds/675605/'),
  ('canon.aif', 'man', 'CC BY 4.0', 'https://freesound.org/people/man/sounds/14615/'),
  ('heavy_crate_smash.wav', 'Srehpog', 'CC BY 3.0', 'https://freesound.org/people/Srehpog/sounds/31625/'),
  ('Big Water Splash', 'qubodup', 'CC0 1.0', 'https://freesound.org/people/qubodup/sounds/442773/'),
  ('Big Tree Fall in Forest', 'Kinoton', 'CC0 1.0', 'https://freesound.org/people/Kinoton/sounds/494071/'),
];

/// Библиотеки кода: название, лицензия, правообладатель.
const _code = <(String, String, String)>[
  ('Flutter', 'BSD 3-Clause', 'The Flutter Authors'),
  ('Forge2D 0.14.2+1', 'BSD', 'Copyright 2015, Google Inc.'),
  ('flutter_soloud 5.5.2', 'MIT', 'Copyright (c) 2024 The flutter_soloud Authors'),
  ('SoLoud', 'zlib/libpng', 'Jari Komppa'),
  ('shared_preferences', 'BSD', 'The Flutter Authors'),
  ('yandex_mobileads 8.7.0', 'Apache 2.0; SDK — лицензионное соглашение Яндекса', 'ООО «Яндекс»'),
];

class LicensesScreen extends StatelessWidget {
  const LicensesScreen(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final text = IronTheme.small.copyWith(height: 1.4);
    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(t.toUpperCase(), style: IronTheme.h3),
        );
    return Center(
      child: IronPanel(
        width: 640,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Лицензии', style: IronTheme.h2, textAlign: TextAlign.center),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                    head(_appName),
                    Text(_copyright, style: text),
                    Text('Политика конфиденциальности: $_privacyUrl', style: text),
                    head('Шрифты'),
                    for (final f in _fonts) Text('${f.$1}: ${f.$2}', style: text),
                    Text(_fontLicense, style: text),
                    head('Звуки'),
                    for (final s in _sounds) Text('${s.$1} — ${s.$2}, ${s.$3} (${s.$4})', style: text),
                    const SizedBox(height: 4),
                    Text('Записи сокращены и перекодированы. Остальные звуки синтезированы.', style: text),
                    head('Код'),
                    for (final l in _code) Text('${l.$1} — ${l.$2}, ${l.$3}', style: text),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                IronButton(
                  label: 'Все лицензии библиотек',
                  // маршрут уходит в Navigator приложения: тема MaterialApp (тёмная, PTSerif) у него уже есть
                  onTap: () => showLicensePage(context: context, applicationName: _appName),
                ),
                IronButton(
                  label: 'Назад',
                  kind: IronButtonKind.primary,
                  onTap: () => c.openSettings(back: c.settingsBack),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
