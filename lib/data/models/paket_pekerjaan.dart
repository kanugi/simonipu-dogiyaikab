class PaketPekerjaan {
  final int id;
  final String kodePaket;
  final String namaPaket;
  final String tahunAnggaran;
  final double nilaiKontrak;
  final String rekanan;
  final String kegiatan;
  final String bidang;

  // Detail fields
  final String? tglKontrak;
  final String? batasKontrak;
  final double? biaya;
  final int? idRekanan;
  final String? namaRekanan;
  final double? long;
  final double? lat;
  final String? lokasi;
  final double? targetEfektif;
  final double? targetFungsi;
  final double realisasiFisik;
  final double realisasiProgres;
  final double kemajuanTerakhir;
  final double realisasiKeuangan;
  final double sisaKeuangan;
  final double kendaliTerbayar;
  final double kendaliTerbayarAll;

  PaketPekerjaan({
    required this.id,
    required this.kodePaket,
    required this.namaPaket,
    required this.tahunAnggaran,
    required this.nilaiKontrak,
    required this.rekanan,
    required this.kegiatan,
    required this.bidang,
    this.tglKontrak,
    this.batasKontrak,
    this.biaya,
    this.idRekanan,
    this.namaRekanan,
    this.long,
    this.lat,
    this.lokasi,
    this.targetEfektif,
    this.targetFungsi,
    this.realisasiFisik = 0.0,
    double? realisasiProgres,
    this.kemajuanTerakhir = 0.0,
    this.realisasiKeuangan = 0.0,
    this.sisaKeuangan = 0.0,
    this.kendaliTerbayar = 0.0,
    double? kendaliTerbayarAll,
  })  : realisasiProgres = realisasiProgres ?? realisasiFisik,
        kendaliTerbayarAll = kendaliTerbayarAll ?? kendaliTerbayar;

  // Backward compatibility getters for UI screens
  String get packageId => kodePaket.isNotEmpty ? kodePaket : 'PKT-$id';
  String get packageName => namaPaket;
  double get progresFisikSaatIni => realisasiFisik;
  bool get isSynced => true;

  /// Menghitung sisa keuangan efektif jika field `sisa_keuangan` dari API bernilai 0 padahal kontrak belum terserap penuh.
  double get effectiveSisaKeuangan {
    if (sisaKeuangan > 0) return sisaKeuangan;
    if (nilaiKontrak > 0 && realisasiKeuangan < nilaiKontrak) {
      return (nilaiKontrak - realisasiKeuangan).clamp(0.0, double.infinity);
    }
    return sisaKeuangan;
  }

  /// Sisa dana kendali berdasarkan tagihan `paketkendali` yang sudah approved.
  double get sisaDanaKendali {
    if (nilaiKontrak <= 0) return 0.0;
    return (nilaiKontrak - kendaliTerbayar).clamp(0.0, double.infinity);
  }

  /// Sisa plafon kontrak untuk input kendali baru (`nilaiKontrak - SUM(approved + pending)`).
  double get sisaPlafonKendali {
    if (nilaiKontrak <= 0) return 0.0;
    return (nilaiKontrak - kendaliTerbayarAll).clamp(0.0, double.infinity);
  }

  /// Sisa plafon saat mengedit entri kendali agar nominal entri pending saat ini tidak dihitung ganda.
  double sisaPlafonKendaliForEdit(double currentEntryKeuangan) {
    if (nilaiKontrak <= 0) return 0.0;
    final otherClaimed =
        (kendaliTerbayarAll - currentEntryKeuangan).clamp(0.0, double.infinity);
    return (nilaiKontrak - otherClaimed).clamp(0.0, double.infinity);
  }

  /// Menghitung sisa plafon kendali efektif dengan memperhitungkan status entri
  /// (hanya entri `pending` server yang dikecualikan agar tidak terhitung ganda;
  /// entri `rejected`/draf lokal tidak termasuk `kendaliTerbayarAll`) serta mengurangi
  /// total tagihan pada antrean offline lokal paket yang belum tersinkron.
  double effectiveSisaPlafonKendali({
    double pendingOfflineKeuangan = 0.0,
    bool isPendingServerEntry = false,
    double currentEntryKeuangan = 0.0,
  }) {
    if (nilaiKontrak <= 0) return 0.0;
    final double baseRemaining = isPendingServerEntry
        ? sisaPlafonKendaliForEdit(currentEntryKeuangan)
        : sisaPlafonKendali;
    final double offlineClaimed =
        pendingOfflineKeuangan > 0 ? pendingOfflineKeuangan : 0.0;
    return (baseRemaining - offlineClaimed).clamp(0.0, double.infinity);
  }

  static double _toDouble(dynamic value, {double fallback = 0.0}) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  static double? _toNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  factory PaketPekerjaan.fromJson(Map<String, dynamic> json) {
    final realisasiFisik = _toDouble(json['realisasi_fisik']);
    final hasRealisasiProgres =
        json.containsKey('realisasi_progres') && json['realisasi_progres'] != null;
    final kendaliTerbayar = _toDouble(json['kendali_terbayar']);
    final hasKendaliTerbayarAll = json.containsKey('kendali_terbayar_all') &&
        json['kendali_terbayar_all'] != null;

    return PaketPekerjaan(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kodePaket: json['kode_paket'] as String? ?? '',
      namaPaket: json['nama_paket'] as String? ?? '',
      tahunAnggaran: json['tahun_anggaran']?.toString() ?? '',
      nilaiKontrak: _toDouble(json['nilai_kontrak']),
      rekanan: (json['rekanan'] as String?) ?? (json['nama_rekanan'] as String?) ?? '',
      kegiatan: json['kegiatan'] as String? ?? '',
      bidang: json['bidang'] as String? ?? '',
      tglKontrak: json['tgl_kontrak'] as String?,
      batasKontrak: json['batas_kontrak'] as String?,
      biaya: _toNullableDouble(json['biaya']),
      idRekanan: (json['id_rekanan'] as num?)?.toInt(),
      namaRekanan: json['nama_rekanan'] as String?,
      long: _toNullableDouble(json['long']),
      lat: _toNullableDouble(json['lat']),
      lokasi: json['lokasi'] as String? ?? 'Kab. Dogiyai',
      targetEfektif: _toNullableDouble(json['target_efektif']),
      targetFungsi: _toNullableDouble(json['target_fungsi']),
      realisasiFisik: realisasiFisik,
      realisasiProgres: hasRealisasiProgres
          ? _toDouble(json['realisasi_progres'])
          : realisasiFisik,
      kemajuanTerakhir: _toDouble(json['kemajuan_terakhir']),
      realisasiKeuangan: _toDouble(json['realisasi_keuangan']),
      sisaKeuangan: _toDouble(json['sisa_keuangan']),
      kendaliTerbayar: kendaliTerbayar,
      kendaliTerbayarAll: hasKendaliTerbayarAll
          ? _toDouble(json['kendali_terbayar_all'])
          : kendaliTerbayar,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kode_paket': kodePaket,
      'nama_paket': namaPaket,
      'tahun_anggaran': tahunAnggaran,
      'nilai_kontrak': nilaiKontrak,
      'rekanan': rekanan,
      'kegiatan': kegiatan,
      'bidang': bidang,
      'tgl_kontrak': tglKontrak,
      'batas_kontrak': batasKontrak,
      'biaya': biaya,
      'id_rekanan': idRekanan,
      'nama_rekanan': namaRekanan,
      'long': long,
      'lat': lat,
      'lokasi': lokasi,
      'target_efektif': targetEfektif,
      'target_fungsi': targetFungsi,
      'realisasi_fisik': realisasiFisik,
      'realisasi_progres': realisasiProgres,
      'kemajuan_terakhir': kemajuanTerakhir,
      'realisasi_keuangan': realisasiKeuangan,
      'sisa_keuangan': sisaKeuangan,
      'kendali_terbayar': kendaliTerbayar,
      'kendali_terbayar_all': kendaliTerbayarAll,
    };
  }
}
