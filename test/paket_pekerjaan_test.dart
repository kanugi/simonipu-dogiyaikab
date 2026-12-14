import 'package:flutter_test/flutter_test.dart';
import 'package:simonipu/data/models/foto_kendali.dart';
import 'package:simonipu/data/models/paket_pekerjaan.dart';
import 'package:simonipu/presentation/providers/paket_provider.dart';

void main() {
  group('PaketPekerjaan progres vs kendali separation', () {
    test('parses realisasi_progres, kemajuan_terakhir, and kendali ceilings accurately', () {
      final pkg = PaketPekerjaan.fromJson({
        'id': 127,
        'kode_paket': '600/SPK-127',
        'nama_paket': 'Peningkatan Jalan Piyakunu',
        'tahun_anggaran': '2026',
        'nilai_kontrak': 1000000000,
        'rekanan': 'CV. Contoh',
        'kegiatan': 'Peningkatan Jalan',
        'bidang': 'BINA MARGA',
        'realisasi_progres': 60.0,
        'kemajuan_terakhir': 25.0,
        'realisasi_fisik': 60.0,
        'realisasi_keuangan': 500000000,
        'sisa_keuangan': 500000000,
        'kendali_terbayar': 200000000,
        'kendali_terbayar_all': 350000000,
      });

      expect(pkg.realisasiProgres, 60.0);
      expect(pkg.kemajuanTerakhir, 25.0);
      expect(pkg.realisasiKeuangan, 500000000);
      expect(pkg.kendaliTerbayar, 200000000);
      expect(pkg.kendaliTerbayarAll, 350000000);
      expect(pkg.sisaDanaKendali, 800000000);
      expect(pkg.sisaPlafonKendali, 650000000);
      expect(pkg.sisaPlafonKendaliForEdit(150000000), 800000000);

      final roundTrip = PaketPekerjaan.fromJson(pkg.toJson());
      expect(roundTrip.realisasiProgres, 60.0);
      expect(roundTrip.kemajuanTerakhir, 25.0);
      expect(roundTrip.kendaliTerbayar, 200000000);
      expect(roundTrip.kendaliTerbayarAll, 350000000);
    });

    test('preserves explicit 0 realisasi_progres separately from legacy fallback', () {
      final zeroProgres = PaketPekerjaan.fromJson({
        'id': 1,
        'nama_paket': 'Paket Baru',
        'tahun_anggaran': '2026',
        'nilai_kontrak': 100000000,
        'realisasi_fisik': 20.0,
        'realisasi_progres': 0.0,
        'kemajuan_terakhir': 20.0,
      });
      expect(zeroProgres.realisasiProgres, 0.0);
      expect(zeroProgres.kemajuanTerakhir, 20.0);

      final legacyPayload = PaketPekerjaan.fromJson({
        'id': 2,
        'nama_paket': 'Paket Legacy',
        'tahun_anggaran': '2026',
        'nilai_kontrak': 100000000,
        'realisasi_fisik': 45.0,
      });
      expect(legacyPayload.realisasiProgres, 45.0);
      expect(legacyPayload.kemajuanTerakhir, 0.0);
    });
  });

  group('FotoKendali server progress & financial parsing', () {
    test('fromJson parses majufreal and majukeuangan from /foto endpoint', () {
      final item = FotoKendali.fromJson({
        'kendaliid': 91,
        'client_uuid': 'uuid-91',
        'majufreal': 32.5,
        'majukeuangan': 125000000,
        'keterangan': 'Cor segmen 2',
        'status': 'pending',
        'foto': {},
      });

      expect(item.kendaliId, 91);
      expect(item.clientUuid, 'uuid-91');
      expect(item.majufreal, 32.5);
      expect(item.majukeuangan, 125000000);
      expect(item.isRejected, isFalse);
    });

    test('parses and persists reject_reason for rejected kendali entries', () {
      final rejected = FotoKendali.fromJson({
        'kendaliid': 92,
        'client_uuid': 'uuid-92',
        'majufreal': 40.0,
        'majukeuangan': 0,
        'keterangan': 'Laporan segmen 3',
        'status': 'rejected',
        'reject_reason': 'Foto buram dan di luar radius proyek',
        'foto': {},
      });

      expect(rejected.isRejected, isTrue);
      expect(rejected.rejectReason, 'Foto buram dan di luar radius proyek');

      final localRoundTrip = FotoKendali.fromLocalMap(rejected.toLocalMap());
      expect(localRoundTrip.isRejected, isTrue);
      expect(
        localRoundTrip.rejectReason,
        'Foto buram dan di luar radius proyek',
      );
      expect(localRoundTrip.canEdit, isTrue);
      expect(localRoundTrip.canDelete, isTrue);

      final otherOwnerItem = FotoKendali.fromJson({
        'kendaliid': 93,
        'keterangan': 'Laporan surveyor lain',
        'status': 'pending',
        'can_edit': false,
        'can_delete': false,
        'foto': {},
      });
      expect(otherOwnerItem.canEdit, isFalse);
      expect(otherOwnerItem.canDelete, isFalse);
      final cachedOther = FotoKendali.fromLocalMap(otherOwnerItem.toLocalMap());
      expect(cachedOther.canEdit, isFalse);
      expect(cachedOther.canDelete, isFalse);
    });
  });

  group('PaketProvider tahun anggaran & bidang filtering', () {
    test('extractAvailableYears sorts descending and filterPackages filters by year, bidang, and search', () {
      final list = [
        PaketPekerjaan(
          id: 1,
          kodePaket: 'PKT-01',
          namaPaket: 'Rehab Jalan Kampung A',
          tahunAnggaran: '2025',
          nilaiKontrak: 100000000,
          rekanan: 'CV. Satu',
          kegiatan: 'Jalan',
          bidang: 'BINA MARGA',
        ),
        PaketPekerjaan(
          id: 2,
          kodePaket: 'PKT-02',
          namaPaket: 'Normalisasi Sungai B',
          tahunAnggaran: '2026',
          nilaiKontrak: 200000000,
          rekanan: 'CV. Dua',
          kegiatan: 'Irigasi',
          bidang: 'SUMBER DAYA AIR',
        ),
        PaketPekerjaan(
          id: 3,
          kodePaket: 'PKT-03',
          namaPaket: 'Peningkatan Jalan C',
          tahunAnggaran: '2026',
          nilaiKontrak: 300000000,
          rekanan: 'CV. Tiga',
          kegiatan: 'Jalan',
          bidang: 'BINA MARGA',
        ),
      ];

      expect(
        PaketProvider.extractAvailableYears(list),
        ['Semua', '2026', '2025'],
      );

      final only2026 = PaketProvider.filterPackages(
        list,
        selectedCategory: 'Semua',
        selectedYear: '2026',
        searchQuery: '',
      );
      expect(only2026.map((e) => e.id).toList(), [2, 3]);

      final only2026BinaMarga = PaketProvider.filterPackages(
        list,
        selectedCategory: 'BINA MARGA',
        selectedYear: '2026',
        searchQuery: 'Jalan C',
      );
      expect(only2026BinaMarga.map((e) => e.id).toList(), [3]);
    });
  });
}
