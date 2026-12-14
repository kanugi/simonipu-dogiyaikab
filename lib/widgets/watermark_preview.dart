import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/date_formatter.dart';
import '../data/models/foto_kendali.dart';
import 'kendali_form_helpers.dart';

/// Widget preview foto terpadu untuk Input Progres & Edit Kendali.
/// - Kotak kosong: seluruh area dapat diketuk langsung untuk membuka Kamera.
/// - Foto tersedia: ketuk gambar untuk Zoom fullscreen, dilengkapi tombol lebar Ambil Ulang & Hapus di bawah.
class WatermarkPreview extends StatelessWidget {
  final String? imagePath;
  final String? existingImageUrl;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final bool hasLocation;
  final DateTime timestamp;
  final String packageName;
  final String kegiatanName;
  final String previewTitle;
  final String removeLabel;
  final String? errorText;
  final VoidCallback onPickCamera;
  final VoidCallback? onRemove;

  const WatermarkPreview({
    super.key,
    required this.imagePath,
    this.existingImageUrl,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.hasLocation = false,
    required this.timestamp,
    required this.packageName,
    required this.kegiatanName,
    this.previewTitle = 'Pratinjau Foto Dokumentasi',
    this.removeLabel = 'Hapus',
    this.errorText,
    required this.onPickCamera,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasNewPhoto = imagePath != null && imagePath!.isNotEmpty;
    final bool hasExistingPhoto =
        !hasNewPhoto && existingImageUrl != null && existingImageUrl!.isNotEmpty;
    final bool hasAnyPhoto = hasNewPhoto || hasExistingPhoto;
    final bool hasError = errorText != null && errorText!.trim().isNotEmpty;
    final String activeSource = hasNewPhoto ? imagePath! : (existingImageUrl ?? '');

    if (!hasAnyPhoto) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: const Color(0xFF1C1C1E),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onPickCamera,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                height: 230,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: hasError ? AppColors.error : Colors.white12,
                    width: hasError ? 1.8 : 1.0,
                  ),
                ),
                child: _buildPlaceholder(),
              ),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                errorText!,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.error,
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          height: 240,
          decoration: BoxDecoration(
            color: const Color(0xFF2C2C2E),
            borderRadius: BorderRadius.circular(16),
            border: hasError
                ? Border.all(color: AppColors.error, width: 1.8)
                : null,
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                // Background Image (lokal atau URL server)
                Positioned.fill(
                  child: _buildImageContent(
                    source: activeSource,
                    isNewPhoto: hasNewPhoto,
                  ),
                ),

                // Watermark Overlay Banner (khusus pratinjau foto baru sebelum/sesudah burn)
                if (hasNewPhoto)
                  Positioned(
                    left: 12,
                    bottom: 12,
                    right: 12,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white24, width: 0.8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Brand header
                            Row(
                              children: [
                                const Icon(Icons.verified_user_rounded,
                                    color: Color(0xFF007AFF), size: 13),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'DINAS PUPR KAB. DOGIYAI  |  SIMONI PU',
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.3,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),

                            if (packageName.isNotEmpty)
                              Row(
                                children: [
                                  const Text('📦 ', style: TextStyle(fontSize: 9)),
                                  Expanded(
                                    child: Text(
                                      packageName,
                                      style: GoogleFonts.inter(
                                        color: Colors.white70,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),

                            if (kegiatanName.isNotEmpty)
                              Row(
                                children: [
                                  const Text('🔧 ', style: TextStyle(fontSize: 9)),
                                  Expanded(
                                    child: Text(
                                      kegiatanName,
                                      style: GoogleFonts.inter(
                                        color: Colors.white60,
                                        fontSize: 9.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),

                            if (imagePath != null && imagePath!.isNotEmpty)
                              Row(
                                children: [
                                  const Text('📁 ', style: TextStyle(fontSize: 9)),
                                  Expanded(
                                    child: Text(
                                      _basename(imagePath!),
                                      style: GoogleFonts.robotoMono(
                                        color: Colors.white38,
                                        fontSize: 8.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),

                            const SizedBox(height: 2),

                            Text(
                              hasLocation && latitude != null && longitude != null
                                  ? '📍 GPS: ${latitude!.toStringAsFixed(6)}, ${longitude!.toStringAsFixed(6)}  ±${accuracy?.toStringAsFixed(1) ?? '?'}m'
                                  : '📍 GPS: Tidak tersedia',
                              style: GoogleFonts.robotoMono(
                                color: hasLocation
                                    ? const Color(0xFFFFD60A)
                                    : Colors.white38,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),

                            Text(
                              '🕒 ${DateFormatter.formatFull(timestamp)}',
                              style: GoogleFonts.robotoMono(
                                color: Colors.white54,
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Hint badge ketuk untuk perbesar di pojok kanan atas
                Positioned(
                  top: 10,
                  right: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.60),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.zoom_in_rounded,
                              size: 14, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            'Perbesar',
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Seluruh area foto dapat diketuk untuk membuka preview zoom fullscreen
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => showPhotoZoomPreviewDialog(
                        context: context,
                        sourcePathOrUrl: activeSource,
                        label: previewTitle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Bar tombol aksi lebar di bawah foto (mudah diketuk di lapangan)
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPickCamera,
                icon: const Icon(Icons.camera_alt_rounded, size: 17),
                label: Text(
                  'Ambil Ulang',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryOf(context),
                  backgroundColor: AppColors.cardOf(context),
                  side: BorderSide(color: AppColors.primaryOf(context)),
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            if (onRemove != null && hasNewPhoto) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: Text(
                    removeLabel,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    backgroundColor: AppColors.errorBgOf(context),
                    side: BorderSide(color: AppColors.error.withAlpha(120)),
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              errorText!,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildImageContent({
    required String source,
    required bool isNewPhoto,
  }) {
    final bool isNetworkUrl = !isNewPhoto &&
        (source.startsWith('http://') || source.startsWith('https://'));

    if (isNetworkUrl) {
      return Image.network(
        FotoKendali.sanitizeUrl(source),
        fit: BoxFit.cover,
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return Container(
            color: const Color(0xFF1C1C1E),
            child: const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            ),
          );
        },
        errorBuilder: (ctx, err, stack) => _buildBrokenImagePlaceholder(),
      );
    }

    return Image.file(
      File(source),
      fit: BoxFit.cover,
      errorBuilder: (ctx, err, stack) => _buildBrokenImagePlaceholder(),
    );
  }

  Widget _buildBrokenImagePlaceholder() {
    return Container(
      color: Colors.grey.shade200,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined, color: Colors.grey, size: 34),
            const SizedBox(height: 6),
            Text(
              'Foto tidak dapat dimuat',
              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              color: Colors.white10,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.camera_alt_outlined,
              color: Colors.white70,
              size: 38,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Ketuk area ini untuk mengambil\nfoto dokumentasi',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  /// Extract basename dari path file
  static String _basename(String path) {
    return path.split('/').last.split('\\').last;
  }
}
