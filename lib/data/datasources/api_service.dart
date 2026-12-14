import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../core/utils/geo_payload_helper.dart';
import '../models/foto_kendali.dart';
import '../models/paket_pekerjaan.dart';
import '../models/user_model.dart';
import 'session_manager.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetworkError;
  final bool isUnauthorized;
  final bool isInvalidResponseFormat;

  ApiException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
    this.isUnauthorized = false,
    this.isInvalidResponseFormat = false,
  });

  /// Bernilai `true` hanya untuk penolakan validasi/aturan bisnis resmi (JSON) dari API,
  /// bukan error jaringan, gateway/tunnel non-JSON (mis. ngrok 404), atau server 5xx.
  bool get isValidationRejection =>
      !isNetworkError &&
      !isUnauthorized &&
      !isInvalidResponseFormat &&
      (statusCode == 400 ||
          statusCode == 403 ||
          statusCode == 404 ||
          statusCode == 413 ||
          statusCode == 422);

  @override
  String toString() => message;
}

class ApiService {
  /// Callback global ketika server mengembalikan HTTP 401/403 (token kedaluwarsa atau akun dikunci).
  static void Function(String message)? onUnauthorized;

  final SessionManager _sessionManager = SessionManager();
  http.Client _client = http.Client();

  /// Reset dan tutup semua socket TCP menggantung pada http.Client instance.
  void resetClient() {
    try {
      _client.close();
    } catch (_) {}
    _client = http.Client();
    debugPrint('ApiService: http.Client instance berhasil di-reset & socket lama ditutup.');
  }

  Future<String> _getBaseUrl() async {
    return await _sessionManager.getBaseUrl();
  }

  Future<Map<String, String>> _getHeaders({bool isJson = true}) async {
    final token = await _sessionManager.getToken();
    final Map<String, String> headers = {};
    if (isJson) {
      headers['Content-Type'] = 'application/json';
      headers['Accept'] = 'application/json';
    }
    if (kDebugMode) {
      headers['ngrok-skip-browser-warning'] = 'true';
    }
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  void _checkUnauthorized(int statusCode, String? serverMsg) {
    if (statusCode == 401 || statusCode == 403) {
      final msg = (serverMsg != null && serverMsg.isNotEmpty)
          ? serverMsg
          : 'Sesi Anda telah berakhir atau akun dinonaktifkan oleh administrator. Silakan login kembali.';
      onUnauthorized?.call(msg);
      throw ApiException(msg, statusCode: statusCode, isUnauthorized: true);
    }
  }

  /// a.) POST Login [/api/v1/login]
  Future<Map<String, dynamic>> login(
    String username,
    String password,
  ) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/login');

      final response = await _client
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (kDebugMode) 'ngrok-skip-browser-warning': 'true',
            },
            body: jsonEncode({
              'username': username,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body);
      } catch (_) {}

      if (response.statusCode == 200 && body['success'] == true) {
        final data = body['data'];
        final String token = data['token'];
        final UserModel user = UserModel.fromJson(data['user']);

        await _sessionManager.saveSession(
          token: token,
          user: user,
        );

        return {
          'token': token,
          'user': user,
          'message': body['message'] ?? 'Login berhasil',
        };
      } else {
        String errorMsg = body['message']?.toString() ??
            body['errors']?.toString() ??
            '';

        if (errorMsg.isEmpty) {
          if (response.statusCode == 401 || response.statusCode == 400) {
            errorMsg = 'Kombinasi Username dan Password tidak sesuai';
          } else if (response.statusCode == 403) {
            errorMsg = 'Akun Anda sedang dikunci atau dinonaktifkan. Hubungi Administrator Dinas.';
          } else if (response.statusCode == 500) {
            errorMsg = 'Terjadi kendala pada server (Error 500). Silakan hubungi admin.';
          } else {
            errorMsg = 'Gagal login. Periksa username dan password Anda.';
          }
        }

        throw ApiException(
          errorMsg,
          statusCode: response.statusCode,
        );
      }
    } on SocketException catch (e) {
      resetClient();
      debugPrint('LOGIN SOCKET ERROR: $e');

      throw ApiException(
        'Tidak dapat terhubung ke server API. '
        'Periksa koneksi internet, VPN, atau environment URL Anda.',
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      resetClient();
      debugPrint('LOGIN CLIENT ERROR: $e');

      throw ApiException(
        'Gagal berkomunikasi dengan server API.',
        isNetworkError: true,
      );
    } on TimeoutException catch (e) {
      resetClient();
      debugPrint('LOGIN TIMEOUT ERROR: $e');

      throw ApiException(
        'Koneksi ke server waktu habis (Timeout 15s). Pastikan internet Anda aktif dan coba lagi.',
        isNetworkError: true,
      );
    } on HandshakeException catch (e) {
      resetClient();
      debugPrint('LOGIN HANDSHAKE ERROR: $e');

      throw ApiException(
        'Gagal verifikasi sertifikat SSL server. Pastikan jam perangkat akurat dan koneksi internet valid.',
      );
    }
  }

  /// b.) GET All Paket [/api/v1/paket]
  Future<Map<String, dynamic>> getAllPaket({
    String? search,
    String? tahun,
    int page = 1,
    int limit = 10,
    int? idRekanan,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
      };

      if (search != null && search.trim().isNotEmpty) {
        queryParams['search'] = search.trim();
      }
      if (tahun != null && tahun.trim().isNotEmpty) {
        queryParams['tahun'] = tahun.trim();
      }
      if (idRekanan != null) {
        queryParams['id_rekanan'] = idRekanan.toString();
      }

      final url = Uri.parse('$baseUrl/api/v1/paket').replace(queryParameters: queryParams);
      final headers = await _getHeaders();

      final response = await _client.get(url, headers: headers).timeout(const Duration(seconds: 15));
      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if (response.statusCode == 200 && body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        final data = body['data'];
        final List<dynamic> paketListRaw = data['paket'] as List<dynamic>? ?? [];
        final List<PaketPekerjaan> paketList =
            paketListRaw.map((e) => PaketPekerjaan.fromJson(e)).toList();

        return {
          'paket': paketList,
          'total': data['total'] ?? paketList.length,
          'page': data['page'] ?? page,
          'limit': data['limit'] ?? limit,
        };
      } else {
        final errorMsg = body['message'] ?? 'Gagal mengambil data paket pekerjaan.';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      resetClient();
      throw ApiException('Koneksi internet bermasalah saat mengambil data paket.', isNetworkError: true);
    } on TimeoutException {
      resetClient();
      throw ApiException('Waktu koneksi habis saat mengambil data paket.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan saat memuat paket: $e');
    }
  }

  /// c.) GET by id paket / detail paket [/api/v1/paket/{id}]
  Future<PaketPekerjaan> getPaketDetail(int id) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/paket/$id');
      final headers = await _getHeaders();

      final response = await _client.get(url, headers: headers).timeout(const Duration(seconds: 15));
      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if (response.statusCode == 200 && body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        return PaketPekerjaan.fromJson(body['data']);
      } else {
        final errorMsg = body['message'] ?? 'Gagal mengambil detail paket pekerjaan.';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      resetClient();
      throw ApiException('Koneksi ke server terputus saat mengambil detail paket.', isNetworkError: true);
    } on TimeoutException {
      resetClient();
      throw ApiException('Waktu koneksi habis saat mengambil detail paket.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan detail paket: $e');
    }
  }

  /// d.) GET History Photos kendali Paket [/api/v1/paket/{id}/foto]
  Future<List<FotoKendali>> getPaketFotoHistory(int id) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/paket/$id/foto');
      final headers = await _getHeaders();

      headers['Cache-Control'] = 'no-cache, no-store, must-revalidate';
      headers['Pragma'] = 'no-cache';

      final response = await _client
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if (response.statusCode == 200 &&
          (body['success'] == true || body['status'] == 200)) {
        await _sessionManager.touchOnlineActivity();
        final data = body['data'];
        List<dynamic> dataList = [];
        if (data is Map) {
          final fotoVal = data['foto'];
          if (fotoVal is List) {
            dataList = fotoVal;
          } else if (data['data'] is List) {
            dataList = data['data'] as List;
          }
        } else if (data is List) {
          dataList = data;
        }

        final List<FotoKendali> result = [];
        for (int i = 0; i < dataList.length; i++) {
          final item = dataList[i];
          if (item is Map<String, dynamic>) {
            try {
              final parsed = FotoKendali.fromJson(item);
              result.add(parsed);
            } catch (e) {
              debugPrint('[ApiService] Gagal parse item[$i]: $e');
            }
          }
        }

        return result;
      } else {
        final errorMsg = body['message'] ?? 'Gagal mengambil foto riwayat kendali.';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      resetClient();
      throw ApiException('Koneksi ke server terputus saat memuat foto riwayat.', isNetworkError: true);
    } on TimeoutException {
      resetClient();
      throw ApiException('Waktu koneksi habis saat memuat foto riwayat.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan saat memuat foto riwayat: $e');
    }
  }

  /// e.) POST Input progress [/api/v1/kendali]
  Future<Map<String, dynamic>> postInputProgress({
    required int proyekId,
    required double majufreal,
    required double majukeuangan,
    String? keterangan,
    required String foto1Path,
    String? foto2Path,
    String? info1,
    String? info2,
    String? clientUuid,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/kendali');
      final token = await _sessionManager.getToken();

      final request = http.MultipartRequest('POST', url);

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.headers['Accept'] = 'application/json';
      if (kDebugMode) {
        request.headers['ngrok-skip-browser-warning'] = 'true';
      }

      request.fields['proyekid'] = proyekId.toString();
      request.fields['majufreal'] = majufreal.toString();
      request.fields['majukeuangan'] = majukeuangan.toString();
      if (keterangan != null && keterangan.isNotEmpty) {
        request.fields['keterangan'] = keterangan;
      }
      if (clientUuid != null && clientUuid.isNotEmpty) {
        request.fields['client_uuid'] = clientUuid;
      }
      if (info1 != null && info1.isNotEmpty) {
        request.fields['info1'] = info1;
      }
      if (info2 != null && info2.isNotEmpty) {
        request.fields['info2'] = info2;
      }
      GeoPayloadHelper.applyMultipartGeoFields(
        request.fields,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt,
      );

      if (foto1Path.isNotEmpty && File(foto1Path).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('foto1', foto1Path));
      } else {
        throw ApiException('Foto 1 (wajib) belum dipilih atau file tidak ditemukan.');
      }

      if (foto2Path != null && foto2Path.isNotEmpty && File(foto2Path).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('foto2', foto2Path));
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 413) {
        throw ApiException(
          'Ukuran file terlalu besar (Request Entity Too Large - 413). Batas maksimal upload foto adalah 1 MB.',
          statusCode: 413,
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('text/html') || response.body.trimLeft().startsWith('<')) {
        if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 302) {
          _checkUnauthorized(401, 'Sesi Anda telah berakhir. Silakan login ulang.');
        }
        debugPrint('[ApiService] HTML response on POST $url (HTTP ${response.statusCode})');
        throw ApiException(
          'Server mengembalikan respons tidak valid (HTTP ${response.statusCode}) pada ${url.host}${url.path}.',
          statusCode: response.statusCode,
          isInvalidResponseFormat: true,
        );
      }

      Map<String, dynamic> body;
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } on FormatException {
        final snippet = response.body.length > 180
            ? response.body.substring(0, 180)
            : response.body;
        debugPrint('[ApiService] Non-JSON response on POST $url (HTTP ${response.statusCode}): $snippet');
        throw ApiException(
          'Format respons server tidak valid (bukan JSON). HTTP ${response.statusCode} pada ${url.host}${url.path}.',
          statusCode: response.statusCode,
          isInvalidResponseFormat: true,
        );
      }

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        return {
          'message': body['message'] ?? 'Lembar kendali berhasil dikirim',
          'data': body['data'],
        };
      } else {
        final errorMsg = body['message'] ??
            body['errors'] ??
            'Gagal mengirim lembar kendali progres. HTTP ${response.statusCode}';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      throw ApiException('Gagal terhubung ke server saat mengunggah progres.', isNetworkError: true);
    } on TimeoutException {
      throw ApiException('Waktu koneksi habis saat mengunggah foto. Coba lagi.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan saat kirim progres: $e');
    }
  }

  /// f.) PUT Edit progress kendali [/api/v1/kendali/{kendaliid}]
  Future<Map<String, dynamic>> putEditKendali({
    required int kendaliId,
    required double majufreal,
    required double majukeuangan,
    String? keterangan,
    String? foto1Path,
    String? foto2Path,
    String? info1,
    String? info2,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/kendali/$kendaliId');
      final token = await _sessionManager.getToken();

      final request = http.MultipartRequest('PUT', url);

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.headers['Accept'] = 'application/json';
      if (kDebugMode) {
        request.headers['ngrok-skip-browser-warning'] = 'true';
      }

      request.fields['_method'] = 'PUT';
      request.fields['majufreal'] = majufreal.toString();
      request.fields['majukeuangan'] = majukeuangan.toString();
      if (keterangan != null && keterangan.isNotEmpty) {
        request.fields['keterangan'] = keterangan;
      }
      if (info1 != null && info1.isNotEmpty) {
        request.fields['info1'] = info1;
      }
      if (info2 != null && info2.isNotEmpty) {
        request.fields['info2'] = info2;
      }
      GeoPayloadHelper.applyMultipartGeoFields(
        request.fields,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt,
      );

      if (foto1Path != null && foto1Path.isNotEmpty && File(foto1Path).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('foto1', foto1Path));
      }
      if (foto2Path != null && foto2Path.isNotEmpty && File(foto2Path).existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('foto2', foto2Path));
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 413) {
        throw ApiException(
          'Ukuran file terlalu besar (Request Entity Too Large - 413). Batas maksimal upload foto adalah 1 MB.',
          statusCode: 413,
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      if (contentType.contains('text/html') || response.body.trimLeft().startsWith('<')) {
        if (response.statusCode == 401 || response.statusCode == 403 || response.statusCode == 302) {
          _checkUnauthorized(401, 'Sesi Anda telah berakhir. Silakan login ulang.');
        }
        debugPrint('[ApiService] HTML response on PUT $url (HTTP ${response.statusCode})');
        throw ApiException(
          'Server mengembalikan respons tidak valid (HTTP ${response.statusCode}) pada ${url.host}${url.path}.',
          statusCode: response.statusCode,
          isInvalidResponseFormat: true,
        );
      }

      Map<String, dynamic> body;
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } on FormatException {
        final snippet = response.body.length > 180
            ? response.body.substring(0, 180)
            : response.body;
        debugPrint('[ApiService] Non-JSON response on PUT $url (HTTP ${response.statusCode}): $snippet');
        throw ApiException(
          'Format respons server tidak valid (bukan JSON). HTTP ${response.statusCode} pada ${url.host}${url.path}.',
          statusCode: response.statusCode,
          isInvalidResponseFormat: true,
        );
      }

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        return {
          'message': body['message'] ?? 'Lembar kendali berhasil diperbarui',
          'data': body['data'],
        };
      } else {
        final errorMsg = body['message'] ??
            body['errors'] ??
            'Gagal mengedit lembar kendali. HTTP ${response.statusCode}';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      throw ApiException('Gagal terhubung ke server saat memperbarui lembar kendali.', isNetworkError: true);
    } on TimeoutException {
      throw ApiException('Waktu koneksi habis saat memperbarui lembar kendali. Coba lagi.', isNetworkError: true);
    } on http.ClientException {
      throw ApiException('Koneksi jaringan terputus saat memperbarui lembar kendali.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan saat edit kendali: $e');
    }
  }

  /// g.) DELETE progress kendali [/api/v1/kendali/{kendaliid}]
  Future<Map<String, dynamic>> deleteKendali(int kendaliId) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/kendali/$kendaliId');
      final headers = await _getHeaders();

      final response = await _client.delete(url, headers: headers).timeout(const Duration(seconds: 15));
      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if (response.statusCode == 200 && body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        return {
          'message': body['message'] ?? 'Lembar kendali berhasil dihapus',
        };
      } else {
        final errorMsg = body['message'] ?? 'Gagal menghapus lembar kendali.';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      resetClient();
      throw ApiException('Koneksi internet bermasalah saat menghapus lembar kendali.', isNetworkError: true);
    } on TimeoutException {
      resetClient();
      throw ApiException('Waktu koneksi habis saat menghapus lembar kendali.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan saat menghapus lembar kendali: $e');
    }
  }

  /// h.) POST Bi-Directional Sync [/api/v1/sync]
  Future<Map<String, dynamic>> syncBiDirectional({
    String? lastSyncAt,
    required List<Map<String, dynamic>> changes,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final url = Uri.parse('$baseUrl/api/v1/sync');
      final headers = await _getHeaders();

      final payload = {
        'last_sync_at': lastSyncAt,
        'changes': changes,
      };

      final response = await _client
          .post(
            url,
            headers: headers,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 45));

      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      _checkUnauthorized(response.statusCode, body['message']?.toString());

      if (response.statusCode == 200 && body['success'] == true) {
        await _sessionManager.touchOnlineActivity();
        return body['data'] as Map<String, dynamic>;
      } else {
        final errorMsg = body['message'] ?? 'Gagal melakukan sinkronisasi dengan server.';
        throw ApiException(errorMsg.toString(), statusCode: response.statusCode);
      }
    } on SocketException {
      resetClient();
      throw ApiException('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.', isNetworkError: true);
    } on TimeoutException {
      resetClient();
      throw ApiException('Waktu sinkronisasi habis (timeout). Coba lagi nanti.', isNetworkError: true);
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Terjadi kesalahan sistem saat sync: $e');
    }
  }
}
