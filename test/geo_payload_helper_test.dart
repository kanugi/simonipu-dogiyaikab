import 'package:flutter_test/flutter_test.dart';
import 'package:simonipu/core/utils/date_formatter.dart';
import 'package:simonipu/core/utils/geo_payload_helper.dart';
import 'package:simonipu/data/models/foto_kendali.dart';
import 'package:simonipu/presentation/providers/sync_provider.dart';

void main() {
  group('DateFormatter WIT ISO-8601', () {
    test('toWitIso8601 emits explicit +09:00 WIT offset', () {
      final utcTime = DateTime.utc(2026, 12, 10, 15, 30, 45);
      expect(
        DateFormatter.toWitIso8601(utcTime),
        '2026-12-11T00:30:45+09:00',
      );
    });

    test('normalizeCapturedAt handles Z, +09:00, and empty values', () {
      expect(
        DateFormatter.normalizeCapturedAt('2026-11-06T00:15:00Z'),
        '2026-11-06T09:15:00+09:00',
      );
      expect(
        DateFormatter.normalizeCapturedAt('2026-11-06T08:30:00+09:00'),
        '2026-11-06T08:30:00+09:00',
      );
      expect(DateFormatter.normalizeCapturedAt(''), isNull);
      expect(DateFormatter.normalizeCapturedAt('invalid'), isNull);
    });
  });

  group('GeoPayloadHelper', () {
    test('validates coordinates matching backend Geo::validateCoords rules', () {
      expect(GeoPayloadHelper.hasValidCoordinates(-3.95, 135.85), isTrue);
      expect(GeoPayloadHelper.hasValidCoordinates(0.0, 0.0), isFalse);
      expect(GeoPayloadHelper.hasValidCoordinates(null, 135.85), isFalse);
      expect(GeoPayloadHelper.hasValidCoordinates(-3.95, null), isFalse);
      expect(GeoPayloadHelper.hasValidCoordinates(91.0, 135.85), isFalse);
      expect(GeoPayloadHelper.hasValidCoordinates(-3.95, 181.0), isFalse);
    });

    test('buildJsonGeoFields omits invalid coords and negative accuracy', () {
      final valid = GeoPayloadHelper.buildJsonGeoFields(
        lat: -4.05,
        lon: 135.92,
        gpsAccuracy: 12.5,
        capturedAt: '2026-11-06T01:00:00Z',
      );
      expect(valid, {
        'lat': -4.05,
        'lon': 135.92,
        'gps_accuracy': 12.5,
        'captured_at': '2026-11-06T10:00:00+09:00',
      });

      final noGps = GeoPayloadHelper.buildJsonGeoFields(
        lat: 0.0,
        lon: 0.0,
        gpsAccuracy: -1,
        capturedAt: '2026-11-06T01:00:00Z',
      );
      expect(noGps, {
        'captured_at': '2026-11-06T10:00:00+09:00',
      });
    });

    test('applyMultipartGeoFields writes string values for multipart forms', () {
      final fields = <String, String>{};
      GeoPayloadHelper.applyMultipartGeoFields(
        fields,
        lat: -4.1,
        lon: 135.98,
        gpsAccuracy: 8.0,
        capturedAt: '2026-12-10T15:00:00Z',
      );
      expect(fields['lat'], '-4.1');
      expect(fields['lon'], '135.98');
      expect(fields['gps_accuracy'], '8.0');
      expect(fields['captured_at'], '2026-12-11T00:00:00+09:00');
    });

    test('Haversine distance and backend 1000m / 50m thresholds match Geo rules', () {
      expect(
        GeoPayloadHelper.distanceMeters(-3.95, 135.85, -3.95, 135.85),
        closeTo(0.0, 0.001),
      );
      expect(
        GeoPayloadHelper.distanceMeters(-3.95, 135.85, -4.95, 135.85) / 1000.0,
        closeTo(111.2, 0.1),
      );

      expect(
        GeoPayloadHelper.distanceToPackageMeters(
          packageLat: null,
          packageLon: 135.85,
          gpsLat: -3.95,
          gpsLon: 135.85,
        ),
        isNull,
      );
      expect(
        GeoPayloadHelper.distanceToPackageMeters(
          packageLat: 0.0,
          packageLon: 0.0,
          gpsLat: -3.95,
          gpsLon: 135.85,
        ),
        isNull,
      );

      expect(GeoPayloadHelper.isWithinKendaliRadius(999.9), isTrue);
      expect(GeoPayloadHelper.isWithinKendaliRadius(1000.0), isTrue);
      expect(GeoPayloadHelper.isWithinKendaliRadius(1000.1), isFalse);

      expect(GeoPayloadHelper.isGoodAccuracy(49.9), isTrue);
      expect(GeoPayloadHelper.isGoodAccuracy(50.0), isFalse);
      expect(GeoPayloadHelper.isGoodAccuracy(-1.0), isFalse);
      expect(GeoPayloadHelper.isGoodAccuracy(null), isFalse);

      expect(GeoPayloadHelper.formatDistance(240.4), '240 m');
      expect(GeoPayloadHelper.formatDistance(1420.0), '1.42 km');
    });
  });

  group('FotoKendali geo serialization', () {
    test('fromJson and fromLocalMap/toLocalMap preserve nullable geo fields', () {
      final fromServer = FotoKendali.fromJson({
        'kendaliid': 42,
        'keterangan': 'Cor beton',
        'status': 'pending',
        'lat': -4.02,
        'lon': 135.91,
        'gps_accuracy': 9.5,
        'captured_at': '2026-12-10T10:00:00+09:00',
        'foto': {},
      });
      expect(fromServer.lat, -4.02);
      expect(fromServer.lon, 135.91);
      expect(fromServer.gpsAccuracy, 9.5);
      expect(fromServer.capturedAt, '2026-12-10T10:00:00+09:00');

      final noGeo = FotoKendali.fromLocalMap({
        'client_uuid': 'uuid-1',
        'proyekid': 120,
        'keterangan': 'Tanpa GPS',
        'status_bisnis': 'pending',
        'majufreal': 50.0,
        'majukeuangan': 0.0,
      });
      expect(noGeo.lat, isNull);
      expect(noGeo.lon, isNull);
      expect(noGeo.gpsAccuracy, isNull);
      expect(noGeo.capturedAt, isNull);
    });
  });

  group('SyncProvider INSERT geo payload', () {
    test('buildInsertChangePayload includes valid geo fields and omits invalid ones', () {
      final withGeo = SyncProvider.buildInsertChangePayload(
        {
          'client_uuid': 'uuid-geo-1',
          'proyekid': 127,
          'majufreal': 40.0,
          'majukeuangan': 50000000.0,
          'keterangan': 'Pengecoran segmen 1',
          'info1': 'Foto 1',
          'info2': '',
          'lat': -4.012345,
          'lon': 135.987654,
          'gps_accuracy': 14.2,
          'captured_at': '2026-12-14T04:00:00Z',
        },
        foto1Base64: 'data:image/jpeg;base64,abc',
        foto2Base64: null,
      );

      expect(withGeo['action'], 'INSERT');
      expect(withGeo['lat'], -4.012345);
      expect(withGeo['lon'], 135.987654);
      expect(withGeo['gps_accuracy'], 14.2);
      expect(withGeo['captured_at'], '2026-12-14T13:00:00+09:00');

      final invalidGeo = SyncProvider.buildInsertChangePayload(
        {
          'client_uuid': 'uuid-geo-2',
          'proyekid': 127,
          'majufreal': 45.0,
          'majukeuangan': 0.0,
          'keterangan': 'Offline tanpa fix GPS',
          'info1': 'Foto 1',
          'info2': '',
          'lat': 0.0,
          'lon': 0.0,
          'gps_accuracy': -1.0,
          'captured_at': '',
        },
        foto1Base64: 'data:image/jpeg;base64,def',
        foto2Base64: null,
      );

      expect(invalidGeo.containsKey('lat'), isFalse);
      expect(invalidGeo.containsKey('lon'), isFalse);
      expect(invalidGeo.containsKey('gps_accuracy'), isFalse);
      expect(invalidGeo.containsKey('captured_at'), isFalse);
    });
  });
}
