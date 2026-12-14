import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simonipu/core/utils/currency_formatter.dart';
import 'package:simonipu/data/models/paket_pekerjaan.dart';
import 'package:simonipu/presentation/providers/sync_provider.dart';
import 'package:simonipu/widgets/kendali_form_helpers.dart';

void main() {
  group('CurrencyFormatter grouping & input formatter', () {
    test('formatGrouping and parseFormatted handle Indonesian thousands separator', () {
      expect(CurrencyFormatter.formatGrouping(0), '0');
      expect(CurrencyFormatter.formatGrouping(10000), '10.000');
      expect(CurrencyFormatter.formatGrouping(90000000), '90.000.000');

      expect(CurrencyFormatter.parseFormatted('10.000'), 10000.0);
      expect(CurrencyFormatter.parseFormatted('90.000.000'), 90000000.0);
      expect(CurrencyFormatter.parseFormatted('0'), 0.0);
      expect(CurrencyFormatter.parseFormatted(''), isNull);
    });

    test('ThousandsSeparatorInputFormatter formats typed numbers and preserves cursor', () {
      const formatter = ThousandsSeparatorInputFormatter();

      final formatted10k = formatter.formatEditUpdate(
        const TextEditingValue(text: '1000', selection: TextSelection.collapsed(offset: 4)),
        const TextEditingValue(text: '10000', selection: TextSelection.collapsed(offset: 5)),
      );
      expect(formatted10k.text, '10.000');
      expect(formatted10k.selection.baseOffset, 6);

      // Mengedit digit di tengah angka ("10.000" -> sisip '2' setelah '1' => "120.000", kursor tetap setelah '2')
      final middleInsert = formatter.formatEditUpdate(
        const TextEditingValue(text: '10.000', selection: TextSelection.collapsed(offset: 1)),
        const TextEditingValue(text: '120.000', selection: TextSelection.collapsed(offset: 2)),
      );
      expect(middleInsert.text, '120.000');
      expect(middleInsert.selection.baseOffset, 2);

      // Menghapus nol awal saat mulai mengetik dari '0'
      final replaceLeadingZero = formatter.formatEditUpdate(
        const TextEditingValue(text: '0', selection: TextSelection.collapsed(offset: 1)),
        const TextEditingValue(text: '05', selection: TextSelection.collapsed(offset: 2)),
      );
      expect(replaceLeadingZero.text, '5');
      expect(replaceLeadingZero.selection.baseOffset, 1);
    });
  });

  group('KendaliFormValidators', () {
    test('validateKemajuan enforces non-empty, 0-100 range, and realisasiProgres ceiling', () {
      expect(KendaliFormValidators.validateKemajuan('', maxProgres: 50), isNotNull);
      expect(KendaliFormValidators.validateKemajuan('-1', maxProgres: 50), isNotNull);
      expect(KendaliFormValidators.validateKemajuan('101', maxProgres: 100), isNotNull);
      expect(KendaliFormValidators.validateKemajuan('55', maxProgres: 50), isNotNull);
      expect(KendaliFormValidators.validateKemajuan('50', maxProgres: 50), isNull);
      expect(KendaliFormValidators.validateKemajuan('48,5', maxProgres: 50), isNull);
    });

    test('validateKeuangan parses thousands format and checks remaining plafond', () {
      expect(
        KendaliFormValidators.validateKeuangan('', nilaiKontrak: 1000000, sisaPlafon: 500000),
        isNotNull,
      );
      expect(
        KendaliFormValidators.validateKeuangan('600.000', nilaiKontrak: 1000000, sisaPlafon: 500000),
        isNotNull,
      );
      expect(
        KendaliFormValidators.validateKeuangan('10.000', nilaiKontrak: 1000000, sisaPlafon: 500000),
        isNull,
      );
      expect(
        KendaliFormValidators.validateKeuangan('0', nilaiKontrak: 1000000, sisaPlafon: 500000),
        isNull,
      );
    });

    test('validateRequiredText rejects empty or whitespace-only values', () {
      expect(KendaliFormValidators.validateRequiredText('', 'Wajib diisi'), 'Wajib diisi');
      expect(KendaliFormValidators.validateRequiredText('   ', 'Wajib diisi'), 'Wajib diisi');
      expect(KendaliFormValidators.validateRequiredText('Cor beton selesai', 'Wajib diisi'), isNull);
    });
  });

  group('Plafon kendali offline & rejected entry edit', () {
    test('sumPendingOfflineKeuangan only counts unsynced new drafts for the target packet', () {
      final queue = [
        {'client_uuid': 'u1', 'proyekid': 10, 'kendaliid': null, 'sync_status': 'pending_sync', 'majukeuangan': 30000000},
        {'client_uuid': 'u2', 'proyekid': 10, 'kendaliid': 0, 'sync_status': 'pending_sync', 'majukeuangan': 15000000},
        // failed_validation & paket lain tidak boleh dihitung
        {'client_uuid': 'u3', 'proyekid': 10, 'kendaliid': null, 'sync_status': 'failed_validation', 'majukeuangan': 20000000},
        {'client_uuid': 'u4', 'proyekid': 99, 'kendaliid': null, 'sync_status': 'pending_sync', 'majukeuangan': 50000000},
        // edit server item tidak dihitung sebagai draf baru
        {'client_uuid': 'u5', 'proyekid': 10, 'kendaliid': 77, 'sync_status': 'pending_sync', 'majukeuangan': 10000000},
      ];

      expect(SyncProvider.sumPendingOfflineKeuangan(queue, 10), 45000000.0);
      expect(
        SyncProvider.sumPendingOfflineKeuangan(queue, 10, excludeClientUuid: 'u1'),
        15000000.0,
      );
    });

    test('effectiveSisaPlafonKendali separates pending vs rejected edits and subtracts offline drafts', () {
      final pkg = PaketPekerjaan(
        id: 10,
        kodePaket: 'PKT-10',
        namaPaket: 'Paket Jalan',
        tahunAnggaran: '2026',
        nilaiKontrak: 100000000,
        rekanan: 'CV Test',
        kegiatan: 'Keg Test',
        bidang: 'Bina Marga',
        realisasiFisik: 80,
        realisasiProgres: 80,
        kemajuanTerakhir: 50,
        realisasiKeuangan: 60000000,
        sisaKeuangan: 40000000,
        kendaliTerbayar: 40000000,
        kendaliTerbayarAll: 60000000, // mis. 40jt approved + 20jt pending
      );

      // Input baru tanpa antrean offline: 100jt - 60jt = 40jt
      expect(pkg.effectiveSisaPlafonKendali(), 40000000.0);

      // Input baru dengan antrean offline 25jt: 40jt - 25jt = 15jt
      expect(
        pkg.effectiveSisaPlafonKendali(pendingOfflineKeuangan: 25000000),
        15000000.0,
      );

      // Edit item PENDING server senilai 20jt: 100jt - (60jt - 20jt) = 60jt
      expect(
        pkg.effectiveSisaPlafonKendali(
          isPendingServerEntry: true,
          currentEntryKeuangan: 20000000,
        ),
        60000000.0,
      );

      // Edit item REJECTED server senilai 30jt (tidak masuk 60jt server): tetap 40jt
      expect(
        pkg.effectiveSisaPlafonKendali(
          isPendingServerEntry: false,
          currentEntryKeuangan: 30000000,
        ),
        40000000.0,
      );
    });
  });
}
