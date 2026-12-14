import 'package:flutter/material.dart';
import '../../data/datasources/api_service.dart';
import '../../data/datasources/database_helper.dart';
import '../../data/models/foto_kendali.dart';
import '../../data/models/paket_pekerjaan.dart';
import '../../data/repositories/simoni_repository.dart';

class PaketProvider extends ChangeNotifier {
  final SimoniRepository _repository = SimoniRepository();

  List<PaketPekerjaan> _allPackages = [];
  List<PaketPekerjaan> _filteredAllPackages = [];
  List<PaketPekerjaan> _filteredPackages = [];
  final Map<int, List<FotoKendali>> _photoHistoryMap = {};

  bool _isLoading = false;
  bool _isPreparingOffline = false;
  bool _isFromOfflineCache = false;
  String _searchQuery = '';
  String _selectedCategory = 'Semua';
  String _selectedYear = 'Semua';
  String? _errorMessage;
  bool _lastErrorIsNetwork = false;
  int _totalPackages = 0;
  int _cachedOfflineCount = 0;
  int _offlinePreparedCount = 0;
  int _limit = 10;
  final List<int> _limitOptions = [5, 10, 20, 50, 100, -1];

  List<PaketPekerjaan> get packages => _filteredPackages;
  int get filteredTotalCount => _filteredAllPackages.length;
  bool get isLoading => _isLoading;
  bool get isPreparingOffline => _isPreparingOffline;
  bool get isFromOfflineCache => _isFromOfflineCache;
  String get selectedCategory => _selectedCategory;
  String get selectedYear => _selectedYear;
  List<String> get availableYears => extractAvailableYears(_allPackages);
  String get searchQuery => _searchQuery;
  String? get errorMessage => _errorMessage;
  bool get lastErrorIsNetwork => _lastErrorIsNetwork;
  int get limit => _limit;
  List<int> get limitOptions => _limitOptions;
  int get cachedOfflineCount => _cachedOfflineCount;
  int get offlinePreparedCount => _offlinePreparedCount;

  // Summary Metrics
  int get totalPackages =>
      _totalPackages > 0 ? _totalPackages : _allPackages.length;

  double get averageProgress {
    if (_allPackages.isEmpty) return 0.0;
    final total = _allPackages.fold<double>(
      0.0,
      (sum, item) => sum + item.progresFisikSaatIni,
    );
    return total / _allPackages.length;
  }

  void clearPackages() {
    _allPackages = [];
    _filteredAllPackages = [];
    _filteredPackages = [];
    _totalPackages = 0;
    _cachedOfflineCount = 0;
    _offlinePreparedCount = 0;
    _isFromOfflineCache = false;
    _selectedYear = 'Semua';
    _errorMessage = null;
    _photoHistoryMap.clear();
    notifyListeners();
  }

  Future<void> setLimit(int newLimit) async {
    if (_limit == newLimit) return;
    _limit = newLimit;
    _applyFilter();
    notifyListeners();
  }

  /// Memuat seluruh paket yang menjadi kewenangan akun secara otomatis (paginasi lengkap)
  /// lalu menyimpannya ke SQLite terenkripsi untuk kesiapan mode luring.
  Future<void> loadPackages({String? search, String? tahun, int? limit}) async {
    _isLoading = true;
    _errorMessage = null;
    if (limit != null) {
      _limit = limit;
    }
    notifyListeners();

    try {
      final isLoggedIn = await _repository.isLoggedIn();
      if (!isLoggedIn) {
        _allPackages = [];
        _filteredAllPackages = [];
        _filteredPackages = [];
        _totalPackages = 0;
        _cachedOfflineCount = 0;
        _isLoading = false;
        notifyListeners();
        return;
      }

      final activeSearch = search ?? (_searchQuery.isNotEmpty ? _searchQuery : null);
      final bool isFullSyncSnapshot =
          (activeSearch == null || activeSearch.isEmpty) &&
          (tahun == null || tahun.isEmpty);

      if (isFullSyncSnapshot) {
        final List<PaketPekerjaan> allFetched = [];
        int page = 1;
        int totalFromServer = 0;
        const int fetchPageSize = 100;
        const int maxPages = 50;

        while (page <= maxPages) {
          final res = await _repository.getAllPaket(
            page: page,
            limit: fetchPageSize,
          );
          final pageItems = res['paket'] as List<PaketPekerjaan>;
          totalFromServer = (res['total'] as num?)?.toInt() ?? pageItems.length;

          allFetched.addAll(pageItems);

          if (pageItems.length < fetchPageSize ||
              allFetched.length >= totalFromServer) {
            break;
          }
          page++;
        }

        _allPackages = allFetched;
        _totalPackages =
            totalFromServer > 0 ? totalFromServer : _allPackages.length;
        _isFromOfflineCache = false;
        _applyFilter();

        await DatabaseHelper().upsertPaketList(_allPackages, replaceAll: true);
        _cachedOfflineCount = _allPackages.length;
      } else {
        final res = await _repository.getAllPaket(
          search: activeSearch,
          tahun: tahun,
          limit: _limit > 0 ? _limit : 100,
        );
        _allPackages = res['paket'] as List<PaketPekerjaan>;
        _totalPackages =
            (res['total'] as num?)?.toInt() ?? _allPackages.length;
        _isFromOfflineCache = false;
        _applyFilter();
        _cachedOfflineCount = await DatabaseHelper().getPaketCountLocal();
      }
    } on ApiException catch (e) {
      _errorMessage = e.isUnauthorized ? e.message : null;
      await _loadFromLocalCache(fallbackError: e.isUnauthorized ? null : e.message);
    } catch (e) {
      await _loadFromLocalCache(fallbackError: 'Gagal memuat daftar paket: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Unduh penuh seluruh paket beserta riwayat kendali untuk kesiapan kerja luring di lapangan.
  Future<bool> prepareOfflineData() async {
    if (_isPreparingOffline) return false;
    _isPreparingOffline = true;
    _offlinePreparedCount = 0;
    _errorMessage = null;
    notifyListeners();

    try {
      await loadPackages();
      if (_isFromOfflineCache || _allPackages.isEmpty) {
        _isPreparingOffline = false;
        notifyListeners();
        return !_isFromOfflineCache;
      }

      for (int i = 0; i < _allPackages.length; i++) {
        final pkg = _allPackages[i];
        try {
          final detail = await _repository.getPaketDetail(pkg.id);
          await DatabaseHelper().upsertPaket(detail);
          _allPackages[i] = detail;
        } catch (_) {}
        try {
          final history = await _repository.getPaketFotoHistory(pkg.id);
          await DatabaseHelper().cacheServerKendaliList(pkg.id, history);
        } catch (_) {}
        _offlinePreparedCount = i + 1;
        notifyListeners();
      }
      _applyFilter();

      _cachedOfflineCount = await DatabaseHelper().getPaketCountLocal();
      _isPreparingOffline = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Gagal menyiapkan data luring: $e';
      _isPreparingOffline = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _loadFromLocalCache({String? fallbackError}) async {
    try {
      final localPaket = await DatabaseHelper().getAllPaketLocal();
      _cachedOfflineCount = localPaket.length;
      if (localPaket.isNotEmpty) {
        _allPackages = localPaket;
        _totalPackages = localPaket.length;
        _isFromOfflineCache = true;
        _errorMessage = null;
        _applyFilter();
        debugPrint('[PaketProvider] Memuat ${localPaket.length} paket dari cache SQLCipher lokal.');
      } else {
        _isFromOfflineCache = true;
        _errorMessage = fallbackError;
      }
    } catch (err) {
      _errorMessage = fallbackError ?? 'Gagal memuat dari cache lokal: $err';
      debugPrint('[PaketProvider] Gagal memuat dari local cache: $err');
    }
  }

  void filterByCategory(String category) {
    _selectedCategory = category;
    _applyFilter();
    notifyListeners();
  }

  void filterByYear(String year) {
    _selectedYear = year;
    _applyFilter();
    notifyListeners();
  }

  void searchPackages(String query) {
    _searchQuery = query;
    _applyFilter();
    notifyListeners();
  }

  /// Mengambil daftar tahun anggaran unik (urut terbaru dulu) ditambah opsi 'Semua'.
  static List<String> extractAvailableYears(List<PaketPekerjaan> source) {
    final years = source
        .map((p) => p.tahunAnggaran.trim())
        .where((y) => y.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    return ['Semua', ...years];
  }

  /// Filter paket berdasarkan bidang, tahun anggaran, dan kata kunci pencarian.
  static List<PaketPekerjaan> filterPackages(
    List<PaketPekerjaan> source, {
    required String selectedCategory,
    required String selectedYear,
    required String searchQuery,
  }) {
    final selectedLower = selectedCategory.toLowerCase();
    final queryLower = searchQuery.trim().toLowerCase();

    return source.where((p) {
      final bidangLower = p.bidang.toLowerCase();
      final matchesCategory = selectedCategory == 'Semua' ||
          bidangLower.contains(selectedLower) ||
          (selectedLower == 'cipta karya' && bidangLower.contains('cipta kerja'));

      final matchesYear =
          selectedYear == 'Semua' || p.tahunAnggaran.trim() == selectedYear;

      final matchesQuery = queryLower.isEmpty ||
          p.namaPaket.toLowerCase().contains(queryLower) ||
          p.packageId.toLowerCase().contains(queryLower) ||
          p.rekanan.toLowerCase().contains(queryLower) ||
          p.bidang.toLowerCase().contains(queryLower) ||
          (p.lokasi ?? '').toLowerCase().contains(queryLower);

      return matchesCategory && matchesYear && matchesQuery;
    }).toList();
  }

  void _applyFilter() {
    final years = availableYears;
    if (_selectedYear != 'Semua' && !years.contains(_selectedYear)) {
      _selectedYear = 'Semua';
    }

    _filteredAllPackages = filterPackages(
      _allPackages,
      selectedCategory: _selectedCategory,
      selectedYear: _selectedYear,
      searchQuery: _searchQuery,
    );

    if (_limit > 0 && _filteredAllPackages.length > _limit) {
      _filteredPackages = _filteredAllPackages.take(_limit).toList();
    } else {
      _filteredPackages = List<PaketPekerjaan>.from(_filteredAllPackages);
    }
  }

  Future<PaketPekerjaan?> getPaketDetail(int id) async {
    final inMemory = _allPackages.where((p) => p.id == id).toList();
    PaketPekerjaan? fallbackPaket = inMemory.isNotEmpty ? inMemory.first : null;
    fallbackPaket ??= await DatabaseHelper().getPaketDetailLocal(id);

    try {
      final detail = await _repository.getPaketDetail(id);
      DatabaseHelper().upsertPaket(detail).catchError((_) {});
      return detail;
    } catch (e) {
      debugPrint('[PaketProvider] Offline getPaketDetail($id), fallback ke lokal: $e');
      return fallbackPaket;
    }
  }

  Future<List<FotoKendali>> getPaketFotoHistory(int id) async {
    _photoHistoryMap.remove(id);
    List<FotoKendali> serverHistory = [];
    bool isServerSuccess = false;

    try {
      serverHistory = await _repository.getPaketFotoHistory(id);
      isServerSuccess = true;
      DatabaseHelper().cacheServerKendaliList(id, serverHistory).catchError((_) {});
    } catch (e) {
      debugPrint('[PaketProvider] Offline / Gagal fetch history paket $id: $e');
    }

    final localItems = await DatabaseHelper().getKendaliByPackageId(id);

    if (!isServerSuccess) {
      _photoHistoryMap[id] = localItems;
      return localItems;
    }

    final Map<String, FotoKendali> mergedMap = {};

    for (final s in serverHistory) {
      final key = s.kendaliId > 0
          ? 'kendali_${s.kendaliId}'
          : (s.clientUuid.isNotEmpty ? s.clientUuid : 'server_${s.hashCode}');
      mergedMap[key] = s;
    }

    for (final l in localItems) {
      final isDraft =
          l.syncStatus == 'pending_sync' || l.syncStatus == 'failed_validation';
      if (isDraft) {
        final key = l.kendaliId > 0
            ? 'kendali_${l.kendaliId}'
            : (l.clientUuid.isNotEmpty ? l.clientUuid : 'local_${l.hashCode}');
        mergedMap[key] = l;
      }
    }

    final mergedList = mergedMap.values.toList();

    mergedList.sort((a, b) {
      final aPending =
          a.syncStatus == 'pending_sync' || a.syncStatus == 'failed_validation';
      final bPending =
          b.syncStatus == 'pending_sync' || b.syncStatus == 'failed_validation';
      if (aPending && !bPending) return -1;
      if (!aPending && bPending) return 1;
      return b.kendaliId.compareTo(a.kendaliId);
    });

    _photoHistoryMap[id] = mergedList;
    return mergedList;
  }

  Future<Map<String, dynamic>> postKendaliProgress({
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
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _repository.postInputProgress(
        proyekId: proyekId,
        majufreal: majufreal,
        majukeuangan: majukeuangan,
        keterangan: keterangan,
        foto1Path: foto1Path,
        foto2Path: foto2Path,
        info1: info1,
        info2: info2,
        clientUuid: clientUuid,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt,
      );
      _photoHistoryMap.remove(proyekId);
      await loadPackages();
      _isLoading = false;
      notifyListeners();
      return res;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      rethrow;
    } catch (e) {
      _errorMessage = 'Gagal mengirim laporan kendali: $e';
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<bool> putEditKendali({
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
    _isLoading = true;
    _errorMessage = null;
    _lastErrorIsNetwork = false;
    notifyListeners();

    try {
      await _repository.putEditKendali(
        kendaliId: kendaliId,
        majufreal: majufreal,
        majukeuangan: majukeuangan,
        keterangan: keterangan,
        foto1Path: foto1Path,
        foto2Path: foto2Path,
        info1: info1,
        info2: info2,
        lat: lat,
        lon: lon,
        gpsAccuracy: gpsAccuracy,
        capturedAt: capturedAt,
      );
      _photoHistoryMap.clear();
      await loadPackages();
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _lastErrorIsNetwork = e.isNetworkError;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      final lower = e.toString().toLowerCase();
      _lastErrorIsNetwork = lower.contains('socket') ||
          lower.contains('timeout') ||
          lower.contains('network') ||
          lower.contains('connection') ||
          lower.contains('clientexception');
      _errorMessage = 'Gagal mengedit laporan kendali: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteKendali(int kendaliId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _repository.deleteKendali(kendaliId);
      _photoHistoryMap.clear();
      await loadPackages();
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Gagal menghapus laporan kendali: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}
