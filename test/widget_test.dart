import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simonipu/core/utils/date_formatter.dart';
import 'package:simonipu/data/datasources/api_service.dart';
import 'package:simonipu/data/models/paket_pekerjaan.dart';
import 'package:simonipu/main.dart';
import 'package:simonipu/presentation/providers/theme_provider.dart';
import 'package:simonipu/presentation/screens/settings/settings_screen.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  testWidgets('SIMONI PU App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SimoniPuApp());
    expect(find.byType(SimoniPuApp), findsOneWidget);
  });

  test('DateFormatter.formatWatermark formats WIT with accurate Indonesian day', () {
    // 2026-11-01 00:10 UTC == 2026-11-01 09:10 WIT (Minggu)
    final utcTime = DateTime.utc(2026, 11, 1, 0, 10);
    expect(
      DateFormatter.formatWatermark(utcTime),
      'Minggu, 1 November 2026 - 09:10 WIT',
    );
    expect(
      DateFormatter.formatFull(utcTime),
      DateFormatter.formatWatermark(utcTime),
    );
  });

  test('PaketPekerjaan.effectiveSisaKeuangan computes fallback when API returns 0', () {
    final pkgZeroSisa = PaketPekerjaan(
      id: 127,
      kodePaket: 'PKT-127',
      namaPaket: 'Ruas Jalan Piyakunu',
      tahunAnggaran: '2026',
      nilaiKontrak: 9879956000,
      rekanan: 'CV. Pusaka Papua Tengah',
      kegiatan: 'Rehabilitasi Jalan',
      bidang: 'BINA MARGA',
      realisasiKeuangan: 0,
      sisaKeuangan: 0,
    );
    expect(pkgZeroSisa.effectiveSisaKeuangan, 9879956000);

    final pkgPartial = PaketPekerjaan(
      id: 128,
      kodePaket: 'PKT-128',
      namaPaket: 'Paket Parsial',
      tahunAnggaran: '2026',
      nilaiKontrak: 1000000000,
      rekanan: 'CV. Contoh',
      kegiatan: 'Jalan',
      bidang: 'BINA MARGA',
      realisasiKeuangan: 250000000,
      sisaKeuangan: 0,
    );
    expect(pkgPartial.effectiveSisaKeuangan, 750000000);
  });

  test('ThemeProvider parses, serializes, and updates ThemeMode cleanly', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    expect(ThemeProvider.parseThemeMode(null), ThemeMode.light);
    expect(ThemeProvider.parseThemeMode('dark'), ThemeMode.dark);
    expect(ThemeProvider.parseThemeMode('system'), ThemeMode.system);
    expect(ThemeProvider.serializeThemeMode(ThemeMode.dark), 'dark');

    final provider = ThemeProvider();
    expect(provider.themeMode, ThemeMode.light);
    expect(provider.themeModeLabel, 'Terang');

    await provider.setThemeMode(ThemeMode.dark);
    expect(provider.themeMode, ThemeMode.dark);
    expect(provider.themeModeLabel, 'Gelap');

    await provider.setThemeMode(ThemeMode.system);
    expect(provider.themeMode, ThemeMode.system);
    expect(provider.themeModeLabel, 'Ikuti Sistem');
  });

  testWidgets('Switching ThemeMode in SettingsScreen does not throw or pop route',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const SimoniPuApp());
    await tester.pump();

    final element = tester.element(find.byType(MaterialApp));
    final themeProv = Provider.of<ThemeProvider>(element, listen: false);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SettingsScreen), findsOneWidget);

    await themeProv.setThemeMode(ThemeMode.dark);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SettingsScreen), findsOneWidget);

    await themeProv.setThemeMode(ThemeMode.light);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  test('ApiException.isValidationRejection distinguishes API rejections from 404 non-JSON and 5xx', () {
    expect(
      ApiException('Kemajuan melebihi batas', statusCode: 422).isValidationRejection,
      isTrue,
    );
    expect(
      ApiException('Data kendali tidak ditemukan', statusCode: 404).isValidationRejection,
      isTrue,
    );
    expect(
      ApiException(
        'Format respons server tidak valid (bukan JSON). HTTP 404',
        statusCode: 404,
        isInvalidResponseFormat: true,
      ).isValidationRejection,
      isFalse,
    );
    expect(
      ApiException('Timeout', isNetworkError: true).isValidationRejection,
      isFalse,
    );
    expect(
      ApiException('Internal server error', statusCode: 500).isValidationRejection,
      isFalse,
    );
  });
}
