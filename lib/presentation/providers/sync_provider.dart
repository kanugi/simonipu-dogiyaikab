import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/geo_payload_helper.dart';
import '../../core/utils/image_storage_helper.dart';
import '../../data/datasources/api_service.dart';
import '../../data/datasources/database_helper.dart';
import '../../data/datasources/session_manager.dart';

class SyncProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final ApiService _apiService = ApiService();
  final SessionManager _sessionManager = SessionManager();

  static const String _autoSyncPrefKey = 'auto_sync_enabled';

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isSyncing = false;
  bool _isOnline = true;
  bool _autoSyncEnabled = true;
  int _unsyncedCount = 0;
  List<Map<String, dynamic>> _unsyncedItems = [];
  String? _lastErrorMessage;
  String? _lastSyncTime;

  /// Callback opsional ketika auto-sync berhasil agar daftar paket dapat diperbarui otomatis.
  VoidCallback? onAutoSyncSuccess;

  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;
  bool get autoSyncEnabled => _autoSyncEnabled;
  int get queueCount => _unsyncedCount;
  List<Map<String, dynamic>> get unsyncedItems => _unsyncedItems;
  String? get lastErrorMessage => _lastErrorMessage;
  String? get lastSyncTime => _lastSyncTime;

  /// Menjumlahkan nominal `majukeuangan` pada antrean lokal berstatus `pending_sync`
  /// untuk paket tertentu (draf baru yang belum diunggah ke server).
  static double sumPendingOfflineKeuangan(
    Iterable<Map<String, dynamic>> items,
    int proyekId, {
    String? excludeClientUuid,
  }) {
    double total = 0.0;
    for (final row in items) {
      final int rowProyekId =
          row['proyekid'] is num ? (row['proyekid'] as num).toInt() : 0;
      if (rowProyekId != proyekId) continue;

      final String syncStatus = row['sync_status']?.toString() ?? '';
      if (syncStatus != 'pending_sync') continue;

      final int kendaliId =
          row['kendaliid'] is num ? (row['kendaliid'] as num).toInt() : 0;
      if (kendaliId > 0) continue;

      final String uuid = row['client_uuid']?.toString() ?? '';
      if (excludeClientUuid != null &&
          excludeClientUuid.isNotEmpty &&
          uuid == excludeClientUuid) {
        continue;
      }

      final double nominal = (row['majukeuangan'] is num)
          ? (row['majukeuangan'] as num).toDouble()
          : (double.tryParse(row['majukeuangan']?.toString() ?? '') ?? 0.0);
      if (nominal > 0) {
        total += nominal;
      }
    }
    return total;
  }

  /// Total tagihan antrean offline lokal yang siap disinkronkan untuk [proyekId].
  double pendingOfflineKeuanganForPaket(
    int proyekId, {
    String? excludeClientUuid,
  }) {
    return sumPendingOfflineKeuangan(
      _unsyncedItems,
      proyekId,
      excludeClientUuid: excludeClientUuid,
    );
  }

  SyncProvider() {
    loadSyncQueue();
    _initConnectivityMonitor();
  }

  void _initConnectivityMonitor() {
    try {
      final connectivity = Connectivity();
      connectivity.checkConnectivity().then((results) {
        _isOnline = _hasActiveConnection(results);
        notifyListeners();
      }).catchError((_) {});

      _connectivitySub = connectivity.onConnectivityChanged.listen((results) {
        final nowOnline = _hasActiveConnection(results);
        final wasOffline = !_isOnline;
        _isOnline = nowOnline;
        notifyListeners();

        if (nowOnline && (wasOffline || _unsyncedCount > 0)) {
          _triggerAutoSyncIfNeeded();
        }
      });
    } catch (e) {
      debugPrint('[SyncProvider] Connectivity monitor tidak tersedia: $e');
    }
  }

  bool _hasActiveConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    if (_autoSyncEnabled == enabled) return;
    _autoSyncEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_autoSyncPrefKey, enabled);
    } catch (_) {}

    if (enabled && _isOnline && _unsyncedCount > 0) {
      await _triggerAutoSyncIfNeeded();
    }
  }

  Future<void> _triggerAutoSyncIfNeeded() async {
    if (!_autoSyncEnabled || _isSyncing) return;
    try {
      final loggedIn = await _sessionManager.isLoggedIn();
      if (!loggedIn) return;
      final user = await _sessionManager.getUser();
      if (user != null && !user.canWrite) return;

      final pendingRows = await _dbHelper.getPendingSyncOnlyProgres();
      if (pendingRows.isEmpty) return;

      debugPrint('[SyncProvider] Koneksi internet terdeteksi, menjalankan auto-sync (${pendingRows.length} item)...');
      final ok = await performBiDirectionalSync();
      if (ok) {
        onAutoSyncSuccess?.call();
      }
    } catch (e) {
      debugPrint('[SyncProvider] Auto-sync dilewati: $e');
    }
  }

  /// Dipanggil saat aplikasi kembali aktif (foreground) untuk mengecek sinkronisasi otomatis.
  Future<void> checkAutoSyncOnResume() async {
    try {
      final results = await Connectivity().checkConnectivity();
      _isOnline = _hasActiveConnection(results);
      if (_isOnline) {
        await _triggerAutoSyncIfNeeded();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  /// Memuat status antrian sync dari SQLite lokal terenkripsi.
  Future<void> loadSyncQueue() async {
    try {
      _unsyncedItems = await _dbHelper.getUnsyncedProgres();
      _unsyncedCount = _unsyncedItems.length;
      final prefs = await SharedPreferences.getInstance();
      _lastSyncTime = prefs.getString('last_sync_at');
      _autoSyncEnabled = prefs.getBool(_autoSyncPrefKey) ?? true;
      notifyListeners();
    } catch (e) {
      debugPrint('[SyncProvider] loadSyncQueue error: $e');
    }
  }

  /// Menyimpan entri lembar kendali baru secara OFFLINE (Local-First).
  Future<String> saveKendaliOffline({
    required int proyekid,
    String? namaPaket,
    required double majufreal,
    required double majukeuangan,
    required String keterangan,
    required String info1,
    required String info2,
    String? foto1Path,
    String? foto2Path,
    String? clientUuid,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    DateTime? capturedAt,
  }) async {
    final uuid =
        (clientUuid != null && clientUuid.isNotEmpty) ? clientUuid : const Uuid().v4();

    final savedFoto1 = foto1Path != null && foto1Path.isNotEmpty
        ? await ImageStorageHelper.saveImageToAppStorage(foto1Path, prefix: 'k1_$proyekid')
        : '';
    final savedFoto2 = foto2Path != null && foto2Path.isNotEmpty
        ? await ImageStorageHelper.saveImageToAppStorage(foto2Path, prefix: 'k2_$proyekid')
        : '';

    await _dbHelper.insertKendali({
      'client_uuid': uuid,
      'kendaliid': null,
      'proyekid': proyekid,
      'nama_paket': namaPaket ?? 'Paket #$proyekid',
      'majufreal': majufreal,
      'majukeuangan': majukeuangan,
      'keterangan': keterangan,
      'info1': info1,
      'info2': info2,
      'foto1_local_path': savedFoto1,
      'foto2_local_path': savedFoto2,
      'lat': lat,
      'lon': lon,
      'gps_accuracy': gpsAccuracy,
      'captured_at': (capturedAt ?? DateTime.now()).toIso8601String(),
      'sync_status': 'pending_sync',
      'status_bisnis': 'pending',
    });

    await loadSyncQueue();
    return uuid;
  }

  /// Memperbarui draf kendali offline yang belum disinkronkan.
  Future<bool> updateKendaliOffline({
    required String clientUuid,
    required int proyekid,
    required double majufreal,
    required double majukeuangan,
    required String keterangan,
    required String info1,
    required String info2,
    String? newFoto1Path,
    String? newFoto2Path,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    DateTime? capturedAt,
  }) async {
    try {
      String? savedFoto1;
      if (newFoto1Path != null && newFoto1Path.isNotEmpty) {
        savedFoto1 = await ImageStorageHelper.saveImageToAppStorage(
          newFoto1Path,
          prefix: 'k1_$proyekid',
        );
      }

      String? savedFoto2;
      if (newFoto2Path != null && newFoto2Path.isNotEmpty) {
        savedFoto2 = await ImageStorageHelper.saveImageToAppStorage(
          newFoto2Path,
          prefix: 'k2_$proyekid',
        );
      }

      await _dbHelper.updateQueueItem(
        clientUuid: clientUuid,
        majufreal: majufreal,
        majukeuangan: majukeuangan,
        keterangan: keterangan,
        info1: info1,
        info2: info2,
        foto1LocalPath: savedFoto1,
        foto2LocalPath: savedFoto2,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt?.toIso8601String(),
      );

      await loadSyncQueue();
      return true;
    } catch (e) {
      debugPrint('Error updateKendaliOffline ($clientUuid): $e');
      return false;
    }
  }

  /// Menyimpan perubahan edit untuk entri server (kendaliid > 0) ke antrean offline lokal.
  Future<String?> saveEditKendaliOffline({
    required int kendaliId,
    required int proyekid,
    String? namaPaket,
    String? preferredClientUuid,
    required double majufreal,
    required double majukeuangan,
    required String keterangan,
    required String info1,
    required String info2,
    String? newFoto1Path,
    String? newFoto2Path,
    String? fallbackFoto1Url,
    String? fallbackFoto2Url,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    DateTime? capturedAt,
    String statusBisnis = 'pending',
    String? rejectReason,
    bool canDelete = false,
  }) async {
    try {
      String? savedFoto1;
      if (newFoto1Path != null && newFoto1Path.isNotEmpty) {
        savedFoto1 = await ImageStorageHelper.saveImageToAppStorage(
          newFoto1Path,
          prefix: 'k1_$proyekid',
        );
      }

      String? savedFoto2;
      if (newFoto2Path != null && newFoto2Path.isNotEmpty) {
        savedFoto2 = await ImageStorageHelper.saveImageToAppStorage(
          newFoto2Path,
          prefix: 'k2_$proyekid',
        );
      }

      final uuid = await _dbHelper.upsertOfflineEditForServerKendali(
        kendaliId: kendaliId,
        proyekId: proyekid,
        namaPaket: namaPaket,
        preferredClientUuid: preferredClientUuid,
        majufreal: majufreal,
        majukeuangan: majukeuangan,
        keterangan: keterangan,
        info1: info1,
        info2: info2,
        newFoto1LocalPath: savedFoto1,
        newFoto2LocalPath: savedFoto2,
        fallbackFoto1Url: fallbackFoto1Url,
        fallbackFoto2Url: fallbackFoto2Url,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt?.toIso8601String(),
        statusBisnis: statusBisnis,
        rejectReason: rejectReason,
        canDelete: canDelete,
      );

      await loadSyncQueue();
      return uuid;
    } catch (e) {
      debugPrint('Error saveEditKendaliOffline ($kendaliId): $e');
      return null;
    }
  }

  /// Menandai antrean edit server (jika ada) sudah sinkron setelah edit online berhasil langsung.
  Future<void> markServerEditSyncedIfQueued(int kendaliId) async {
    if (kendaliId <= 0) return;
    try {
      final changed = await _dbHelper.markSyncedByKendaliId(kendaliId);
      if (changed > 0) {
        await loadSyncQueue();
      }
    } catch (e) {
      debugPrint('Error markServerEditSyncedIfQueued ($kendaliId): $e');
    }
  }

  String? _localFilePathOrNull(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return null;
    return File(path).existsSync() ? path : null;
  }

  Future<bool> _syncServerEditRow(Map<String, dynamic> row) async {
    final String clientUuid = row['client_uuid']?.toString() ?? '';
    final int kendaliId =
        row['kendaliid'] is num ? (row['kendaliid'] as num).toInt() : 0;
    final double majufreal =
        row['majufreal'] is num ? (row['majufreal'] as num).toDouble() : 0.0;
    final double majukeuangan = row['majukeuangan'] is num
        ? (row['majukeuangan'] as num).toDouble()
        : 0.0;
    final String keterangan = row['keterangan']?.toString() ?? '';
    final String info1 = row['info1']?.toString() ?? '';
    final String info2 = row['info2']?.toString() ?? '';
    final String? foto1Path =
        _localFilePathOrNull(row['foto1_local_path']?.toString());
    final String? foto2Path =
        _localFilePathOrNull(row['foto2_local_path']?.toString());

    final double? rawLat =
        row['lat'] is num ? (row['lat'] as num).toDouble() : null;
    final double? rawLon =
        row['lon'] is num ? (row['lon'] as num).toDouble() : null;
    final double? rawAcc = row['gps_accuracy'] is num
        ? (row['gps_accuracy'] as num).toDouble()
        : null;
    final bool hasValidGps = GeoPayloadHelper.hasValidCoordinates(rawLat, rawLon);
    final String? capturedAt = hasValidGps
        ? DateFormatter.normalizeCapturedAt(row['captured_at']?.toString())
        : null;

    try {
      await _apiService.putEditKendali(
        kendaliId: kendaliId,
        majufreal: majufreal,
        majukeuangan: majukeuangan,
        keterangan: keterangan,
        foto1Path: foto1Path,
        foto2Path: foto2Path,
        info1: info1.isNotEmpty ? info1 : null,
        info2: info2.isNotEmpty ? info2 : null,
        lat: hasValidGps ? rawLat : null,
        lon: hasValidGps ? rawLon : null,
        gpsAccuracy: hasValidGps ? rawAcc : null,
        capturedAt: capturedAt,
      );

      await _dbHelper.markAsSynced(
        clientUuid: clientUuid,
        kendaliId: kendaliId,
        statusBisnis: 'pending',
      );
      return true;
    } on ApiException catch (e) {
      if (!e.isValidationRejection) rethrow;
      await _dbHelper.markAsFailed(
        clientUuid: clientUuid,
        errorMsg: e.message,
      );
      _lastErrorMessage = e.message;
      return false;
    }
  }

  /// Menyusun payload `INSERT` untuk `/api/v1/sync` termasuk field geotagging (`lat`, `lon`, `gps_accuracy`, `captured_at`).
  @visibleForTesting
  static Map<String, dynamic> buildInsertChangePayload(
    Map<String, dynamic> row, {
    required String? foto1Base64,
    required String? foto2Base64,
  }) {
    final geoFields = GeoPayloadHelper.buildJsonGeoFields(
      lat: GeoPayloadHelper.parseNullableDouble(row['lat']),
      lon: GeoPayloadHelper.parseNullableDouble(row['lon']),
      gpsAccuracy: GeoPayloadHelper.parseNullableDouble(row['gps_accuracy']),
      capturedAt: row['captured_at']?.toString(),
    );

    return {
      'action': 'INSERT',
      'client_uuid': row['client_uuid'],
      'proyekid': row['proyekid'],
      'majufreal': row['majufreal'],
      'majukeuangan': row['majukeuangan'],
      'keterangan': row['keterangan'],
      'info1': row['info1'],
      'info2': row['info2'],
      'foto1_base64': foto1Base64,
      'foto2_base64': foto2Base64,
      ...geoFields,
    };
  }

  Future<Map<String, dynamic>> _buildInsertChange(
    Map<String, dynamic> row,
  ) async {
    final f1Local = row['foto1_local_path']?.toString() ?? '';
    final f2Local = row['foto2_local_path']?.toString() ?? '';

    final f1Base64 = await ImageStorageHelper.fileToDataUriBase64(f1Local);
    final f2Base64 = await ImageStorageHelper.fileToDataUriBase64(f2Local);

    return buildInsertChangePayload(
      row,
      foto1Base64: f1Base64,
      foto2Base64: f2Base64,
    );
  }

  /// Hapus satu antrean draf offline.
  Future<bool> deleteQueueItem(String clientUuid) async {
    try {
      await _dbHelper.deleteQueueItem(clientUuid);
      await loadSyncQueue();
      return true;
    } catch (e) {
      debugPrint('Error deleteQueueItem: $e');
      return false;
    }
  }

  /// Retry pengiriman satu item antrean spesifik.
  Future<bool> retrySingleItem(String clientUuid) async {
    if (_isSyncing) return false;

    _isSyncing = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final user = await _sessionManager.getUser();
      if (user != null && !user.canWrite) {
        _lastErrorMessage =
            'Role Anda tidak memiliki akses sinkronisasi lembar kendali.';
        _isSyncing = false;
        notifyListeners();
        return false;
      }

      final rows =
          _unsyncedItems.where((r) => r['client_uuid'] == clientUuid).toList();
      if (rows.isEmpty) {
        _isSyncing = false;
        notifyListeners();
        return false;
      }

      final row = rows.first;
      final int kendaliId =
          row['kendaliid'] is num ? (row['kendaliid'] as num).toInt() : 0;

      if (kendaliId > 0) {
        final ok = await _syncServerEditRow(row);
        await loadSyncQueue();
        _isSyncing = false;
        notifyListeners();
        return ok;
      }

      final change = await _buildInsertChange(row);

      final prefs = await SharedPreferences.getInstance();
      final String? lastSyncAt = prefs.getString('last_sync_at');

      final syncData = await _apiService.syncBiDirectional(
        lastSyncAt: lastSyncAt,
        changes: [change],
      );

      await _processSyncResults(syncData['sync_results'] ?? []);
      await _processServerChanges(syncData['server_changes'] ?? {});

      final String? serverTime = syncData['server_time']?.toString();
      if (serverTime != null && serverTime.isNotEmpty) {
        await prefs.setString('last_sync_at', serverTime);
        _lastSyncTime = serverTime;
      }

      await loadSyncQueue();
      _isSyncing = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      debugPrint('Error retrySingleItem ($clientUuid): $e');
      _lastErrorMessage = e.message;
      _isSyncing = false;
      await loadSyncQueue();
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('Error retrySingleItem ($clientUuid): $e');
      _lastErrorMessage = e.toString();
      _isSyncing = false;
      await loadSyncQueue();
      notifyListeners();
      return false;
    }
  }

  /// Eksekusi Sinkronisasi 2-Arah (PUSH & PULL) ke Backend.
  Future<bool> performBiDirectionalSync() async {
    if (_isSyncing) return false;

    _isSyncing = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final user = await _sessionManager.getUser();
      if (user != null && !user.canWrite) {
        _lastErrorMessage =
            'Role Anda tidak memiliki akses sinkronisasi lembar kendali.';
        _isSyncing = false;
        notifyListeners();
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      final String? lastSyncAt = prefs.getString('last_sync_at');

      final pendingRows = await _dbHelper.getPendingSyncOnlyProgres();
      final List<Map<String, dynamic>> editRows = [];
      final List<Map<String, dynamic>> insertRows = [];
      for (final row in pendingRows) {
        final int kendaliId =
            row['kendaliid'] is num ? (row['kendaliid'] as num).toInt() : 0;
        if (kendaliId > 0) {
          editRows.add(row);
        } else {
          insertRows.add(row);
        }
      }

      bool hadValidationFailure = false;
      for (final row in editRows) {
        final ok = await _syncServerEditRow(row);
        if (!ok) {
          hadValidationFailure = true;
        }
      }

      final List<Map<String, dynamic>> changes = [];
      for (final row in insertRows) {
        changes.add(await _buildInsertChange(row));
      }

      const int batchSize = 10;
      if (changes.isNotEmpty) {
        for (int i = 0; i < changes.length; i += batchSize) {
          final end =
              (i + batchSize < changes.length) ? i + batchSize : changes.length;
          final batch = changes.sublist(i, end);

          final syncData = await _apiService.syncBiDirectional(
            lastSyncAt: lastSyncAt,
            changes: batch,
          );

          await _processSyncResults(syncData['sync_results'] ?? []);
          await _processServerChanges(syncData['server_changes'] ?? {});

          final String? serverTime = syncData['server_time']?.toString();
          if (serverTime != null && serverTime.isNotEmpty) {
            await prefs.setString('last_sync_at', serverTime);
            _lastSyncTime = serverTime;
          }
        }
      } else if (editRows.isEmpty) {
        final syncData = await _apiService.syncBiDirectional(
          lastSyncAt: lastSyncAt,
          changes: [],
        );
        await _processServerChanges(syncData['server_changes'] ?? {});
        final String? serverTime = syncData['server_time']?.toString();
        if (serverTime != null && serverTime.isNotEmpty) {
          await prefs.setString('last_sync_at', serverTime);
          _lastSyncTime = serverTime;
        }
      }

      await loadSyncQueue();
      _isSyncing = false;
      notifyListeners();
      return !hadValidationFailure;
    } on ApiException catch (e) {
      debugPrint('SyncProvider error: $e');
      _lastErrorMessage = e.message;
      _isSyncing = false;
      await loadSyncQueue();
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('SyncProvider error: $e');
      final errStr = e.toString();
      if (errStr.contains('DatabaseException') ||
          errStr.contains('SqliteException')) {
        _lastErrorMessage =
            'Data terkirim ke server, namun gagal memperbarui basis data lokal gawai. Silakan muat ulang Beranda.';
      } else {
        _lastErrorMessage = errStr;
      }
      _isSyncing = false;
      await loadSyncQueue();
      notifyListeners();
      return false;
    }
  }

  Future<void> _processSyncResults(List syncResults) async {
    for (final res in syncResults) {
      try {
        final String clientUuid = res['client_uuid']?.toString() ?? '';
        final String statusSync = res['status_sync']?.toString() ?? '';
        final int kendaliId =
            res['kendaliid'] is num ? (res['kendaliid'] as num).toInt() : 0;
        final String statusBisnis =
            res['status_bisnis']?.toString() ?? 'pending';

        if (statusSync == 'SUCCESS' || statusSync == 'SKIPPED_DUPLICATE') {
          await _dbHelper.markAsSynced(
            clientUuid: clientUuid,
            kendaliId: kendaliId,
            statusBisnis: statusBisnis,
          );
        } else if (statusSync == 'FAILED_VALIDATION') {
          final String errorMsg =
              res['error']?.toString() ?? 'Gagal validasi server';
          await _dbHelper.markAsFailed(
            clientUuid: clientUuid,
            errorMsg: errorMsg,
          );
        }
      } catch (e) {
        debugPrint('[SyncProvider] Error processing sync result item: $e');
      }
    }
  }

  Future<void> _processServerChanges(Map<String, dynamic> serverChanges) async {
    final List updatedItems = serverChanges['updated'] ?? [];
    for (final item in updatedItems) {
      if (item is Map<String, dynamic>) {
        try {
          await _dbHelper.upsertFromServer(item);
        } catch (e) {
          debugPrint('[SyncProvider] Error upsertFromServer item: $e');
        }
      }
    }

    final List deletedIds = serverChanges['deleted_ids'] ?? [];
    for (final id in deletedIds) {
      if (id is num) {
        try {
          await _dbHelper.deleteByKendaliId(id.toInt());
        } catch (e) {
          debugPrint('[SyncProvider] Error deleteByKendaliId: $e');
        }
      }
    }
  }

  /// Alias untuk compatibility UI lama.
  Future<int> simulateSyncData() async {
    final success = await performBiDirectionalSync();
    return success ? 1 : 0;
  }
}
