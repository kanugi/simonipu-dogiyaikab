import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_styles.dart';
import '../../../widgets/button.dart';
import '../../../widgets/card.dart';
import '../../../widgets/feedback_dialog.dart';
import '../../providers/auth_provider.dart';
import '../../providers/paket_provider.dart';
import '../../providers/sync_provider.dart';
import '../../providers/theme_provider.dart';
import '../queue/sync_queue_screen.dart';

class SettingsScreen extends StatefulWidget {
  final bool isFromBottomNav;
  const SettingsScreen({super.key, this.isFromBottomNav = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _cameraGranted = false;
  bool _locationServiceOn = true;
  LocationPermission _locationPermission = LocationPermission.denied;
  bool _checkingPermissions = true;
  bool _isRequestingPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDevicePermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDevicePermissions();
    }
  }

  Future<void> _refreshDevicePermissions() async {
    try {
      final camStatus = await Permission.camera.status;
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      final locPerm = await Geolocator.checkPermission();
      if (!mounted) return;
      setState(() {
        _cameraGranted = camStatus.isGranted;
        _locationServiceOn = serviceOn;
        _locationPermission = locPerm;
        _checkingPermissions = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _checkingPermissions = false);
      }
    }
  }

  Future<void> _handleCameraPermissionTap() async {
    if (_isRequestingPermission) return;
    _isRequestingPermission = true;

    try {
      final current = await Permission.camera.status;
      if (current.isGranted || current.isLimited) {
        if (!mounted) return;
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.success,
          title: 'Izin Kamera Aktif',
          message:
              'Akses kamera sudah aktif untuk mengambil foto dokumentasi di lapangan.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
        return;
      }

      final status = await Permission.camera.request();
      await _refreshDevicePermissions();
      if (!mounted) return;

      if (status.isGranted || status.isLimited) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.success,
          title: 'Izin Kamera Aktif',
          message: 'Kamera siap digunakan untuk mengambil foto dokumentasi.',
        );
      } else if (status.isPermanentlyDenied || status.isRestricted) {
        final open = await AppFeedbackDialog.confirm(
          context,
          title: 'Izin Kamera Diblokir',
          message:
              'Izin kamera ditolak permanen oleh perangkat. Aktifkan izin Kamera secara manual melalui Pengaturan HP.',
          confirmLabel: 'Pengaturan HP',
          cancelLabel: 'Nanti',
          icon: Icons.camera_alt_rounded,
        );
        if (open) {
          await openAppSettings();
        }
      } else {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: 'Izin Kamera Belum Dipilih',
          message:
              'Anda belum memilih izin kamera atau membatalkan pilihan. Pilih "Saat aplikasi digunakan" atau "Hanya kali ini" saat diminta, atau atur lewat Pengaturan HP.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
    } catch (_) {
      if (mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: 'Izin Kamera Belum Siap',
          message:
              'Permintaan izin kamera belum selesai atau dibatalkan. Silakan coba lagi atau periksa lewat Pengaturan HP.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
    } finally {
      _isRequestingPermission = false;
      await _refreshDevicePermissions();
    }
  }

  Future<void> _handleLocationPermissionTap() async {
    if (_isRequestingPermission) return;
    _isRequestingPermission = true;

    try {
      if (!_locationServiceOn) {
        await Geolocator.openLocationSettings();
        return;
      }

      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        final requested = await Geolocator.requestPermission();
        if (requested == LocationPermission.deniedForever && mounted) {
          final open = await AppFeedbackDialog.confirm(
            context,
            title: 'Izin Lokasi Diblokir',
            message:
                'Izin lokasi ditolak permanen. Aktifkan melalui Pengaturan HP agar koordinat GPS dapat direkam.',
            confirmLabel: 'Pengaturan HP',
            cancelLabel: 'Nanti',
            icon: Icons.location_on_rounded,
          );
          if (open) await openAppSettings();
        } else if (requested == LocationPermission.denied && mounted) {
          await AppFeedbackDialog.show(
            context,
            type: AppFeedbackType.warning,
            title: 'Izin Lokasi Belum Dipilih',
            message:
                'Izin lokasi belum diberikan atau dibatalkan. Pilih izin lokasi saat diminta agar watermark koordinat akurat.',
            buttonLabel: 'Tutup',
            secondaryLabel: 'Pengaturan HP',
            onSecondary: openAppSettings,
          );
        }
      } else if (perm == LocationPermission.deniedForever) {
        await openAppSettings();
      } else if (mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.success,
          title: 'Izin Lokasi & GPS Aktif',
          message:
              'Layanan GPS dan izin lokasi sudah aktif untuk menyematkan koordinat foto.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
    } catch (_) {
      if (mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: 'Izin Lokasi Belum Siap',
          message:
              'Gagal memeriksa izin lokasi. Anda dapat mengaturnya secara manual di Pengaturan HP.',
          buttonLabel: 'Tutup',
          secondaryLabel: 'Pengaturan HP',
          onSecondary: openAppSettings,
        );
      }
    } finally {
      _isRequestingPermission = false;
      await _refreshDevicePermissions();
    }
  }

  Future<void> _handlePrepareOfflineData(PaketProvider paketProvider) async {
    if (paketProvider.isPreparingOffline) return;
    final ok = await paketProvider.prepareOfflineData();
    if (!mounted) return;
    await AppFeedbackDialog.show(
      context,
      type: ok ? AppFeedbackType.success : AppFeedbackType.warning,
      title: ok ? 'Data Luring Diperbarui' : 'Unduhan Luring Belum Lengkap',
      message: ok
          ? 'Data luring berhasil diperbarui (${paketProvider.cachedOfflineCount}/${paketProvider.totalPackages} paket siap tanpa internet).'
          : 'Sebagian data gagal diunduh. Pastikan koneksi stabil lalu coba lagi.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final paketProvider = Provider.of<PaketProvider>(context);

    final bool locationPermGranted =
        _locationPermission == LocationPermission.always ||
        _locationPermission == LocationPermission.whileInUse;
    final bool locationReady = _locationServiceOn && locationPermGranted;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.cardOf(context),
        elevation: 0,
        automaticallyImplyLeading: !widget.isFromBottomNav,
        leading: widget.isFromBottomNav
            ? null
            : IconButton(
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textPrimaryOf(context),
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Text(
          'Pengaturan',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimaryOf(context),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Profile Header Card ──────────────────────────────────────
              IosCard(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.primaryLightOf(context),
                      child: Icon(
                        Icons.person_rounded,
                        size: 32,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            authProvider.name,
                            style: GoogleFonts.outfit(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Peran: ${authProvider.roleName}',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLightOf(context),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '@${authProvider.username}',
                                  style: GoogleFonts.robotoMono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryOf(context),
                                  ),
                                ),
                              ),
                              if (authProvider.user != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceVariantOf(context),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'ID: ${authProvider.user!.id}',
                                    style: GoogleFonts.robotoMono(
                                      fontSize: 11,
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // ── Tampilan Aplikasi (Mode Terang & Gelap) ──────────────────
              Text(
                'Tampilan Aplikasi',
                style: AppStyles.titleMedium(context),
              ),
              const SizedBox(height: 10),
              IosCard(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLightOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        AppColors.isDark(context)
                            ? Icons.dark_mode_rounded
                            : Icons.light_mode_rounded,
                        color: AppColors.primaryOf(context),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mode Tema',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          Text(
                            'Tampilan antarmuka aplikasi',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariantOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.borderOf(context),
                          width: 0.8,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<ThemeMode>(
                          value: themeProvider.themeMode,
                          isDense: true,
                          dropdownColor: AppColors.cardOf(context),
                          borderRadius: BorderRadius.circular(12),
                          icon: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: AppColors.textSecondaryOf(context),
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryOf(context),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: ThemeMode.light,
                              child: Text('Terang'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.dark,
                              child: Text('Gelap'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.system,
                              child: Text('Sistem'),
                            ),
                          ],
                          onChanged: (mode) {
                            if (mode != null) {
                              themeProvider.setThemeMode(mode);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // ── Data & Sinkronisasi Luring ───────────────────────────────
              Text(
                'Data & Sinkronisasi',
                style: AppStyles.titleMedium(context),
              ),
              const SizedBox(height: 10),
              IosCard(
                child: Column(
                  children: [
                    Consumer<SyncProvider>(
                      builder: (context, syncProv, _) {
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const SyncQueueScreen()),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.0),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: syncProv.queueCount > 0
                                        ? AppColors.warningBgOf(context)
                                        : AppColors.primaryLightOf(context),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    syncProv.queueCount > 0
                                        ? Icons.cloud_upload_rounded
                                        : Icons.cloud_done_rounded,
                                    color: syncProv.queueCount > 0
                                        ? AppColors.warning
                                        : AppColors.primaryOf(context),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Antrean Offline & Sync',
                                        style: GoogleFonts.inter(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              AppColors.textPrimaryOf(context),
                                        ),
                                      ),
                                      Text(
                                        syncProv.queueCount > 0
                                            ? '${syncProv.queueCount} laporan menunggu diunggah'
                                            : 'Semua laporan telah tersinkronisasi',
                                        style: GoogleFonts.inter(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondaryOf(
                                              context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (syncProv.queueCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${syncProv.queueCount}',
                                      style: GoogleFonts.robotoMono(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.textSecondaryOf(context),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 20),
                    Consumer<SyncProvider>(
                      builder: (context, syncProv, _) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: syncProv.autoSyncEnabled
                                      ? AppColors.successBgOf(context)
                                      : AppColors.surfaceVariantOf(context),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  syncProv.autoSyncEnabled
                                      ? Icons.sync_rounded
                                      : Icons.sync_disabled_rounded,
                                  color: syncProv.autoSyncEnabled
                                      ? AppColors.success
                                      : AppColors.textSecondaryOf(context),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sinkronisasi Otomatis',
                                      style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimaryOf(context),
                                      ),
                                    ),
                                    Text(
                                      syncProv.autoSyncEnabled
                                          ? 'Aktif • unggah otomatis saat terhubung internet'
                                          : 'Manual • unggah lewat halaman Antrean Sync',
                                      style: GoogleFonts.inter(
                                        fontSize: 11.5,
                                        color:
                                            AppColors.textSecondaryOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                value: syncProv.autoSyncEnabled,
                                activeTrackColor: AppColors.primary,
                                onChanged: (val) =>
                                    syncProv.setAutoSyncEnabled(val),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const Divider(height: 20),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: paketProvider.isPreparingOffline
                          ? null
                          : () => _handlePrepareOfflineData(paketProvider),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.infoBgOf(context),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.download_for_offline_rounded,
                                color: AppColors.info,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Unduh Data Paket Luring',
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimaryOf(context),
                                    ),
                                  ),
                                  Text(
                                    paketProvider.isPreparingOffline
                                        ? 'Mengunduh (${paketProvider.offlinePreparedCount}/${paketProvider.totalPackages} paket)...'
                                        : '${paketProvider.cachedOfflineCount}/${paketProvider.totalPackages} paket siap tanpa internet',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondaryOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (paketProvider.isPreparingOffline)
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primaryOf(context),
                                ),
                              )
                            else
                              Icon(
                                Icons.sync_rounded,
                                size: 18,
                                color: AppColors.primaryOf(context),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // ── Izin Perangkat (Kamera & Lokasi) ─────────────────────────
              Text(
                'Izin Perangkat',
                style: AppStyles.titleMedium(context),
              ),
              const SizedBox(height: 10),
              IosCard(
                child: Column(
                  children: [
                    _buildActionStatusRow(
                      context,
                      icon: Icons.camera_alt_rounded,
                      iconColor: _cameraGranted
                          ? AppColors.success
                          : AppColors.warning,
                      title: 'Izin Kamera',
                      subtitle: _checkingPermissions
                          ? 'Memeriksa status izin...'
                          : (_cameraGranted
                              ? 'Siap digunakan untuk foto dokumentasi'
                              : 'Ketuk untuk mengizinkan akses kamera'),
                      statusLabel: _checkingPermissions
                          ? '...'
                          : (_cameraGranted ? 'Aktif' : 'Belum Aktif'),
                      isOk: _cameraGranted,
                      onTap: _handleCameraPermissionTap,
                    ),
                    const Divider(height: 20),
                    _buildActionStatusRow(
                      context,
                      icon: Icons.location_on_rounded,
                      iconColor: locationReady
                          ? AppColors.success
                          : AppColors.warning,
                      title: 'Izin Lokasi & GPS',
                      subtitle: _checkingPermissions
                          ? 'Memeriksa status lokasi...'
                          : (!_locationServiceOn
                              ? 'GPS perangkat mati — ketuk untuk mengaktifkan'
                              : (locationPermGranted
                                  ? 'Siap menyematkan titik koordinat ke foto'
                                  : 'Ketuk untuk mengizinkan akses lokasi')),
                      statusLabel: _checkingPermissions
                          ? '...'
                          : (!_locationServiceOn
                              ? 'GPS Mati'
                              : (locationPermGranted ? 'Aktif' : 'Belum Aktif')),
                      isOk: locationReady,
                      onTap: _handleLocationPermissionTap,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Logout Button ────────────────────────────────────────────
              IosButton(
                label: 'Keluar',
                icon: Icons.logout_rounded,
                isDanger: true,
                onPressed: () async {
                  final syncProv =
                      Provider.of<SyncProvider>(context, listen: false);

                  // Pengaman Antrean Luring (B-06): Cegat jika masih ada antrean offline
                  if (syncProv.queueCount > 0) {
                    final openQueue = await AppFeedbackDialog.confirm(
                      context,
                      title: 'Peringatan Antrean Luring',
                      message:
                          'Terdapat ${syncProv.queueCount} laporan di Antrean Luring yang belum tersinkronisasi ke server dinas. Harap sinkronkan data terlebih dahulu sebelum keluar akun.',
                      highlightNote:
                          'PERHATIAN: Jika keluar akun sekarang, token sesi lokal akan dihapus. Anda TIDAK BISA masuk kembali di area tanpa sinyal, dan draf laporan tidak dapat diunggah sebelum login kembali.',
                      confirmLabel: 'Buka Antrean',
                      cancelLabel: 'Batal',
                      isDanger: true,
                      icon: Icons.cloud_upload_rounded,
                    );
                    if (openQueue && context.mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const SyncQueueScreen()),
                      );
                    }
                    return;
                  }

                  // Jika antrean kosong, tampilkan konfirmasi logout seragam
                  final confirmed = await AppFeedbackDialog.confirm(
                    context,
                    title: 'Konfirmasi Logout',
                    message:
                        'Semua data antrean sudah tersinkronisasi. Apakah Anda yakin ingin keluar dari akun?',
                    confirmLabel: 'Keluar',
                    cancelLabel: 'Batal',
                    isDanger: true,
                    icon: Icons.logout_rounded,
                  );
                  if (confirmed && context.mounted) {
                    Provider.of<PaketProvider>(context, listen: false)
                        .clearPackages();
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    await authProvider.logout();
                  }
                },
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  'SIMONI PU Mobile v1.0.0 • Dinas PUPR Kabupaten Dogiyai',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textMutedOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionStatusRow(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String statusLabel,
    required bool isOk,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withAlpha(30),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.textSecondaryOf(context),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isOk
                    ? AppColors.successBgOf(context)
                    : AppColors.warningBgOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                statusLabel,
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isOk ? AppColors.success : AppColors.warning,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: AppColors.textSecondaryOf(context),
            ),
          ],
        ),
      ),
    );
  }
}
