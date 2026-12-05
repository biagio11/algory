import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/config.dart';
import 'app/settings.dart';
import 'app/theme.dart';
import 'ui/home.dart';
import 'ui/widgets/theme_reveal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicences();
  AppSettings.instance.load();
  runApp(const AlgoryApp());
}

void _registerFontLicences() {
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [
      ('Roboto', 'roboto_license.txt'),
      ('JetBrains Mono', 'OFL-JetBrainsMono.txt'),
      ('VT323', 'OFL-VT323.txt'),
      ('Silkscreen', 'OFL-Silkscreen.txt'),
    ]) {
      final text = await rootBundle.loadString('assets/fonts/$file');
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}

class AlgoryApp extends StatelessWidget {
  const AlgoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return MaterialApp(
          title: tr('$kAppName · diagrammi di flusso', '$kAppName · flowcharts'),
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: s.themeMode,
          themeAnimationDuration: Duration.zero,
          locale: Locale(s.lang),
          supportedLocales: const [Locale('it'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final sys = mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.3);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear((sys.scale(100) / 100 * s.look.textScale).clamp(.85, 1.5))),
              child: ThemeReveal(child: child ?? const SizedBox()),
            );
          },
          home: KeyedSubtree(key: ValueKey(s.lang), child: const HomePage()),
        );
      },
    );
  }
}
