import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/storage_service.dart';

typedef ThemeTransitionRunner = Future<void> Function({
  required bool toDark,
  required ThemeTransitionStyle style,
  required VoidCallback applyTheme,
});

class ThemeProvider extends ChangeNotifier {
  final StorageService _storageService;
  ThemeMode _themeMode = ThemeMode.light;
  AppThemePreset _preset = AppThemePreset.emeraldPorcelain;
  ThemeTransitionStyle _transitionStyle = ThemeTransitionStyle.diagonalSlash;
  ThemeTransitionRunner? _transitionRunner;

  ThemeProvider({StorageService? storageService})
      : _storageService = storageService ?? StorageService();

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  AppThemePreset get preset => _preset;
  ThemeTransitionStyle get transitionStyle => _transitionStyle;
  AppPresetPalette get palette => AppTheme.paletteOf(_preset);

  ThemeData get lightThemeData =>
      AppTheme.buildTheme(_preset, Brightness.light);
  ThemeData get darkThemeData => AppTheme.buildTheme(_preset, Brightness.dark);

  void attachTransitionRunner(ThemeTransitionRunner? runner) {
    _transitionRunner = runner;
  }

  Future<void> loadTheme() async {
    _themeMode = await _storageService.getThemeMode();
    final savedPreset = await _storageService.getThemePreset();
    if (savedPreset != null) {
      _preset = AppThemePreset.values.firstWhere(
        (e) => e.name == savedPreset,
        orElse: () => AppThemePreset.emeraldPorcelain,
      );
    }
    final savedStyle = await _storageService.getThemeTransitionStyle();
    if (savedStyle != null) {
      _transitionStyle = ThemeTransitionStyle.values.firstWhere(
        (e) => e.name == savedStyle,
        orElse: () => ThemeTransitionStyle.diagonalSlash,
      );
    }
    notifyListeners();
  }

  Future<void> toggleDarkMode(bool enabled) async {
    final targetMode = enabled ? ThemeMode.dark : ThemeMode.light;
    if (targetMode == _themeMode) return;

    void apply() {
      _themeMode = targetMode;
      notifyListeners();
    }

    final runner = _transitionRunner;
    if (runner != null) {
      await runner(
        toDark: enabled,
        style: _transitionStyle,
        applyTheme: apply,
      );
    } else {
      apply();
    }
    await _storageService.saveThemeMode(_themeMode);
  }

  Future<void> setPreset(AppThemePreset nextPreset) async {
    if (nextPreset == _preset) return;

    void apply() {
      _preset = nextPreset;
      notifyListeners();
    }

    final runner = _transitionRunner;
    if (runner != null) {
      await runner(
        toDark: isDarkMode,
        style: _transitionStyle,
        applyTheme: apply,
      );
    } else {
      apply();
    }
    await _storageService.saveThemePreset(_preset.name);
  }

  Future<void> setTransitionStyle(ThemeTransitionStyle style) async {
    if (style == _transitionStyle) return;
    _transitionStyle = style;
    notifyListeners();
    await _storageService.saveThemeTransitionStyle(style.name);
  }
}
