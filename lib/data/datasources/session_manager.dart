import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';

class SessionManager {
  static const String defaultBaseUrl = 'https://simoni-pu.dogiyaikab.go.id';
  static const String localBaseUrl = 'https://blinker-upfront-rifling.ngrok-free.dev';

  /// Batas maksimal sesi login luring tanpa koneksi ke server (dalam hari).
  static const int sessionOfflineTtlDays = 14;

  static const String _keyIsLoggedIn = 'is_logged_in';
  static const String _keyToken = 'bearer_token';
  static const String _keyUser = 'user_json';
  static const String _keyLastOnlineAuthAt = 'last_online_auth_at';
  static const String _keyDbEncryptionKey = 'db_encryption_key';
  static const String _keyBaseUrl = 'environment_base_url';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  Future<String?> _readSecure(String key) async {
    try {
      return await _secureStorage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSecure(String key, String value) async {
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<void> _deleteSecure(String key) async {
    try {
      await _secureStorage.delete(key: key);
    } catch (_) {}
  }

  /// Migrasi data sesi plaintext lama dari SharedPreferences ke SecureStorage (sekali jalan).
  Future<void> _migrateLegacyPrefsIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacyToken = prefs.getString(_keyToken);
      final legacyUser = prefs.getString(_keyUser);
      final legacyLoggedIn = prefs.getBool(_keyIsLoggedIn);

      if (legacyToken != null && legacyToken.isNotEmpty) {
        final existing = await _readSecure(_keyToken);
        if (existing == null || existing.isEmpty) {
          await _writeSecure(_keyToken, legacyToken);
          if (legacyUser != null && legacyUser.isNotEmpty) {
            await _writeSecure(_keyUser, legacyUser);
          }
          if (legacyLoggedIn == true) {
            await _writeSecure(_keyIsLoggedIn, 'true');
            await _writeSecure(
              _keyLastOnlineAuthAt,
              DateTime.now().toUtc().toIso8601String(),
            );
          }
        }
      }

      if (prefs.containsKey(_keyToken)) await prefs.remove(_keyToken);
      if (prefs.containsKey(_keyUser)) await prefs.remove(_keyUser);
      if (prefs.containsKey(_keyIsLoggedIn)) await prefs.remove(_keyIsLoggedIn);
    } catch (_) {}
  }

  Future<void> saveSession({
    required String token,
    required UserModel user,
  }) async {
    await _writeSecure(_keyIsLoggedIn, 'true');
    await _writeSecure(_keyToken, token);
    await _writeSecure(_keyUser, jsonEncode(user.toJson()));
    await _writeSecure(
      _keyLastOnlineAuthAt,
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  /// Perbarui stempel waktu aktivitas daring agar TTL sesi luring diperpanjang.
  Future<void> touchOnlineActivity() async {
    final loggedIn = await _readSecure(_keyIsLoggedIn);
    if (loggedIn == 'true') {
      await _writeSecure(
        _keyLastOnlineAuthAt,
        DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  Future<DateTime?> getLastOnlineAuthAt() async {
    final raw = await _readSecure(_keyLastOnlineAuthAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<bool> isSessionExpired() async {
    final lastOnline = await getLastOnlineAuthAt();
    if (lastOnline == null) return false;
    final age = DateTime.now().toUtc().difference(lastOnline.toUtc());
    return age.inDays >= sessionOfflineTtlDays;
  }

  Future<bool> isLoggedIn() async {
    await _migrateLegacyPrefsIfNeeded();
    final loggedIn = (await _readSecure(_keyIsLoggedIn)) == 'true';
    final token = await _readSecure(_keyToken);
    if (!loggedIn || token == null || token.isEmpty) {
      return false;
    }
    if (await isSessionExpired()) {
      return false;
    }
    return true;
  }

  Future<String?> getToken() async {
    await _migrateLegacyPrefsIfNeeded();
    return await _readSecure(_keyToken);
  }

  Future<UserModel?> getUser() async {
    await _migrateLegacyPrefsIfNeeded();
    final userStr = await _readSecure(_keyUser);
    if (userStr != null && userStr.isNotEmpty) {
      try {
        final Map<String, dynamic> json = jsonDecode(userStr);
        return UserModel.fromJson(json);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Mengambil atau membuat kunci enkripsi acak 256-bit (hex) untuk SQLCipher.
  Future<String> getOrCreateDbKey() async {
    final existing = await _readSecure(_keyDbEncryptionKey);
    if (existing != null && existing.length >= 32) {
      return existing;
    }
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final keyHex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await _writeSecure(_keyDbEncryptionKey, keyHex);
    return keyHex;
  }

  Future<String> getBaseUrl() async {
    if (!kDebugMode) {
      return defaultBaseUrl;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyBaseUrl) ?? defaultBaseUrl;
    } catch (_) {
      return defaultBaseUrl;
    }
  }

  Future<void> setBaseUrl(String url) async {
    if (!kDebugMode) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, url);
  }

  Future<void> clearSession() async {
    await _deleteSecure(_keyIsLoggedIn);
    await _deleteSecure(_keyToken);
    await _deleteSecure(_keyUser);
    await _deleteSecure(_keyLastOnlineAuthAt);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyIsLoggedIn);
      await prefs.remove(_keyToken);
      await prefs.remove(_keyUser);
    } catch (_) {}
  }
}
