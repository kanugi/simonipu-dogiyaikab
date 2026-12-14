import 'package:intl/intl.dart';

class DateFormatter {
  /// Konversi waktu ke zona Waktu Indonesia Timur (WIT / UTC+9).
  static DateTime toWit(DateTime dateTime) {
    return dateTime.toUtc().add(const Duration(hours: 9));
  }

  static String formatFull(DateTime dateTime) {
    final wit = toWit(dateTime);
    return '${DateFormat('EEEE, d MMMM yyyy - HH:mm', 'id_ID').format(wit)} WIT';
  }

  static String formatDateOnly(DateTime dateTime) {
    return DateFormat('d MMMM yyyy', 'id_ID').format(toWit(dateTime));
  }

  static String formatTimeOnly(DateTime dateTime) {
    return '${DateFormat('HH:mm:ss', 'id_ID').format(toWit(dateTime))} WIT';
  }

  static String formatShortDate(DateTime dateTime) {
    return '${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(toWit(dateTime))} WIT';
  }

  /// Format seragam untuk preview UI dan burn-in watermark pada file foto (WIT).
  static String formatWatermark(DateTime dateTime) {
    return formatFull(dateTime);
  }

  /// Format ISO-8601 zona WIT (+09:00) agar valid di Geo::parseCapturedAt() backend.
  static String toWitIso8601(DateTime dateTime) {
    final wit = toWit(dateTime);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${wit.year.toString().padLeft(4, '0')}-${two(wit.month)}-${two(wit.day)}'
        'T${two(wit.hour)}:${two(wit.minute)}:${two(wit.second)}+09:00';
  }

  /// Normalisasi string timestamp (SQLite lokal / ISO lama) menjadi format WIT +09:00.
  static String? normalizeCapturedAt(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    return toWitIso8601(parsed);
  }
}
