import 'dart:math' as math;
import 'date_formatter.dart';

/// Helper terpusat untuk validasi, perhitungan jarak Haversine, dan penyusunan payload geotag
/// agar konsisten antara Android, REST multipart (`/api/v1/kendali`), JSON sync (`/api/v1/sync`), dan Web (`Geo`).
class GeoPayloadHelper {
  /// Konstanta radius bumi & ambang batas geofence sesuai `system/lib/geo.php` dan `system/config.shared.php`.
  static const double earthRadiusMeters = 6371008.8;
  static const double kendaliRadiusMeters = 1000.0;
  static const double goodAccuracyMeters = 50.0;

  /// Memeriksa apakah pasangan koordinat valid menurut aturan `Geo::validateCoords` di backend.
  static bool hasValidCoordinates(double? lat, double? lon) {
    if (lat == null || lon == null) return false;
    if (!lat.isFinite || !lon.isFinite) return false;
    if (lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) return false;
    if (lat == 0.0 && lon == 0.0) return false;
    return true;
  }

  /// Menghitung jarak permukaan bumi (meter) antara dua titik menggunakan rumus Haversine.
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final double dLat = _degToRad(lat2 - lat1);
    final double dLon = _degToRad(lon2 - lon1);
    final double rLat1 = _degToRad(lat1);
    final double rLat2 = _degToRad(lat2);

    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    return earthRadiusMeters * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Menghitung jarak (meter) antara posisi GPS saat ini dan titik koordinat paket.
  /// Mengembalikan `null` apabila salah satu koordinat belum valid.
  static double? distanceToPackageMeters({
    required double? packageLat,
    required double? packageLon,
    required double? gpsLat,
    required double? gpsLon,
  }) {
    if (!hasValidCoordinates(packageLat, packageLon) ||
        !hasValidCoordinates(gpsLat, gpsLon)) {
      return null;
    }
    return distanceMeters(packageLat!, packageLon!, gpsLat!, gpsLon!);
  }

  /// Ambang akurasi GPS baik (< 50 meter), sesuai `Geo::isAccurate()` di backend.
  static bool isGoodAccuracy(double? accuracy) {
    if (accuracy == null || !accuracy.isFinite || accuracy < 0) return false;
    return accuracy < goodAccuracyMeters;
  }

  /// Mengecek apakah jarak masih berada dalam radius toleransi kendali (<= 1.000 meter).
  static bool isWithinKendaliRadius(double distanceMeters) {
    return distanceMeters.isFinite && distanceMeters <= kendaliRadiusMeters;
  }

  /// Format ringkas jarak untuk ditampilkan di UI (`240 m` atau `1.42 km`).
  static String formatDistance(double meters) {
    if (meters < 1000.0) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(2)} km';
  }

  /// Parse angka nullable dari nilai dinamis JSON/SQLite (null/empty tetap null).
  static double? parseNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final d = value.toDouble();
      return d.isFinite ? d : null;
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      final d = double.tryParse(trimmed);
      return (d != null && d.isFinite) ? d : null;
    }
    return null;
  }

  /// Menyusun map field geotag bertipe native (`double` / `String`) untuk JSON sync.
  static Map<String, dynamic> buildJsonGeoFields({
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
  }) {
    final fields = <String, dynamic>{};

    if (hasValidCoordinates(lat, lon)) {
      fields['lat'] = lat!;
      fields['lon'] = lon!;
      if (gpsAccuracy != null && gpsAccuracy.isFinite && gpsAccuracy >= 0) {
        fields['gps_accuracy'] = gpsAccuracy;
      }
    }

    final normalizedTime = DateFormatter.normalizeCapturedAt(capturedAt);
    if (normalizedTime != null) {
      fields['captured_at'] = normalizedTime;
    }

    return fields;
  }

  /// Menyisipkan field geotag sebagai string ke `http.MultipartRequest.fields`.
  static void applyMultipartGeoFields(
    Map<String, String> targetFields, {
    double? lat,
    double? lon,
    double? gpsAccuracy,
    String? capturedAt,
  }) {
    final geoFields = buildJsonGeoFields(
      lat: lat,
      lon: lon,
      gpsAccuracy: gpsAccuracy,
      capturedAt: capturedAt,
    );
    geoFields.forEach((key, value) {
      targetFields[key] = value.toString();
    });
  }
}
