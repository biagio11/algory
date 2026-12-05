import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import '../platform/io.dart';
import 'i18n.dart';
import 'look.dart';

export 'i18n.dart';
export 'look.dart';

/// App-wide preferences, stored only in this browser (localStorage).
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  ThemeMode themeMode = ThemeMode.dark;
  String lang = 'it';
  bool animations = true;
  bool quiz = false; // step-by-step asks questions
  Look look = const Look();

  void load() {
    final sys = PlatformDispatcher.instance.locale.languageCode;
    lang = storageGet('algory.lang') ?? (sys == 'en' ? 'en' : 'it');
    if (lang != 'it' && lang != 'en') lang = 'it';
    appLang = lang;
    themeMode = switch (storageGet('algory.theme')) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    animations = storageGet('algory.anim') != 'false';
    quiz = storageGet('algory.quiz') == 'true';
    look = const Look();
    final raw = storageGet('algory.look');
    if (raw != null) {
      try {
        look = Look.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    appLook = look;
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    storageSet('algory.theme', m.name);
    notifyListeners();
  }

  void setLang(String l) {
    lang = l;
    appLang = l;
    storageSet('algory.lang', l);
    notifyListeners();
  }

  void setAnimations(bool v) {
    animations = v;
    storageSet('algory.anim', '$v');
    notifyListeners();
  }

  void setQuiz(bool v) {
    quiz = v;
    storageSet('algory.quiz', '$v');
    notifyListeners();
  }

  void setLook(Look l) {
    if (l == look) return;
    look = l;
    appLook = l;
    storageSet('algory.look', jsonEncode(l.toJson()));
    notifyListeners();
  }

  /// Removes preferences and programs saved by Algory in this browser.
  void clearAll() {
    for (final k in storageKeys()) {
      if (k.startsWith('algory.')) storageRemove(k);
    }
    load();
    notifyListeners();
  }
}
