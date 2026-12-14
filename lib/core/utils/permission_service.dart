import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../widgets/feedback_dialog.dart';

class PermissionService {
  static bool _isRequestingPermission = false;

  /// Meminta izin Kamera secara eksplisit dengan dukungan penuh Android 13+ & Custom ROM.
  /// Menangani kasus user membatalkan dialog izin ("Tanyakan setiap kali" / tidak memilih)
  /// serta mencegah bentrok permintaan izin bersamaan.
  static Future<bool> requestCameraPermission(BuildContext context) async {
    if (_isRequestingPermission) return false;
    _isRequestingPermission = true;

    try {
      PermissionStatus status = await Permission.camera.status;

      if (status.isDenied) {
        status = await Permission.camera.request();
      }

      if (status.isGranted || status.isLimited) {
        return true;
      }

      if (status.isPermanentlyDenied || status.isRestricted) {
        if (context.mounted) {
          await _showPermissionDialog(
            context: context,
            title: 'Izin Kamera Dibutuhkan',
            message:
                'Aplikasi membutuhkan izin Kamera untuk mengambil foto dokumentasi kendali. '
                'Silakan aktifkan izin Kamera melalui Pengaturan Aplikasi HP Anda.',
          );
        }
        return false;
      }

      // Status `denied` (user menekan batal/kembali atau dibiarkan di "Tanyakan setiap kali")
      if (context.mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: 'Izin Kamera Belum Aktif',
          message:
              'Izin kamera belum dipilih atau dibatalkan. Untuk mengambil foto dokumentasi, '
              'pilih "Saat aplikasi digunakan" atau "Hanya kali ini" saat diminta, '
              'atau aktifkan lewat Pengaturan HP.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
      return false;
    } catch (_) {
      if (context.mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: 'Izin Kamera Belum Siap',
          message:
              'Permintaan izin kamera belum selesai atau dibatalkan. Silakan coba lagi atau periksa izin di Pengaturan HP.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
      return false;
    } finally {
      _isRequestingPermission = false;
    }
  }

  /// Dialog peringatan seragam untuk mengarahkan pengguna ke Pengaturan Aplikasi HP.
  static Future<void> _showPermissionDialog({
    required BuildContext context,
    required String title,
    required String message,
  }) async {
    final openSettings = await AppFeedbackDialog.confirm(
      context,
      title: title,
      message: message,
      confirmLabel: 'Pengaturan HP',
      cancelLabel: 'Batal',
      icon: Icons.security_rounded,
    );
    if (openSettings) {
      await openAppSettings();
    }
  }
}
