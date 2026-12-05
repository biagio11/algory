import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ui/home.dart';

void main() => runApp(const AlgoryApp());

class AlgoryApp extends StatelessWidget {
  const AlgoryApp({super.key});

  ThemeData _theme(Brightness b) {
    final cs = ColorScheme.fromSeed(seedColor: const Color(0xFF3B5BDB), brightness: b);
    return ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      // Bundled font: the app never asks Google Fonts or other servers.
      fontFamily: 'Roboto',
      appBarTheme: AppBarTheme(backgroundColor: cs.surfaceContainerLow, scrolledUnderElevation: 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const HomePage(),
    );
  }
}
