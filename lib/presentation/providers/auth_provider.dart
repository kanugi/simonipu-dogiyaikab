import 'package:flutter/material.dart';
import '../../data/datasources/api_service.dart';
import '../../data/datasources/session_manager.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/simoni_repository.dart';

class AuthProvider extends ChangeNotifier {
  final SimoniRepository _repository = SimoniRepository();

  bool _isLoggedIn = false;
  bool _isCheckingSession = true;
  bool _isLoggingIn = false;
  UserModel? _user;
  String _baseUrl = SessionManager.defaultBaseUrl;
  String? _errorMessage;
  String? _sessionNotice;

  bool get isLoggedIn => _isLoggedIn;
  bool get isCheckingSession => _isCheckingSession;
  bool get isLoggingIn => _isLoggingIn;
  bool get isLoading => _isCheckingSession;
  UserModel? get user => _user;
  String get baseUrl => _baseUrl;
  String? get errorMessage => _errorMessage;
  String? get sessionNotice => _sessionNotice;

  String get name {
    final nama = _user?.nama.trim() ?? '';
    if (nama.isNotEmpty) return nama;
    final username = _user?.username.trim() ?? '';
    if (username.isNotEmpty) return username;
    return 'Petugas PUPR';
  }

  String get username => _user?.username ?? '';
  int get status => _user?.status ?? 0;
  String get jabatan => _user?.source ?? '';
  bool get canWrite => _user?.canWrite ?? false;
  bool get canVerify => _user?.canVerify ?? false;

  bool get isProductionEnv => _baseUrl == SessionManager.defaultBaseUrl;

  String get roleName {
    switch (status) {
      case 1:
        return 'Super Admin';
      case 2:
        return 'Admin Bidang';
      case 3:
        return 'User Bidang';
      case 4:
        return 'Surveyor';
      case 5:
        return 'Rekanan';
      case 6:
        return 'Auditor';
      default:
        return 'User';
    }
  }

  AuthProvider() {
    ApiService.onUnauthorized = _handleUnauthorized;
    checkSession();
  }

  void clearSessionNotice() {
    if (_sessionNotice != null) {
      _sessionNotice = null;
      notifyListeners();
    }
  }

  Future<void> _handleUnauthorized(String message) async {
    if (!_isLoggedIn) return;
    _repository.resetClient();
    await _repository.logout();
    _isLoggedIn = false;
    _user = null;
    _sessionNotice = message;
    notifyListeners();
  }

  Future<void> checkSession() async {
    _isCheckingSession = true;
    notifyListeners();

    try {
      _baseUrl = await _repository.getBaseUrl();
      final expired = await _repository.isSessionExpired();
      if (expired) {
        await _repository.logout();
        _isLoggedIn = false;
        _user = null;
        _sessionNotice =
            'Masa aktif sesi luring (${SessionManager.sessionOfflineTtlDays} hari) telah berakhir. Silakan masuk kembali saat terhubung internet.';
      } else {
        _isLoggedIn = await _repository.isLoggedIn();
        if (_isLoggedIn) {
          _user = await _repository.getUser();
        }
      }
    } catch (_) {
      _isLoggedIn = false;
      _user = null;
    }

    _isCheckingSession = false;
    notifyListeners();
  }

  Future<bool> login(String username, String password) async {
    _isLoggingIn = true;
    _errorMessage = null;
    _sessionNotice = null;
    notifyListeners();

    try {
      final result = await _repository.login(username, password);
      _user = result['user'] as UserModel?;
      _isLoggedIn = true;
      _isLoggingIn = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoggedIn = false;
      _isLoggingIn = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Terjadi kesalahan sistem saat login: $e';
      _isLoggedIn = false;
      _isLoggingIn = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _isCheckingSession = true;
    notifyListeners();

    _repository.resetClient();
    await _repository.logout();
    _isLoggedIn = false;
    _user = null;
    _sessionNotice = null;

    _isCheckingSession = false;
    notifyListeners();
  }

  Future<void> setBaseUrl(String newBaseUrl) async {
    _isCheckingSession = true;
    notifyListeners();

    _repository.resetClient();
    await _repository.setBaseUrl(newBaseUrl);
    _baseUrl = newBaseUrl;

    if (_isLoggedIn) {
      await logout();
    } else {
      _isCheckingSession = false;
      notifyListeners();
    }
  }

  Future<void> switchEnvironment(String newBaseUrl) async {
    await setBaseUrl(newBaseUrl);
  }
}
