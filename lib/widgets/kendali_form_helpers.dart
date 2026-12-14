import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/currency_formatter.dart';
import '../core/utils/geo_payload_helper.dart';
import '../data/models/foto_kendali.dart';
import '../data/models/paket_pekerjaan.dart';

/// Menampilkan perbandingan nilai Lembar Progres (`paketprogres`) vs Kemajuan Kendali (`paketkendali`).
class KemajuanComparisonBanner extends StatelessWidget {
  final double realisasiProgres;
  final double kemajuanTerakhir;
  final double currentKemajuan;

  const KemajuanComparisonBanner({
    super.key,
    required this.realisasiProgres,
    required this.kemajuanTerakhir,
    required this.currentKemajuan,
  });

  @override
  Widget build(BuildContext context) {
    final bool exceedsLimit = currentKemajuan > realisasiProgres;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.backgroundOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Progres Realisasi (Maks)',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${realisasiProgres.toStringAsFixed(1)}%',
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 28, color: AppColors.borderOf(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kemajuan Terakhir (Approved)',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${kemajuanTerakhir.toStringAsFixed(1)}%',
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (exceedsLimit) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.warningBgOf(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warning.withAlpha(110)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.isDark(context)
                      ? AppColors.warning
                      : const Color(0xFFC2410C),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Melebihi batas progres realisasi (${realisasiProgres.toStringAsFixed(1)}%). Sesuaikan persentase kemajuan agar tidak melebihi batas.',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.isDark(context)
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF9A3412),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Validator seragam untuk form Input Progres & Edit Kendali.
class KendaliFormValidators {
  static String? validateKemajuan(
    String? val, {
    required double maxProgres,
  }) {
    if (val == null || val.trim().isEmpty) {
      return 'Persentase kemajuan wajib diisi';
    }
    final numVal = double.tryParse(val.trim().replaceAll(',', '.'));
    if (numVal == null || numVal < 0 || numVal > 100) {
      return 'Harus angka persentase antara 0 - 100';
    }
    if (numVal > maxProgres + 0.0001) {
      return 'Kemajuan maksimal saat ini ${maxProgres.toStringAsFixed(1)}% sesuai batas progres realisasi';
    }
    return null;
  }

  static String? validateKeuangan(
    String? val, {
    required double nilaiKontrak,
    required double sisaPlafon,
  }) {
    if (val == null || val.trim().isEmpty) {
      return 'Nominal tagihan keuangan wajib diisi (isi 0 jika tanpa tagihan)';
    }
    final cleanVal = CurrencyFormatter.parseFormatted(val);
    if (cleanVal == null || cleanVal < 0) {
      return 'Masukkan nominal yang valid (tidak boleh negatif)';
    }
    if (nilaiKontrak > 0 && cleanVal > sisaPlafon) {
      return 'Nominal melebihi sisa plafon kendali (${CurrencyFormatter.format(sisaPlafon)})';
    }
    return null;
  }

  static String? validateRequiredText(String? val, String message) {
    if (val == null || val.trim().isEmpty) {
      return message;
    }
    return null;
  }
}

/// Menampilkan ringkasan 1 baris Sisa Plafon Kendali dengan rincian yang bisa dibuka/tutup (Hide/Show).
class KendaliPlafonInfoBox extends StatefulWidget {
  final PaketPekerjaan package;
  final double sisaPlafon;
  final double pendingOfflineKeuangan;

  const KendaliPlafonInfoBox({
    super.key,
    required this.package,
    required this.sisaPlafon,
    this.pendingOfflineKeuangan = 0.0,
  });

  @override
  State<KendaliPlafonInfoBox> createState() => _KendaliPlafonInfoBoxState();
}

class _KendaliPlafonInfoBoxState extends State<KendaliPlafonInfoBox> {
  bool _expanded = false;

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
    bool bold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
              color: bold
                  ? AppColors.textPrimaryOf(context)
                  : AppColors.textSecondaryOf(context),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: GoogleFonts.robotoMono(
            fontSize: 11.5,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            color: valueColor ?? AppColors.textPrimaryOf(context),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasSisa = widget.sisaPlafon > 0;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sisa Plafon Kendali',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          CurrencyFormatter.format(widget.sisaPlafon),
                          style: GoogleFonts.robotoMono(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: hasSisa
                                ? const Color(0xFF16A34A)
                                : AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariantOf(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _expanded ? 'Tutup' : 'Rincian',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryOf(context),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: AppColors.primaryOf(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                children: [
                  const Divider(height: 10, thickness: 0.5),
                  _row(
                    context,
                    'Total Kontrak:',
                    CurrencyFormatter.format(widget.package.nilaiKontrak),
                  ),
                  const SizedBox(height: 4),
                  _row(
                    context,
                    'Progres Realisasi Keuangan:',
                    CurrencyFormatter.format(widget.package.realisasiKeuangan),
                  ),
                  const SizedBox(height: 4),
                  _row(
                    context,
                    'Telah Terbayar (Approved):',
                    CurrencyFormatter.format(widget.package.kendaliTerbayar),
                    valueColor: AppColors.primaryOf(context),
                  ),
                  const SizedBox(height: 4),
                  _row(
                    context,
                    'Tagihan Kendali (App + Pend):',
                    CurrencyFormatter.format(widget.package.kendaliTerbayarAll),
                  ),
                  if (widget.pendingOfflineKeuangan > 0) ...[
                    const SizedBox(height: 4),
                    _row(
                      context,
                      'Antrean Offline Lokal:',
                      CurrencyFormatter.format(widget.pendingOfflineKeuangan),
                      valueColor: AppColors.warning,
                    ),
                  ],
                ],
              ),
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
          ),
        ],
      ),
    );
  }
}

/// Banner pemberitahuan mode baca saja untuk role selain Surveyor & Rekanan.
class ReadOnlyRoleBanner extends StatelessWidget {
  final String roleName;

  const ReadOnlyRoleBanner({super.key, required this.roleName});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariantOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.visibility_outlined,
            size: 18,
            color: AppColors.textSecondaryOf(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mode Baca Saja ($roleName) — pengisian dan perubahan lembar kendali hanya tersedia untuk role Surveyor & Rekanan.',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: AppColors.textSecondaryOf(context),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Indikator proses burn watermark foto di background isolate.
class PhotoProcessingBanner extends StatelessWidget {
  const PhotoProcessingBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryLightOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryOf(context).withAlpha(60)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryOf(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Memproses foto & membakar watermark GPS/waktu...',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner peringatan untuk laporan kendali berstatus REJECTED beserta catatan verifikator.
class RejectedReasonBanner extends StatelessWidget {
  final String? reason;
  final String title;
  final String? actionHint;

  const RejectedReasonBanner({
    super.key,
    required this.reason,
    this.title = 'Alasan Penolakan Verifikator',
    this.actionHint,
  });

  @override
  Widget build(BuildContext context) {
    final trimmedReason = reason?.trim() ?? '';
    final displayReason = trimmedReason.isNotEmpty
        ? trimmedReason
        : 'Laporan ditolak oleh verifikator. Silakan periksa kembali foto, nilai progres/tagihan, atau catatan Anda.';
    final bool dark = AppColors.isDark(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.errorBgOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withAlpha(90)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppColors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  displayReason,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: dark
                        ? const Color(0xFFFECACA)
                        : const Color(0xFF7F1D1D),
                    height: 1.35,
                  ),
                ),
                if (actionHint != null && actionHint!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    actionHint!,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: dark
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFF991B1B),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel status GPS terpadu dengan indikator kualitas akurasi (50 m) & jarak radius Haversine (1.000 m).
class GpsStatusPanel extends StatelessWidget {
  final bool isGettingLocation;
  final bool hasLocation;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final double? packageLat;
  final double? packageLon;
  final String? statusMessage;
  final VoidCallback onRefreshPressed;

  const GpsStatusPanel({
    super.key,
    required this.isGettingLocation,
    required this.hasLocation,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.packageLat,
    required this.packageLon,
    this.statusMessage,
    required this.onRefreshPressed,
  });

  Widget _chip({
    required IconData icon,
    required String label,
    required Color textColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: textColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool validGps =
        hasLocation && GeoPayloadHelper.hasValidCoordinates(latitude, longitude);
    final bool goodAccuracy = GeoPayloadHelper.isGoodAccuracy(accuracy);
    final double? distanceMeters = GeoPayloadHelper.distanceToPackageMeters(
      packageLat: packageLat,
      packageLon: packageLon,
      gpsLat: validGps ? latitude : null,
      gpsLon: validGps ? longitude : null,
    );
    final bool hasPackageCoords =
        GeoPayloadHelper.hasValidCoordinates(packageLat, packageLon);

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: validGps
            ? AppColors.success.withAlpha(AppColors.isDark(context) ? 24 : 12)
            : AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: validGps
              ? AppColors.success.withAlpha(65)
              : AppColors.borderOf(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isGettingLocation
                    ? Icons.my_location_rounded
                    : (validGps
                        ? Icons.location_on_rounded
                        : Icons.location_off_rounded),
                size: 16,
                color: isGettingLocation
                    ? AppColors.primaryOf(context)
                    : (validGps
                        ? AppColors.success
                        : AppColors.textSecondaryOf(context)),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isGettingLocation
                          ? (validGps
                              ? 'Memperbarui titik lokasi...'
                              : 'Sedang mencari titik lokasi...')
                          : (validGps
                              ? '${latitude!.toStringAsFixed(6)}, ${longitude!.toStringAsFixed(6)}'
                              : 'Titik lokasi belum tersedia — form tetap dapat diisi'),
                      style: validGps
                          ? GoogleFonts.robotoMono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.success,
                            )
                          : GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isGettingLocation
                                  ? AppColors.primaryOf(context)
                                  : AppColors.textSecondaryOf(context),
                            ),
                    ),
                    if (!validGps &&
                        statusMessage != null &&
                        statusMessage!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        statusMessage!,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: isGettingLocation ? null : onRefreshPressed,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: AppColors.cardOf(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: AppColors.primaryOf(context).withAlpha(70),
                    ),
                  ),
                ),
                icon: isGettingLocation
                    ? SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primaryOf(context),
                        ),
                      )
                    : Icon(
                        Icons.gps_fixed_rounded,
                        size: 14,
                        color: AppColors.primaryOf(context),
                      ),
                label: Text(
                  isGettingLocation ? 'Mencari...' : 'Perbarui Lokasi',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          if (validGps) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _chip(
                  icon: goodAccuracy
                      ? Icons.check_circle_outline_rounded
                      : Icons.warning_amber_rounded,
                  label: accuracy != null
                      ? (goodAccuracy
                          ? 'Akurasi Baik (±${accuracy!.toStringAsFixed(1)} m)'
                          : 'Kurang Akurat (±${accuracy!.toStringAsFixed(0)} m > 50 m)')
                      : 'Akurasi tidak tercatat',
                  textColor: goodAccuracy
                      ? AppColors.success
                      : AppColors.warning,
                  bgColor: goodAccuracy
                      ? AppColors.successBgOf(context)
                      : AppColors.warningBgOf(context),
                  borderColor: goodAccuracy
                      ? AppColors.success.withAlpha(70)
                      : AppColors.warning.withAlpha(90),
                ),
                if (distanceMeters != null)
                  Builder(
                    builder: (_) {
                      final inRadius =
                          GeoPayloadHelper.isWithinKendaliRadius(distanceMeters);
                      final formattedDist =
                          GeoPayloadHelper.formatDistance(distanceMeters);
                      return _chip(
                        icon: inRadius
                            ? Icons.radar_rounded
                            : Icons.wrong_location_outlined,
                        label: inRadius
                            ? 'Dalam Radius ($formattedDist)'
                            : 'Di Luar Radius ($formattedDist > 1.000 m)',
                        textColor: inRadius ? AppColors.success : AppColors.error,
                        bgColor: inRadius
                            ? AppColors.successBgOf(context)
                            : AppColors.errorBgOf(context),
                        borderColor: inRadius
                            ? AppColors.success.withAlpha(70)
                            : AppColors.error.withAlpha(90),
                      );
                    },
                  )
                else if (!hasPackageCoords)
                  _chip(
                    icon: Icons.info_outline_rounded,
                    label: 'Titik paket belum diset di Web',
                    textColor: AppColors.textSecondaryOf(context),
                    bgColor: AppColors.cardOf(context),
                    borderColor: AppColors.borderOf(context),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Hasil pencarian titik lokasi untuk ditampilkan di modal progres lokasi.
class GpsModalAcquireResult {
  final bool success;
  final String? coordinates;
  final String? message;

  const GpsModalAcquireResult({
    required this.success,
    this.coordinates,
    this.message,
  });
}

/// Menampilkan modal pencarian titik lokasi dengan transisi ke status berhasil/gagal.
Future<bool> showGpsAcquireModal({
  required BuildContext context,
  required Future<GpsModalAcquireResult> Function() acquireLocation,
  bool openCameraOnSuccess = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _GpsAcquireModalDialog(
      acquireLocation: acquireLocation,
      openCameraOnSuccess: openCameraOnSuccess,
    ),
  );
  return result ?? false;
}

enum _GpsModalPhase { searching, success, failed }

class _GpsAcquireModalDialog extends StatefulWidget {
  final Future<GpsModalAcquireResult> Function() acquireLocation;
  final bool openCameraOnSuccess;

  const _GpsAcquireModalDialog({
    required this.acquireLocation,
    required this.openCameraOnSuccess,
  });

  @override
  State<_GpsAcquireModalDialog> createState() => _GpsAcquireModalDialogState();
}

class _GpsAcquireModalDialogState extends State<_GpsAcquireModalDialog> {
  _GpsModalPhase _phase = _GpsModalPhase.searching;
  String? _coordinates;
  String? _errorMessage;
  Timer? _autoCloseTimer;
  int _attemptId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAcquire());
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    super.dispose();
  }

  Future<void> _runAcquire() async {
    final int currentAttempt = ++_attemptId;
    if (mounted) {
      setState(() {
        _phase = _GpsModalPhase.searching;
        _errorMessage = null;
      });
    }

    final res = await widget.acquireLocation();
    if (!mounted || currentAttempt != _attemptId) return;

    if (res.success) {
      setState(() {
        _phase = _GpsModalPhase.success;
        _coordinates = res.coordinates;
      });
      _autoCloseTimer = Timer(const Duration(milliseconds: 950), () {
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      });
    } else {
      setState(() {
        _phase = _GpsModalPhase.failed;
        _errorMessage = res.message ??
            'Titik lokasi belum ditemukan. Pindah ke area yang lebih terbuka lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: AppColors.cardOf(context),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_phase == _GpsModalPhase.searching) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primaryLightOf(context),
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Sedang Mengambil Titik Lokasi...',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Pastikan Lokasi (GPS) aktif dan berada di area terbuka. Proses ini berjalan otomatis.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppColors.textSecondaryOf(context),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  'Sembunyikan',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ),
            ] else if (_phase == _GpsModalPhase.success) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successBgOf(context),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 36,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Berhasil Mendapatkan Titik Lokasi',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                ),
              ),
              if (_coordinates != null && _coordinates!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundOf(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Text(
                    _coordinates!,
                    style: GoogleFonts.robotoMono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                widget.openCameraOnSuccess
                    ? 'Membuka kamera untuk mengambil foto...'
                    : 'Koordinat lokasi siap disematkan ke foto.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    _autoCloseTimer?.cancel();
                    Navigator.of(context).pop(true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('OK'),
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningBgOf(context),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.location_off_rounded,
                  color: AppColors.warning,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Titik Lokasi Belum Ditemukan',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage ?? '',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppColors.textSecondaryOf(context),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondaryOf(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Tutup'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _runAcquire,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Coba Lagi'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Menjalankan proses asinkron (seperti burn watermark) sambil menampilkan modal loading agar user tidak bingung saat jeda.
Future<T> runWithWatermarkLoadingModal<T>(
  BuildContext context,
  Future<T> Function() task, {
  String title = 'Memproses Foto...',
  String subtitle = 'Sedang menyematkan watermark titik lokasi dan waktu ke foto.',
}) async {
  BuildContext? dialogCtx;
  bool finished = false;

  // Tampilkan dialog tanpa memblokir eksekusi task()
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogCtx = ctx;
        if (finished) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ctx.mounted) {
              Navigator.of(ctx).pop();
            }
          });
        }
        return PopScope(
          canPop: false,
          child: Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: AppColors.cardOf(ctx),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppColors.primaryOf(ctx),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.outfit(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimaryOf(ctx),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppColors.textSecondaryOf(ctx),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  try {
    return await task();
  } finally {
    finished = true;
    final ctx = dialogCtx;
    if (ctx != null && ctx.mounted) {
      Navigator.of(ctx).pop();
    }
  }
}

/// Membuka dialog pratinjau foto layar penuh dengan dukungan zoom in/out.
void showPhotoZoomPreviewDialog({
  required BuildContext context,
  required String sourcePathOrUrl,
  required String label,
  String info = '',
}) {
  final bool isNetworkUrl =
      sourcePathOrUrl.startsWith('http://') ||
      sourcePathOrUrl.startsWith('https://');

  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              color: Colors.black,
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                maxWidth: MediaQuery.of(ctx).size.width * 0.96,
              ),
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                panEnabled: true,
                scaleEnabled: true,
                child: isNetworkUrl
                    ? Image.network(
                        FotoKendali.sanitizeUrl(sourcePathOrUrl),
                        fit: BoxFit.contain,
                        loadingBuilder: (c, child, progress) {
                          if (progress == null) return child;
                          return const SizedBox(
                            height: 240,
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (c, e, s) => const SizedBox(
                          height: 200,
                          child: Center(
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: Colors.white54,
                              size: 48,
                            ),
                          ),
                        ),
                      )
                    : Image.file(
                        File(sourcePathOrUrl),
                        fit: BoxFit.contain,
                        errorBuilder: (c, e, s) => const SizedBox(
                          height: 200,
                          child: Center(
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: Colors.white54,
                              size: 48,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                label,
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              tooltip: 'Tutup',
            ),
          ),
          if (info.isNotEmpty)
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  info,
                  style: GoogleFonts.inter(color: Colors.white, fontSize: 12),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}



