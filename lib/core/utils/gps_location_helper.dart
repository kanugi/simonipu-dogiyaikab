import 'dart:async';
import 'dart:io';
import 'package:geolocator/geolocator.dart';
import 'geo_payload_helper.dart';

/// Hasil satu siklus akuisisi GPS beserta pesan diagnostik ringan jika gagal.
class GpsFixResult {
  final Position? position;
  final String? statusMessage;

  const GpsFixResult({this.position, this.statusMessage});

  bool get hasPosition => position != null;
}

/// Utilitas akuisisi GPS yang dioptimalkan untuk kondisi online maupun offline (GNSS langsung).
class GpsLocationHelper {
  /// Memastikan layanan lokasi aktif dan izin lokasi sudah diberikan.
  static Future<String?> checkReadyError() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return 'Lokasi (GPS) perangkat sedang mati. Aktifkan Lokasi di pengaturan cepat perangkat.';
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return 'Izin lokasi ditolak permanen. Buka Pengaturan Aplikasi jika ingin mengaktifkan geotag GPS.';
    }
    if (permission == LocationPermission.denied) {
      return 'Izin lokasi tidak diberikan.';
    }

    return null;
  }

  /// Mengambil posisi terkini dengan strategi dua tahap:
  /// 1) Fused/standar (cepat saat online / A-GPS tersedia, timeout 8 dtk),
  /// 2) Fallback Android `forceLocationManager: true` langsung ke chip GNSS (tahan offline, timeout 20 dtk).
  static Future<GpsFixResult> acquireCurrentPosition() async {
    final String? permError = await checkReadyError();
    if (permError != null) {
      return GpsFixResult(statusMessage: permError);
    }

    // Tahap 1: provider standar (cepat saat ada bantuan jaringan)
    try {
      final Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      if (GeoPayloadHelper.hasValidCoordinates(pos.latitude, pos.longitude)) {
        return GpsFixResult(position: pos);
      }
    } catch (_) {}

    // Tahap 2: fallback langsung ke chip GNSS Android tanpa bergantung Play Services
    if (Platform.isAndroid) {
      try {
        final Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          forceAndroidLocationManager: true,
          timeLimit: const Duration(seconds: 20),
        );
        if (GeoPayloadHelper.hasValidCoordinates(pos.latitude, pos.longitude)) {
          return GpsFixResult(position: pos);
        }
      } catch (_) {}
    }

    return const GpsFixResult(
      statusMessage:
          'Titik lokasi belum ditemukan. Pindah ke area yang lebih terbuka lalu tekan "Perbarui Lokasi".',
    );
  }

  /// Membuka stream GNSS kontinyu untuk pemanasan satelit & peningkatan akurasi bertahap.
  static StreamSubscription<Position> listenGnssStream({
    required void Function(Position position) onPosition,
    void Function(Object error)? onError,
  }) {
    final LocationSettings settings = Platform.isAndroid
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 3),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 3,
          );

    return Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) {
        if (GeoPayloadHelper.hasValidCoordinates(pos.latitude, pos.longitude)) {
          onPosition(pos);
        }
      },
      onError: onError,
    );
  }

  /// Menentukan apakah posisi stream baru layak menggantikan posisi yang sudah ada:
  /// - Belum ada posisi valid sebelumnya, atau
  /// - Akurasi baru lebih baik/sama, atau
  /// - Petugas berpindah >= 15 meter dengan akurasi cukup baik (<= 50 m).
  static bool shouldAcceptUpdate({
    required double? currentLat,
    required double? currentLon,
    required double? currentAccuracy,
    required Position incoming,
  }) {
    if (!GeoPayloadHelper.hasValidCoordinates(
      incoming.latitude,
      incoming.longitude,
    )) {
      return false;
    }
    if (!GeoPayloadHelper.hasValidCoordinates(currentLat, currentLon)) {
      return true;
    }
    if (currentAccuracy == null || incoming.accuracy <= currentAccuracy) {
      return true;
    }
    final movedMeters = GeoPayloadHelper.distanceMeters(
      currentLat!,
      currentLon!,
      incoming.latitude,
      incoming.longitude,
    );
    return movedMeters >= 15.0 &&
        GeoPayloadHelper.isGoodAccuracy(incoming.accuracy);
  }
}
