import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/profile_service.dart';
import '../services/storage_service.dart';

class AuthProvider extends ChangeNotifier {
  final StorageService _storageService;
  final AuthService _authService;
  final ProfileService _profileService;

  UserModel? _user;
  String? _accessToken;
  bool _isLoading = false;
  bool _isInitialized = false;
  bool _lastAuthCancelled = false;
  String? _errorMessage;
  GoogleConfigMismatchException? _lastGoogleConfigError;

  AuthProvider({
    StorageService? storageService,
    AuthService? authService,
    ProfileService? profileService,
  })  : _storageService = storageService ?? StorageService(),
        _authService = authService ?? AuthService(),
        _profileService = profileService ?? ProfileService();

  UserModel? get user => _user;
  String? get accessToken => _accessToken;
  bool get isAuthenticated => _accessToken != null && _user != null;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  bool get lastAuthCancelled => _lastAuthCancelled;
  String? get errorMessage => _errorMessage;
  GoogleConfigMismatchException? get lastGoogleConfigError => _lastGoogleConfigError;

  void clearError() {
    _errorMessage = null;
    _lastAuthCancelled = false;
    _lastGoogleConfigError = null;
    notifyListeners();
  }

  Future<bool> checkSavedSession() async {
    _isLoading = true;
    notifyListeners();
    try {
      final token = await _storageService.getAccessToken();
      if (token == null || token.isEmpty) {
        _user = null;
        _accessToken = null;
        return false;
      }

      _accessToken = token;
      try {
        final freshUser = await _profileService.fetchProfile(token);
        _user = freshUser;
        await _storageService.saveCachedUser(freshUser);
        return true;
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          final refresh = await _storageService.getRefreshToken();
          if (refresh != null && refresh.isNotEmpty) {
            try {
              final refreshed = await _authService.refreshToken(refresh);
              await _applySession(refreshed);
              return true;
            } catch (_) {
              await _storageService.clearSession();
              _user = null;
              _accessToken = null;
              return false;
            }
          }
          await _storageService.clearSession();
          _user = null;
          _accessToken = null;
          return false;
        }
        // Jika offline sementara, gunakan cache profil agar sesi tetap utuh
        final cached = await _storageService.getCachedUser();
        if (cached != null) {
          _user = cached;
          return true;
        }
        return false;
      }
    } finally {
      _isLoading = false;
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> _applySession(AuthSessionResult session) async {
    _accessToken = session.accessToken;
    _user = session.user;
    await _storageService.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await _storageService.saveCachedUser(session.user);
  }

  Future<bool> login({required String email, required String password}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session = await _authService.login(email: email, password: password);
      await _applySession(session);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String name,
    required String nip,
    required String phone,
    required String email,
    required String location,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session = await _authService.register(
        name: name,
        nip: nip,
        phone: phone,
        email: email,
        location: location,
        password: password,
      );
      await _applySession(session);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> loginWithGoogle() async {
    _isLoading = true;
    _errorMessage = null;
    _lastAuthCancelled = false;
    _lastGoogleConfigError = null;
    notifyListeners();
    try {
      final session = await _authService.signInWithGoogle();
      await _applySession(session);
      return true;
    } on AuthCancelledException {
      _lastAuthCancelled = true;
      _errorMessage = null;
      return false;
    } on GoogleConfigMismatchException catch (e) {
      _lastGoogleConfigError = e;
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> loginWithApple() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final session = await _authService.signInWithApple();
      await _applySession(session);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String> requestPasswordReset(String email) {
    return _authService.forgotPassword(email);
  }

  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _authService.resetPassword(
      email: email,
      code: code,
      newPassword: newPassword,
    );
  }

  Future<bool> setPassword({
    required String newPassword,
    String? currentPassword,
  }) async {
    final token = _accessToken;
    if (token == null || token.isEmpty) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      UserModel updated;
      try {
        updated = await _profileService.setPassword(
          token,
          newPassword: newPassword,
          currentPassword: currentPassword,
        );
      } on ApiException catch (e) {
        if (e.statusCode == 401 && currentPassword == null) {
          final newToken = await refreshAccessTokenOnce();
          if (newToken == null) rethrow;
          updated = await _profileService.setPassword(
            newToken,
            newPassword: newPassword,
            currentPassword: currentPassword,
          );
        } else {
          rethrow;
        }
      }
      _user = updated;
      await _storageService.saveCachedUser(updated);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> refreshAccessTokenOnce() async {
    final refresh = await _storageService.getRefreshToken();
    if (refresh == null || refresh.isEmpty) return null;
    try {
      final refreshed = await _authService.refreshToken(refresh);
      await _applySession(refreshed);
      notifyListeners();
      return refreshed.accessToken;
    } catch (_) {
      await logout();
      return null;
    }
  }

  Future<void> refreshProfile() async {
    final token = _accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final freshUser = await _profileService.fetchProfile(token);
      _user = freshUser;
      await _storageService.saveCachedUser(freshUser);
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> updateProfile({
    required String name,
    required String nip,
    required String phone,
    required String location,
  }) async {
    final token = _accessToken;
    if (token == null) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      UserModel updated;
      try {
        updated = await _profileService.updateProfile(
          token,
          name: name,
          nip: nip,
          phone: phone,
          location: location,
        );
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          final newToken = await refreshAccessTokenOnce();
          if (newToken == null) rethrow;
          updated = await _profileService.updateProfile(
            newToken,
            name: name,
            nip: nip,
            phone: phone,
            location: location,
          );
        } else {
          rethrow;
        }
      }
      _user = updated;
      await _storageService.saveCachedUser(updated);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> uploadAvatar(
    Uint8List imageBytes, {
    String filename = 'avatar.jpg',
  }) async {
    final token = _accessToken;
    if (token == null) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final updated = await _profileService.uploadAvatar(
        token,
        imageBytes,
        filename: filename,
      );
      _user = updated;
      await _storageService.saveCachedUser(updated);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    final accessToken = _accessToken;
    final refreshToken = await _storageService.getRefreshToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      await _authService.logoutServer(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    }
    await _authService.signOutGoogle();
    await _storageService.clearSession();
    _user = null;
    _accessToken = null;
    _errorMessage = null;
    notifyListeners();
  }
}
