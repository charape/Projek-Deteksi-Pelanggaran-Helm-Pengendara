import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';

class StorageService {
  static const String _keyAccessToken = 'auth_access_token';
  static const String _keyRefreshToken = 'auth_refresh_token';
  static const String _keyUserCache = 'user_profile_cache';
  static const String _keyThemeMode = 'app_theme_mode';
  static const String _keyThemePreset = 'app_theme_preset';
  static const String _keyThemeTransition = 'app_theme_transition';
  static const String _keyLocale = 'app_locale';
  static const String _keyYoutubeDownloads = 'youtube_downloads_v1';

  final FlutterSecureStorage _secureStorage;

  StorageService({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyAccessToken, accessToken);
      await prefs.setString(_keyRefreshToken, refreshToken);
      return;
    }
    await _secureStorage.write(key: _keyAccessToken, value: accessToken);
    await _secureStorage.write(key: _keyRefreshToken, value: refreshToken);
  }

  Future<String?> getAccessToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyAccessToken);
    }
    try {
      return await _secureStorage.read(key: _keyAccessToken);
    } catch (_) {
      return null;
    }
  }

  Future<String?> getRefreshToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyRefreshToken);
    }
    try {
      return await _secureStorage.read(key: _keyRefreshToken);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (kIsWeb) {
      await prefs.remove(_keyAccessToken);
      await prefs.remove(_keyRefreshToken);
    } else {
      try {
        await _secureStorage.delete(key: _keyAccessToken);
        await _secureStorage.delete(key: _keyRefreshToken);
      } catch (_) {}
    }
    await prefs.remove(_keyUserCache);
  }

  Future<void> saveCachedUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserCache, jsonEncode(user.toJson()));
  }

  Future<UserModel?> getCachedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyUserCache);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return UserModel.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyThemeMode,
      mode == ThemeMode.dark ? 'dark' : 'light',
    );
  }

  Future<ThemeMode> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keyThemeMode);
    return value == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> saveThemePreset(String presetName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemePreset, presetName);
  }

  Future<String?> getThemePreset() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyThemePreset);
  }

  Future<void> saveThemeTransitionStyle(String styleName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyThemeTransition, styleName);
  }

  Future<String?> getThemeTransitionStyle() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyThemeTransition);
  }

  Future<void> saveLocaleCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLocale, code);
  }

  Future<String> getLocaleCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLocale) ?? 'id';
  }

  Future<void> saveYoutubeDownloadsJson(String rawJson) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyYoutubeDownloads, rawJson);
  }

  Future<String?> getYoutubeDownloadsJson() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyYoutubeDownloads);
  }
}
