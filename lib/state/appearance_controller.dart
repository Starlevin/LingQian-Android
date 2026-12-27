import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/widgets/prism_glass.dart';

class AppearanceController extends ChangeNotifier {
  static const _kThemeKey = 'lingqian_theme_mode';
  static const _kGlassKey = 'lingqian_glass_tier';

  ThemeMode _themeMode = ThemeMode.system;
  GlassTier _glassTier = GlassTier.standard;

  ThemeMode get themeMode => _themeMode;
  GlassTier get glassTier => _glassTier;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getString(_kThemeKey);
      final g = prefs.getString(_kGlassKey);
      _themeMode = switch (t) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      _glassTier = switch (g) {
        'off' => GlassTier.off,
        'ultra' => GlassTier.ultra,
        _ => GlassTier.standard,
      };
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kThemeKey, mode.name);
    } catch (_) {}
  }

  Future<void> setGlassTier(GlassTier tier) async {
    if (_glassTier == tier) return;
    _glassTier = tier;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kGlassKey, tier.name);
    } catch (_) {}
  }
}
