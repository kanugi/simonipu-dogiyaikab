import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'date_formatter.dart';

/// Hasil dari operasi geotagging.
class GeotagResult {
  final String path;
  final bool hasLocation;
  final String? error;

  const GeotagResult({
    required this.path,
    required this.hasLocation,
    this.error,
  });

  bool get isSuccess => error == null;
}

class _WatermarkWorkerOutput {
  final String outPath;
  final int width;
  final int height;
  final int sizeKb;

  const _WatermarkWorkerOutput({
    required this.outPath,
    required this.width,
    required this.height,
    required this.sizeKb,
  });
}

/// Service untuk membakar watermark geotagging langsung ke piksel foto di background isolate.
class GeotaggingService {
  static const int _maxSidePx = 1280;
  static const int _maxSizeBytes = 220 * 1024;

  /// Membakar watermark geotag + waktu WIT secara non-blocking di [Isolate.run].
  static Future<GeotagResult> burnWatermark({
    required String imagePath,
    required String packageName,
    required String kegiatanName,
    required DateTime timestamp,
    double? latitude,
    double? longitude,
    double? accuracy,
  }) async {
    final bool hasLocation = latitude != null && longitude != null;
    final String timeStr = DateFormatter.formatWatermark(timestamp);
    final String gpsStr = hasLocation
        ? 'GPS: ${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)} (±${accuracy?.toStringAsFixed(1) ?? '?'}m)'
        : 'GPS: Tidak tersedia';

    final Directory tempDir = await getTemporaryDirectory();
    final String outFilename = 'wm_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final String outPath = p.join(tempDir.path, outFilename);

    debugPrint('=== GeotaggingService.burnWatermark (Isolate) ===');
    debugPrint('Input path  : $imagePath');
    debugPrint('hasLocation : $hasLocation');

    final output = await Isolate.run(
      () => _burnWatermarkWorker(
        imagePath: imagePath,
        outPath: outPath,
        packageName: packageName,
        kegiatanName: kegiatanName,
        gpsStr: gpsStr,
        timeStr: timeStr,
        hasLocation: hasLocation,
      ),
    );

    debugPrint(
      'Output path : ${output.outPath} (${output.width}x${output.height}, ${output.sizeKb} KB)',
    );
    return GeotagResult(path: output.outPath, hasLocation: hasLocation);
  }

  /// Kompresi pengaman apabila burn watermark gagal agar ukuran foto tetap aman untuk upload/sync.
  static Future<String> ensureSafeUploadSize(String imagePath) async {
    final file = File(imagePath);
    if (!file.existsSync()) return imagePath;
    final len = await file.length();
    if (len <= 500 * 1024) return imagePath;

    final Directory tempDir = await getTemporaryDirectory();
    final String outPath = p.join(
      tempDir.path,
      'cmp_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    try {
      return await Isolate.run(() {
        final bytes = File(imagePath).readAsBytesSync();
        img.Image? decoded = img.decodeImage(bytes);
        if (decoded == null) return imagePath;
        decoded = img.bakeOrientation(decoded);
        if (decoded.width > _maxSidePx || decoded.height > _maxSidePx) {
          decoded = decoded.width > decoded.height
              ? img.copyResize(decoded, width: _maxSidePx)
              : img.copyResize(decoded, height: _maxSidePx);
        }
        final encoded = _encodeUnderLimit(decoded);
        File(outPath).writeAsBytesSync(encoded, flush: true);
        return outPath;
      });
    } catch (_) {
      return imagePath;
    }
  }

  static _WatermarkWorkerOutput _burnWatermarkWorker({
    required String imagePath,
    required String outPath,
    required String packageName,
    required String kegiatanName,
    required String gpsStr,
    required String timeStr,
    required bool hasLocation,
  }) {
    final File originalFile = File(imagePath);
    if (!originalFile.existsSync()) {
      throw Exception('File foto tidak ditemukan: $imagePath');
    }

    final Uint8List originalBytes = originalFile.readAsBytesSync();
    if (originalBytes.isEmpty) {
      throw Exception('File foto kosong: $imagePath');
    }

    img.Image? image = img.decodeImage(originalBytes);
    if (image == null) {
      throw Exception(
        'Gagal decode gambar. Format tidak didukung atau file rusak: $imagePath',
      );
    }

    image = img.bakeOrientation(image);

    if (image.width > _maxSidePx || image.height > _maxSidePx) {
      image = image.width > image.height
          ? img.copyResize(image, width: _maxSidePx)
          : img.copyResize(image, height: _maxSidePx);
    }

    _renderWatermark(
      image: image,
      packageName: packageName,
      kegiatanName: kegiatanName,
      gpsStr: gpsStr,
      timeStr: timeStr,
      hasLocation: hasLocation,
    );

    final Uint8List outputBytes = _encodeUnderLimit(image);
    final File outFile = File(outPath);
    outFile.writeAsBytesSync(outputBytes, flush: true);

    if (!outFile.existsSync() || outFile.lengthSync() == 0) {
      throw Exception('Gagal menyimpan foto ber-watermark ke: $outPath');
    }

    return _WatermarkWorkerOutput(
      outPath: outPath,
      width: image.width,
      height: image.height,
      sizeKb: (outputBytes.length / 1024).round(),
    );
  }

  static Uint8List _encodeUnderLimit(img.Image image) {
    var current = image;
    int quality = 78;
    Uint8List outputBytes = img.encodeJpg(current, quality: quality);

    while (outputBytes.length > _maxSizeBytes && quality > 38) {
      quality -= 10;
      outputBytes = img.encodeJpg(current, quality: quality);
    }

    if (outputBytes.length > _maxSizeBytes) {
      final int newWidth = (current.width * 0.8).toInt();
      current = img.copyResize(current, width: newWidth);
      outputBytes = img.encodeJpg(current, quality: 68);
    }

    return outputBytes;
  }

  static void _renderWatermark({
    required img.Image image,
    required String packageName,
    required String kegiatanName,
    required String gpsStr,
    required String timeStr,
    required bool hasLocation,
  }) {
    final colorWhite = img.ColorRgba8(255, 255, 255, 255);
    final colorYellow = img.ColorRgba8(255, 214, 10, 255);
    final colorGrey = img.ColorRgba8(225, 228, 232, 255);
    final colorBg = img.ColorRgba8(0, 0, 0, 195);
    final colorBlueLine = img.ColorRgba8(0, 122, 255, 255);
    final colorGreen = img.ColorRgba8(52, 199, 89, 255);

    final int imgW = image.width;
    final int imgH = image.height;

    final bool useLargeFont = imgW >= 680;
    final font = useLargeFont ? img.arial24 : img.arial14;
    final int lineH = useLargeFont ? 27 : 16;
    final int pad = useLargeFont ? 14 : 9;
    final int approxCharPx = useLargeFont ? 13 : 8;

    const int numLines = 5;
    final int bannerH = numLines * lineH + pad * 2;
    final int margin = useLargeFont ? 14 : 10;
    final int bannerTop = math.max(0, imgH - bannerH - margin);
    final int bannerLeft = margin;
    final int bannerRight = imgW - margin;
    final int bannerWidth = bannerRight - bannerLeft;

    final int maxChars =
        ((bannerWidth - pad * 2 - 12) / approxCharPx).floor().clamp(28, 78);
    final String truncatedPkg = _truncate(packageName, math.max(16, maxChars - 7));
    final String truncatedKeg = _truncate(kegiatanName, math.max(16, maxChars - 10));

    _blendRect(
      image,
      x1: bannerLeft,
      y1: bannerTop,
      x2: bannerRight,
      y2: imgH - margin,
      color: colorBg,
    );

    _blendRect(
      image,
      x1: bannerLeft,
      y1: bannerTop,
      x2: bannerLeft + (useLargeFont ? 5 : 3),
      y2: imgH - margin,
      color: colorBlueLine,
    );

    _blendRect(
      image,
      x1: bannerLeft + pad,
      y1: bannerTop + lineH + pad - 2,
      x2: bannerLeft + (bannerWidth * 0.72).toInt(),
      y2: bannerTop + lineH + pad - 1,
      color: img.ColorRgba8(255, 255, 255, 70),
    );

    final int tx = bannerLeft + pad + (useLargeFont ? 4 : 2);
    int ty = bannerTop + pad;

    img.drawString(
      image,
      'DINAS PUPR KAB. DOGIYAI | SIMONI PU',
      font: font,
      x: tx,
      y: ty,
      color: colorWhite,
    );
    ty += lineH;

    img.drawString(
      image,
      'PAKET: $truncatedPkg',
      font: font,
      x: tx,
      y: ty,
      color: colorWhite,
    );
    ty += lineH;

    img.drawString(
      image,
      'KEGIATAN: $truncatedKeg',
      font: font,
      x: tx,
      y: ty,
      color: colorGrey,
    );
    ty += lineH;

    img.drawString(
      image,
      gpsStr,
      font: font,
      x: tx,
      y: ty,
      color: hasLocation ? colorYellow : colorGrey,
    );
    ty += lineH;

    img.drawString(
      image,
      'WAKTU: $timeStr',
      font: font,
      x: tx,
      y: ty,
      color: colorGrey,
    );

    if (hasLocation) {
      final int badgeW = useLargeFont ? 64 : 38;
      final int badgeH = useLargeFont ? 24 : 14;
      final int badgeX = bannerRight - badgeW - (useLargeFont ? 10 : 5);
      final int badgeY = bannerTop + (useLargeFont ? 10 : 5);
      _blendRect(
        image,
        x1: badgeX,
        y1: badgeY,
        x2: badgeX + badgeW,
        y2: badgeY + badgeH,
        color: colorGreen,
      );
      img.drawString(
        image,
        ' GPS ',
        font: font,
        x: badgeX + (useLargeFont ? 4 : 2),
        y: badgeY + (useLargeFont ? 1 : 0),
        color: colorWhite,
      );
    }
  }

  static void _blendRect(
    img.Image image, {
    required int x1,
    required int y1,
    required int x2,
    required int y2,
    required img.Color color,
  }) {
    final int left = math.min(x1, x2).clamp(0, image.width - 1);
    final int top = math.min(y1, y2).clamp(0, image.height - 1);
    final int right = math.max(x1, x2).clamp(0, image.width - 1);
    final int bottom = math.max(y1, y2).clamp(0, image.height - 1);
    final double alpha = color.a.toDouble() / 255.0;

    for (int y = top; y <= bottom; y++) {
      for (int x = left; x <= right; x++) {
        final existing = image.getPixel(x, y);
        final int r = (color.r * alpha + existing.r * (1 - alpha)).round();
        final int g = (color.g * alpha + existing.g * (1 - alpha)).round();
        final int b = (color.b * alpha + existing.b * (1 - alpha)).round();
        image.setPixelRgba(x, y, r, g, b, 255);
      }
    }
  }

  static String _truncate(String text, int max) {
    if (text.length <= max) return text;
    return '${text.substring(0, math.max(0, max - 3))}...';
  }
}
