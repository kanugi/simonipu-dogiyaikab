import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../models/foto_kendali.dart';
import '../models/paket_pekerjaan.dart';
import 'session_manager.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() => _instance;

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final encryptedPath = join(dbPath, 'simonipu_offline_enc.db');
    final legacyPlainPath = join(dbPath, 'simonipu_offline.db');
    final dbPassword = await SessionManager().getOrCreateDbKey();

    final bool encExistsBefore = File(encryptedPath).existsSync();

    final db = await openDatabase(
      encryptedPath,
      password: dbPassword,
      version: 1,
      onCreate: _onCreate,
      onOpen: (db) async {
        final columnsToAdd = [
          'ALTER TABLE paketkendali_local ADD COLUMN nama_paket TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN sync_error TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN status_bisnis TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN info1 TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN info2 TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN foto1_local_path TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN foto2_local_path TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN lat REAL;',
          'ALTER TABLE paketkendali_local ADD COLUMN lon REAL;',
          'ALTER TABLE paketkendali_local ADD COLUMN gps_accuracy REAL;',
          'ALTER TABLE paketkendali_local ADD COLUMN captured_at TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN reject_reason TEXT;',
          'ALTER TABLE paketkendali_local ADD COLUMN can_edit INTEGER DEFAULT 1;',
          'ALTER TABLE paketkendali_local ADD COLUMN can_delete INTEGER DEFAULT 1;',
          'ALTER TABLE paket_local ADD COLUMN realisasi_progres REAL;',
          'ALTER TABLE paket_local ADD COLUMN kemajuan_terakhir REAL;',
          'ALTER TABLE paket_local ADD COLUMN kendali_terbayar REAL;',
          'ALTER TABLE paket_local ADD COLUMN kendali_terbayar_all REAL;',
        ];
        for (final sql in columnsToAdd) {
          try {
            await db.execute(sql);
          } catch (_) {}
        }
        try {
          await _createPaketTable(db);
          for (final sql in columnsToAdd) {
            try {
              await db.execute(sql);
            } catch (_) {}
          }
        } catch (_) {}
      },
    );

    if (!encExistsBefore && File(legacyPlainPath).existsSync()) {
      await _migrateLegacyPlainDatabase(legacyPlainPath, db);
    }

    return db;
  }

  /// Migrasi satu kali data dari database SQLite lama (tanpa enkripsi) ke SQLCipher terenkripsi.
  Future<void> _migrateLegacyPlainDatabase(
    String legacyPath,
    Database targetEncryptedDb,
  ) async {
    Database? legacyDb;
    try {
      legacyDb = await openDatabase(legacyPath, readOnly: true);

      try {
        final paketRows = await legacyDb.query('paket_local');
        if (paketRows.isNotEmpty) {
          final batch = targetEncryptedDb.batch();
          for (final row in paketRows) {
            batch.insert(
              'paket_local',
              row,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
        }
      } catch (_) {}

      try {
        final kendaliRows = await legacyDb.query('paketkendali_local');
        if (kendaliRows.isNotEmpty) {
          final batch = targetEncryptedDb.batch();
          for (final row in kendaliRows) {
            final copy = Map<String, dynamic>.from(row)..remove('local_id');
            batch.insert(
              'paketkendali_local',
              copy,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
        }
      } catch (_) {}

      await legacyDb.close();
      legacyDb = null;

      final legacyFile = File(legacyPath);
      if (legacyFile.existsSync()) {
        await legacyFile.delete();
      }
      debugPrint('[DatabaseHelper] Migrasi database plaintext ke SQLCipher selesai.');
    } catch (e) {
      debugPrint('[DatabaseHelper] Migrasi database lama dilewati: $e');
      if (legacyDb != null) {
        try {
          await legacyDb.close();
        } catch (_) {}
      }
    }
  }

  Future<void> _createPaketTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS paket_local (
        id INTEGER PRIMARY KEY,
        kode_paket TEXT,
        nama_paket TEXT,
        tahun_anggaran TEXT,
        nilai_kontrak REAL,
        rekanan TEXT,
        kegiatan TEXT,
        bidang TEXT,
        tgl_kontrak TEXT,
        batas_kontrak TEXT,
        biaya REAL,
        id_rekanan INTEGER,
        nama_rekanan TEXT,
        long REAL,
        lat REAL,
        lokasi TEXT,
        target_efektif REAL,
        target_fungsi REAL,
        realisasi_fisik REAL,
        realisasi_progres REAL,
        kemajuan_terakhir REAL,
        realisasi_keuangan REAL,
        sisa_keuangan REAL,
        kendali_terbayar REAL,
        kendali_terbayar_all REAL,
        updated_at TEXT
      )
    ''');
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createPaketTable(db);
    await db.execute('''
      CREATE TABLE paketkendali_local (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_uuid TEXT UNIQUE NOT NULL,
        kendaliid INTEGER NULL,
        proyekid INTEGER NOT NULL,
        nama_paket TEXT,
        majufreal REAL NOT NULL,
        majukeuangan REAL NOT NULL,
        keterangan TEXT,
        info1 TEXT,
        info2 TEXT,
        foto1_local_path TEXT,
        foto2_local_path TEXT,
        lat REAL,
        lon REAL,
        gps_accuracy REAL,
        captured_at TEXT,
        sync_status TEXT DEFAULT 'pending_sync',
        sync_error TEXT NULL,
        reject_reason TEXT NULL,
        can_edit INTEGER DEFAULT 1,
        can_delete INTEGER DEFAULT 1,
        status_bisnis TEXT DEFAULT 'pending',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  /// Insert entri lembar kendali baru ke SQLite lokal terenkripsi.
  Future<int> insertKendali(Map<String, dynamic> row) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    row['created_at'] ??= nowIso;
    row['updated_at'] = nowIso;
    return await db.insert(
      'paketkendali_local',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Perbarui draf antrean offline berdasarkan client_uuid.
  Future<int> updateQueueItem({
    required String clientUuid,
    required double majufreal,
    required double majukeuangan,
    required String keterangan,
    String? info1,
    String? info2,
    String? foto1LocalPath,
    String? foto2LocalPath,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
  }) async {
    final db = await database;
    final updates = <String, dynamic>{
      'majufreal': majufreal,
      'majukeuangan': majukeuangan,
      'keterangan': keterangan,
      'sync_status': 'pending_sync',
      'sync_error': null,
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (info1 != null) updates['info1'] = info1;
    if (info2 != null) updates['info2'] = info2;
    if (foto1LocalPath != null && foto1LocalPath.isNotEmpty) {
      updates['foto1_local_path'] = foto1LocalPath;
    }
    if (foto2LocalPath != null) {
      updates['foto2_local_path'] = foto2LocalPath;
    }
    if (lat != null) updates['lat'] = lat;
    if (lon != null) updates['lon'] = lon;
    if (gpsAccuracy != null) updates['gps_accuracy'] = gpsAccuracy;
    if (capturedAt != null) updates['captured_at'] = capturedAt;

    return await db.update(
      'paketkendali_local',
      updates,
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }

  /// Perbarui atau antrekan edit offline untuk entri lembar kendali yang sudah ada di server (kendaliid > 0).
  Future<String> upsertOfflineEditForServerKendali({
    required int kendaliId,
    required int proyekId,
    String? namaPaket,
    String? preferredClientUuid,
    required double majufreal,
    required double majukeuangan,
    required String keterangan,
    required String info1,
    required String info2,
    String? newFoto1LocalPath,
    String? newFoto2LocalPath,
    String? fallbackFoto1Url,
    String? fallbackFoto2Url,
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
    String statusBisnis = 'pending',
    String? rejectReason,
    bool canDelete = false,
  }) async {
    final db = await database;
    final nowIso = DateTime.now().toIso8601String();
    final existing = await db.query(
      'paketkendali_local',
      where: 'kendaliid = ?',
      whereArgs: [kendaliId],
      limit: 1,
    );

    String uuid;
    if (existing.isNotEmpty &&
        (existing.first['client_uuid']?.toString().isNotEmpty ?? false)) {
      uuid = existing.first['client_uuid'].toString();
    } else if (preferredClientUuid != null && preferredClientUuid.isNotEmpty) {
      uuid = preferredClientUuid;
    } else {
      uuid = 'server_$kendaliId';
    }

    final Map<String, dynamic> updates = {
      'kendaliid': kendaliId,
      'proyekid': proyekId,
      if (namaPaket != null && namaPaket.isNotEmpty) 'nama_paket': namaPaket,
      'majufreal': majufreal,
      'majukeuangan': majukeuangan,
      'keterangan': keterangan,
      'info1': info1,
      'info2': info2,
      'sync_status': 'pending_sync',
      'sync_error': null,
      'updated_at': nowIso,
    };

    if (newFoto1LocalPath != null && newFoto1LocalPath.isNotEmpty) {
      updates['foto1_local_path'] = newFoto1LocalPath;
    } else if (existing.isEmpty &&
        fallbackFoto1Url != null &&
        fallbackFoto1Url.isNotEmpty) {
      updates['foto1_local_path'] = fallbackFoto1Url;
    }

    if (newFoto2LocalPath != null && newFoto2LocalPath.isNotEmpty) {
      updates['foto2_local_path'] = newFoto2LocalPath;
    } else if (existing.isEmpty &&
        fallbackFoto2Url != null &&
        fallbackFoto2Url.isNotEmpty) {
      updates['foto2_local_path'] = fallbackFoto2Url;
    }

    if (lat != null) updates['lat'] = lat;
    if (lon != null) updates['lon'] = lon;
    if (gpsAccuracy != null) updates['gps_accuracy'] = gpsAccuracy;
    if (capturedAt != null) updates['captured_at'] = capturedAt;

    if (existing.isNotEmpty) {
      await db.update(
        'paketkendali_local',
        updates,
        where: 'local_id = ?',
        whereArgs: [existing.first['local_id']],
      );
    } else {
      updates['client_uuid'] = uuid;
      updates['status_bisnis'] = statusBisnis;
      updates['reject_reason'] = rejectReason;
      updates['can_edit'] = 1;
      updates['can_delete'] = canDelete ? 1 : 0;
      updates['created_at'] = nowIso;
      await db.insert(
        'paketkendali_local',
        updates,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return uuid;
  }

  /// Tandai antrean edit server (jika ada) sudah sinkron ketika edit online berhasil langsung.
  Future<int> markSyncedByKendaliId(int kendaliId) async {
    if (kendaliId <= 0) return 0;
    final db = await database;
    return await db.update(
      'paketkendali_local',
      {
        'sync_status': 'synced',
        'status_bisnis': 'pending',
        'sync_error': null,
        'reject_reason': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'kendaliid = ? AND sync_status IN (?, ?)',
      whereArgs: [kendaliId, 'pending_sync', 'failed_validation'],
    );
  }

  /// Ambil satu item antrean lokal berdasarkan client_uuid.
  Future<Map<String, dynamic>?> getQueueItemByUuid(String clientUuid) async {
    final db = await database;
    final maps = await db.query(
      'paketkendali_local',
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return maps.first;
  }

  /// Ambil semua entri kendali berdasarkan ID paket (proyekid).
  Future<List<FotoKendali>> getKendaliByPackageId(int proyekid) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'paketkendali_local',
      where: 'proyekid = ?',
      whereArgs: [proyekid],
      orderBy: 'local_id DESC',
    );

    return maps.map((map) => FotoKendali.fromLocalMap(map)).toList();
  }

  /// Ambil semua antrian data yang belum di-sync.
  Future<List<Map<String, dynamic>>> getUnsyncedProgres() async {
    final db = await database;
    return await db.query(
      'paketkendali_local',
      where: 'sync_status = ? OR sync_status = ?',
      whereArgs: ['pending_sync', 'failed_validation'],
      orderBy: 'local_id ASC',
    );
  }

  /// Hitung jumlah antrian yang belum synced.
  Future<int> getUnsyncedCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as total FROM paketkendali_local WHERE sync_status IN ('pending_sync', 'failed_validation')",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Mark item sebagai SYNCED setelah sukses dikirim ke server.
  Future<int> markAsSynced({
    required String clientUuid,
    required int kendaliId,
    required String statusBisnis,
  }) async {
    final db = await database;
    return await db.update(
      'paketkendali_local',
      {
        'kendaliid': kendaliId,
        'sync_status': 'synced',
        'status_bisnis': statusBisnis,
        'sync_error': null,
        if (statusBisnis == 'pending') 'reject_reason': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }

  /// Mark item sebagai FAILED_VALIDATION bila ditolak server.
  Future<int> markAsFailed({
    required String clientUuid,
    required String errorMsg,
  }) async {
    final db = await database;
    return await db.update(
      'paketkendali_local',
      {
        'sync_status': 'failed_validation',
        'sync_error': errorMsg,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }

  /// Upsert data dari server (PULL sync) dengan proteksi anti-benturan constraint.
  Future<void> upsertFromServer(Map<String, dynamic> item) async {
    try {
      final db = await database;
      final String clientUuid = item['client_uuid']?.toString() ?? '';
      final int kendaliId =
          item['kendaliid'] is num ? (item['kendaliid'] as num).toInt() : 0;
      final int proyekId =
          item['proyekid'] is num ? (item['proyekid'] as num).toInt() : 0;

      List<Map<String, dynamic>> existing = [];
      if (clientUuid.isNotEmpty && kendaliId > 0) {
        existing = await db.query(
          'paketkendali_local',
          where: 'client_uuid = ? OR (kendaliid = ? AND kendaliid > 0)',
          whereArgs: [clientUuid, kendaliId],
          limit: 1,
        );
      } else if (clientUuid.isNotEmpty) {
        existing = await db.query(
          'paketkendali_local',
          where: 'client_uuid = ?',
          whereArgs: [clientUuid],
          limit: 1,
        );
      } else if (kendaliId > 0) {
        existing = await db.query(
          'paketkendali_local',
          where: 'kendaliid = ?',
          whereArgs: [kendaliId],
          limit: 1,
        );
      }

      String finalUuid = clientUuid;
      if (finalUuid.isEmpty) {
        if (existing.isNotEmpty &&
            (existing.first['client_uuid']?.toString().isNotEmpty ?? false)) {
          finalUuid = existing.first['client_uuid'].toString();
        } else {
          finalUuid = 'server_$kendaliId';
        }
      }

      final Map<String, dynamic> row = {
        'client_uuid': finalUuid,
        'kendaliid': kendaliId,
        'proyekid': proyekId,
        'majufreal': (item['majufreal'] is num)
            ? (item['majufreal'] as num).toDouble()
            : 0.0,
        'majukeuangan': (item['majukeuangan'] is num)
            ? (item['majukeuangan'] as num).toDouble()
            : 0.0,
        'keterangan': item['keterangan']?.toString() ?? '',
        'info1': item['info1']?.toString() ?? '',
        'info2': item['info2']?.toString() ?? '',
        'foto1_local_path': item['gambar1']?.toString() ?? '',
        'foto2_local_path': item['gambar2']?.toString() ?? '',
        'lat': item['lat'],
        'lon': item['lon'],
        'gps_accuracy': item['gps_accuracy'],
        'captured_at': item['captured_at'],
        'sync_status': 'synced',
        'status_bisnis': item['status']?.toString() ?? 'pending',
        'reject_reason': item['reject_reason']?.toString(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (existing.isNotEmpty) {
        final existingSyncStatus = existing.first['sync_status']?.toString();
        if (existingSyncStatus == 'pending_sync' ||
            existingSyncStatus == 'failed_validation') {
          return;
        }
        await db.update(
          'paketkendali_local',
          row,
          where: 'local_id = ?',
          whereArgs: [existing.first['local_id']],
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } else {
        row['created_at'] = DateTime.now().toIso8601String();
        await db.insert(
          'paketkendali_local',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    } catch (e) {
      debugPrint('[DatabaseHelper] Warning: upsertFromServer error (safe ignored): $e');
    }
  }

  /// Simpan cache riwayat kendali dari server ke SQLite lokal tanpa menimpa draf offline.
  Future<void> cacheServerKendaliList(
    int proyekId,
    List<FotoKendali> items,
  ) async {
    if (items.isEmpty) return;
    final db = await database;
    for (final item in items) {
      if (item.kendaliId <= 0) continue;
      final existing = await db.query(
        'paketkendali_local',
        where: 'kendaliid = ?',
        whereArgs: [item.kendaliId],
        limit: 1,
      );

      final uuid = item.clientUuid.isNotEmpty
          ? item.clientUuid
          : (existing.isNotEmpty
              ? existing.first['client_uuid']?.toString() ?? 'server_${item.kendaliId}'
              : 'server_${item.kendaliId}');

      final row = {
        'client_uuid': uuid,
        'kendaliid': item.kendaliId,
        'proyekid': proyekId,
        'majufreal': item.majufreal,
        'majukeuangan': item.majukeuangan,
        'keterangan': item.keterangan,
        'info1': item.info1,
        'info2': item.info2,
        'foto1_local_path': item.foto1Url,
        'foto2_local_path': item.foto2Url,
        'lat': item.lat,
        'lon': item.lon,
        'gps_accuracy': item.gpsAccuracy,
        'captured_at': item.capturedAt,
        'sync_status': 'synced',
        'status_bisnis': item.status,
        'reject_reason': item.rejectReason,
        'can_edit': item.canEdit ? 1 : 0,
        'can_delete': item.canDelete ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (existing.isNotEmpty) {
        final existingSyncStatus = existing.first['sync_status']?.toString();
        if (existingSyncStatus == 'pending_sync' ||
            existingSyncStatus == 'failed_validation') {
          continue;
        }
        await db.update(
          'paketkendali_local',
          row,
          where: 'local_id = ?',
          whereArgs: [existing.first['local_id']],
        );
      } else {
        row['created_at'] = DateTime.now().toIso8601String();
        await db.insert(
          'paketkendali_local',
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
  }

  /// Hapus satu antrean berdasarkan client_uuid.
  Future<int> deleteQueueItem(String clientUuid) async {
    final db = await database;
    return await db.delete(
      'paketkendali_local',
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }

  /// Hapus data berdasarkan kendaliid (soft delete sync).
  Future<int> deleteByKendaliId(int kendaliid) async {
    final db = await database;
    return await db.delete(
      'paketkendali_local',
      where: 'kendaliid = ?',
      whereArgs: [kendaliid],
    );
  }

  /// Ambil HANYA item pending_sync untuk auto-sync batch PUSH.
  Future<List<Map<String, dynamic>>> getPendingSyncOnlyProgres() async {
    final db = await database;
    return await db.query(
      'paketkendali_local',
      where: 'sync_status = ?',
      whereArgs: ['pending_sync'],
      orderBy: 'local_id ASC',
    );
  }

  // ── Paket Pekerjaan Local Caching (Offline Cache) ──────────────────────────

  /// Simpan / perbarui seluruh daftar paket pekerjaan ke SQLite lokal (replace full snapshot bila diminta).
  Future<void> upsertPaketList(
    List<PaketPekerjaan> paketList, {
    bool replaceAll = false,
  }) async {
    final db = await database;
    final Map<int, Map<String, dynamic>> existingById = {};
    final existingRows = await db.query('paket_local');
    for (final row in existingRows) {
      final id = (row['id'] as num?)?.toInt();
      if (id != null) {
        existingById[id] = row;
      }
    }

    final batch = db.batch();

    if (replaceAll) {
      batch.delete('paket_local');
    }

    for (final p in paketList) {
      final map = p.toJson();
      final prev = existingById[p.id];
      if (prev != null) {
        // Pertahankan field khusus endpoint detail agar daftar tidak menghapus info detail luring.
        map['tgl_kontrak'] ??= prev['tgl_kontrak'];
        map['batas_kontrak'] ??= prev['batas_kontrak'];
        map['biaya'] ??= prev['biaya'];
        map['id_rekanan'] ??= prev['id_rekanan'];
        map['nama_rekanan'] ??= prev['nama_rekanan'];
        map['lat'] ??= prev['lat'];
        map['long'] ??= prev['long'];
        map['target_efektif'] ??= prev['target_efektif'];
        map['target_fungsi'] ??= prev['target_fungsi'];
        if ((map['lokasi'] == null ||
                map['lokasi'] == '' ||
                map['lokasi'] == 'Kab. Dogiyai') &&
            prev['lokasi'] != null &&
            prev['lokasi'].toString().isNotEmpty) {
          map['lokasi'] = prev['lokasi'];
        }
      }
      map['updated_at'] = DateTime.now().toIso8601String();
      batch.insert(
        'paket_local',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    await batch.commit(noResult: true);
  }

  /// Simpan / perbarui satu detail paket ke SQLite lokal.
  Future<void> upsertPaket(PaketPekerjaan paket) async {
    final db = await database;
    final map = paket.toJson();
    map['updated_at'] = DateTime.now().toIso8601String();
    await db.insert(
      'paket_local',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Ambil seluruh daftar paket tersimpan dari cache SQLite lokal.
  Future<List<PaketPekerjaan>> getAllPaketLocal() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'paket_local',
      orderBy: 'id DESC',
    );
    return maps.map((m) => PaketPekerjaan.fromJson(m)).toList();
  }

  /// Hitung jumlah paket tersimpan di cache SQLite lokal.
  Future<int> getPaketCountLocal() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as total FROM paket_local');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Ambil satu detail paket dari cache SQLite lokal.
  Future<PaketPekerjaan?> getPaketDetailLocal(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'paket_local',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return PaketPekerjaan.fromJson(maps.first);
  }
}
