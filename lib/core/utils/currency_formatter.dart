import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class CurrencyFormatter {
  static final NumberFormat _currencyFormatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _groupingFormatter = NumberFormat.decimalPattern(
    'id_ID',
  );

  static String format(double value) {
    return _currencyFormatter.format(value);
  }

  /// Memformat angka dengan pemisah ribuan titik tanpa prefix Rp (contoh: `10.000`).
  static String formatGrouping(num value) {
    return _groupingFormatter.format(value.round());
  }

  /// Mengurai teks nominal berpemisah ribuan titik menjadi `double?` (`10.000` -> `10000.0`).
  static double? parseFormatted(String? text) {
    if (text == null) return null;
    final cleaned = text.trim().replaceAll('.', '').replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static String formatShort(double value) {
    if (value >= 1000000000) {
      double milyar = value / 1000000000;
      return 'Rp ${milyar.toStringAsFixed(milyar.truncateToDouble() == milyar ? 0 : 2)} M';
    } else if (value >= 1000000) {
      double juta = value / 1000000;
      return 'Rp ${juta.toStringAsFixed(juta.truncateToDouble() == juta ? 0 : 1)} Jt';
    }
    return _currencyFormatter.format(value);
  }
}

/// Formatter input angka nominal dengan pemisah ribuan titik (`10000` -> `10.000`)
/// sambil menjaga posisi kursor secara proporsional.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  const ThousandsSeparatorInputFormatter();

  static String _formatDigits(String digits) {
    if (digits.isEmpty) return '';
    // Hapus nol di depan jika panjang lebih dari 1 (mis. "01" -> "1", "00" -> "0")
    String normalized = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buffer = StringBuffer();
    int count = 0;
    for (int i = normalized.length - 1; i >= 0; i--) {
      buffer.write(normalized[i]);
      count++;
      if (count % 3 == 0 && i != 0) {
        buffer.write('.');
      }
    }
    return buffer.toString().split('').reversed.join();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String rawNew = newValue.text;
    final int selectionEnd = newValue.selection.end.clamp(0, rawNew.length);

    // Hitung jumlah digit di sebelah kanan kursor untuk menjaga posisi kursor.
    int digitsFromRight = 0;
    for (int i = selectionEnd; i < rawNew.length; i++) {
      final int code = rawNew.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        digitsFromRight++;
      }
    }

    final String digitsOnly = rawNew.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final String formatted = _formatDigits(digitsOnly);

    int newCursorOffset = formatted.length;
    if (digitsFromRight > 0) {
      int seenDigits = 0;
      newCursorOffset = 0;
      for (int i = formatted.length - 1; i >= 0; i--) {
        final int code = formatted.codeUnitAt(i);
        if (code >= 48 && code <= 57) {
          seenDigits++;
          if (seenDigits == digitsFromRight) {
            newCursorOffset = i;
            break;
          }
        }
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }
}
