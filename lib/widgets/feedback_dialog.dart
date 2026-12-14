import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/app_colors.dart';

/// Tipe respons visual untuk dialog feedback seragam di seluruh aplikasi.
enum AppFeedbackType {
  success,
  error,
  warning,
  info,
}

/// Komponen dialog standar (Sukses, Gagal, Peringatan, Info, dan Konfirmasi)
/// agar seluruh popup aplikasi tampil konsisten dan mendukung mode terang/gelap.
class AppFeedbackDialog {
  static _FeedbackStyle _styleFor(BuildContext context, AppFeedbackType type) {
    switch (type) {
      case AppFeedbackType.success:
        return _FeedbackStyle(
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          bgColor: AppColors.successBgOf(context),
          defaultActionColor: AppColors.success,
        );
      case AppFeedbackType.error:
        return _FeedbackStyle(
          icon: Icons.error_outline_rounded,
          color: AppColors.error,
          bgColor: AppColors.errorBgOf(context),
          defaultActionColor: AppColors.primary,
        );
      case AppFeedbackType.warning:
        return _FeedbackStyle(
          icon: Icons.warning_amber_rounded,
          color: AppColors.warning,
          bgColor: AppColors.warningBgOf(context),
          defaultActionColor: AppColors.warning,
        );
      case AppFeedbackType.info:
        return _FeedbackStyle(
          icon: Icons.info_outline_rounded,
          color: AppColors.info,
          bgColor: AppColors.infoBgOf(context),
          defaultActionColor: AppColors.primary,
        );
    }
  }

  /// Menampilkan dialog feedback standar untuk hasil aksi (berhasil, gagal, peringatan, info).
  static Future<void> show(
    BuildContext context, {
    required AppFeedbackType type,
    required String title,
    required String message,
    String buttonLabel = 'OK',
    VoidCallback? onOk,
    String? secondaryLabel,
    VoidCallback? onSecondary,
    bool barrierDismissible = true,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx) {
        final style = _styleFor(ctx, type);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: AppColors.cardOf(ctx),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
          contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: style.bgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(style.icon, color: style.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimaryOf(ctx),
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppColors.textSecondaryOf(ctx),
              height: 1.45,
            ),
          ),
          actions: [
            if (secondaryLabel != null)
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onSecondary?.call();
                },
                child: Text(
                  secondaryLabel,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondaryOf(ctx),
                  ),
                ),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: style.defaultActionColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                onOk?.call();
              },
              child: Text(
                buttonLabel,
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Menampilkan dialog konfirmasi dua tombol seragam dan mengembalikan `true` jika disetujui.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Ya',
    String cancelLabel = 'Batal',
    bool isDanger = false,
    IconData? icon,
    String? highlightNote,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final Color accent = isDanger ? AppColors.error : AppColors.primaryOf(ctx);
        final Color bg = isDanger
            ? AppColors.errorBgOf(ctx)
            : AppColors.primaryLightOf(ctx);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: AppColors.cardOf(ctx),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
          contentPadding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon ??
                      (isDanger
                          ? Icons.warning_amber_rounded
                          : Icons.help_outline_rounded),
                  color: accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimaryOf(ctx),
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.textSecondaryOf(ctx),
                  height: 1.45,
                ),
              ),
              if (highlightNote != null && highlightNote.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDanger
                        ? AppColors.errorBgOf(ctx)
                        : AppColors.warningBgOf(ctx),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (isDanger ? AppColors.error : AppColors.warning)
                          .withAlpha(90),
                    ),
                  ),
                  child: Text(
                    highlightNote,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: isDanger ? AppColors.error : AppColors.warning,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                cancelLabel,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondaryOf(ctx),
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: isDanger ? AppColors.error : AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                confirmLabel,
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}

class _FeedbackStyle {
  final IconData icon;
  final Color color;
  final Color bgColor;
  final Color defaultActionColor;

  const _FeedbackStyle({
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.defaultActionColor,
  });
}
