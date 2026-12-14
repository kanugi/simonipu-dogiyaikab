import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../data/models/foto_kendali.dart';
import '../../../data/models/paket_pekerjaan.dart';
import '../../../widgets/button.dart';
import '../../../widgets/card.dart';
import '../../../widgets/feedback_dialog.dart';
// Disimpan untuk blok Informasi Koneksi API yang sedang di-comment.
// import '../../providers/auth_provider.dart';
import '../../providers/paket_provider.dart';
import '../../providers/sync_provider.dart';
import '../edit/edit_kendali_screen.dart';

class SyncQueueScreen extends StatefulWidget {
  final bool isFromBottomNav;
  const SyncQueueScreen({super.key, this.isFromBottomNav = false});

  @override
  State<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends State<SyncQueueScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<SyncProvider>(context, listen: false).loadSyncQueue();
      }
    });
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    final dt = DateTime.tryParse(dateStr);
    if (dt == null) return dateStr;
    return DateFormatter.formatShortDate(dt);
  }

  void _confirmDelete(BuildContext context, String clientUuid, String namaPaket) async {
    final confirmed = await AppFeedbackDialog.confirm(
      context,
      title: 'Hapus Antrean',
      message:
          'Apakah Anda yakin ingin menghapus laporan offline untuk "$namaPaket"? Data yang belum tersinkronisasi akan dihapus permanen.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDanger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !context.mounted) return;

    final syncProvider = Provider.of<SyncProvider>(context, listen: false);
    final ok = await syncProvider.deleteQueueItem(clientUuid);
    if (!context.mounted) return;
    await AppFeedbackDialog.show(
      context,
      type: ok ? AppFeedbackType.success : AppFeedbackType.error,
      title: ok ? 'Antrean Dihapus' : 'Gagal Menghapus',
      message: ok
          ? 'Draf laporan offline berhasil dihapus dari perangkat.'
          : 'Gagal menghapus antrean. Silakan coba lagi.',
    );
  }

  void _retrySingle(BuildContext context, String clientUuid) async {
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);
    final paketProvider = Provider.of<PaketProvider>(context, listen: false);

    final success = await syncProvider.retrySingleItem(clientUuid);
    if (!context.mounted) return;
    if (success) {
      await paketProvider.loadPackages();
      if (!context.mounted) return;
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.success,
        title: 'Sinkronisasi Berhasil',
        message: 'Data laporan berhasil dikirim dan diterima oleh server.',
      );
    } else {
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.error,
        title: 'Sinkronisasi Gagal',
        message: syncProvider.lastErrorMessage ??
            'Gagal sinkronisasi. Pastikan koneksi internet Anda stabil.',
      );
    }
  }

  void _syncAll(BuildContext context) async {
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);
    final paketProvider = Provider.of<PaketProvider>(context, listen: false);

    final success = await syncProvider.performBiDirectionalSync();
    if (!context.mounted) return;
    if (success) {
      await paketProvider.loadPackages();
      if (!context.mounted) return;
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.success,
        title: 'Sinkronisasi Selesai',
        message: 'Seluruh data antrean berhasil disinkronkan ke server.',
      );
    } else {
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.error,
        title: 'Sinkronisasi Gagal',
        message: syncProvider.lastErrorMessage ??
            'Sinkronisasi gagal. Pastikan perangkat terhubung internet.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Disimpan untuk blok Informasi Koneksi API yang sedang di-comment.
    // final authProvider = Provider.of<AuthProvider>(context);
    final syncProvider = Provider.of<SyncProvider>(context);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.cardOf(context),
        elevation: 0,
        automaticallyImplyLeading: !widget.isFromBottomNav,
        leading: widget.isFromBottomNav
            ? null
            : IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimaryOf(context)),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Text(
          'Antrean Sinkronisasi Offline',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimaryOf(context),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.primaryOf(context)),
            tooltip: 'Segarkan Antrean',
            onPressed: () => syncProvider.loadSyncQueue(),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => syncProvider.loadSyncQueue(),
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              // ── Header Status Card ─────────────────────────────────────────
              IosCard(
                color: syncProvider.queueCount > 0
                    ? AppColors.warningBgOf(context)
                    : AppColors.successBgOf(context),
                border: Border.all(
                  color: (syncProvider.queueCount > 0 ? AppColors.warning : AppColors.success).withAlpha(77),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: syncProvider.queueCount > 0 ? AppColors.warning : AppColors.success,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        syncProvider.queueCount > 0 ? Icons.cloud_upload_rounded : Icons.cloud_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            syncProvider.queueCount > 0
                                ? '${syncProvider.queueCount} Laporan Tertahan Offline'
                                : 'Semua Data Tersinkronisasi',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: syncProvider.queueCount > 0 ? AppColors.warning : AppColors.success,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            syncProvider.autoSyncEnabled
                                ? 'Mode Sinkronisasi: Otomatis saat online'
                                : 'Mode Sinkronisasi: Manual',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppColors.textSecondaryOf(context),
                            ),
                          ),
                          if (syncProvider.lastSyncTime != null && syncProvider.lastSyncTime!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Terakhir Sync: ${_formatDate(syncProvider.lastSyncTime)}',
                              style: GoogleFonts.robotoMono(
                                fontSize: 10,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Tombol Sinkronkan Semua (Jika ada antrean) ───────────────────
              if (syncProvider.queueCount > 0) ...[
                IosButton(
                  label: syncProvider.isSyncing ? 'Menyinkronkan...' : 'Sinkronkan Semua Sekarang (${syncProvider.queueCount})',
                  icon: Icons.sync_rounded,
                  isLoading: syncProvider.isSyncing,
                  onPressed: syncProvider.isSyncing ? null : () => _syncAll(context),
                ),
                const SizedBox(height: 16),
              ],

              // ── Daftar Item Antrean ─────────────────────────────────────────
              Text(
                'Daftar Antrean Kendali Offline',
                style: AppStyles.titleMedium(context),
              ),
              const SizedBox(height: 10),

              if (syncProvider.queueCount == 0)
                _buildEmptyState()
              else
                ...syncProvider.unsyncedItems.map(
                  (item) => _buildQueueItemCard(
                    context,
                    item,
                    syncProvider.isSyncing,
                    autoSyncEnabled: syncProvider.autoSyncEnabled,
                  ),
                ),

              const SizedBox(height: 24),

              // ── Info Server & Environment ──────────────────────────────────
              // SimoniCard(
              //   child: Column(
              //     crossAxisAlignment: CrossAxisAlignment.start,
              //     children: [
              //       Text(
              //         'Informasi Koneksi API',
              //         style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              //       ),
              //       const Divider(height: 16),
              //       _buildInfoRow('Endpoint API', authProvider.baseUrl),
              //       const SizedBox(height: 8),
              //       _buildInfoRow('Status Autentikasi', authProvider.isLoggedIn ? 'Aktif (Bearer Token)' : 'Belum Login'),
              //       const SizedBox(height: 8),
              //       _buildInfoRow(
              //         'Status Jaringan & Auto-Sync',
              //         syncProvider.isOnline ? 'Online (Auto-Sync Aktif)' : 'Luring (Menunggu Sinyal)',
              //       ),
              //       const SizedBox(height: 8),
              //       _buildInfoRow('Engine Sinkronisasi', 'Bi-Directional PUSH & PULL (/api/v1/sync)'),
              //     ],
              //   ),
              // ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Center(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primaryLightOf(context),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.inbox_rounded, size: 36, color: AppColors.primaryOf(context)),
            ),
            const SizedBox(height: 12),
            Text(
              'Antrean Bersih',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 4),
            // Text(
            //   'Seluruh laporan kendali telah terunggah ke database server pusat. Ketika Anda mengisi laporan tanpa internet, data akan muncul di sini.',
            //   textAlign: TextAlign.center,
            //   style: GoogleFonts.inter(
            //     fontSize: 12,
            //     color: AppColors.textSecondary,
            //     height: 1.4,
            //   ),
            // ),
          ],
        ),
      ),
    );
  }

  Widget _buildQueueItemCard(
    BuildContext context,
    Map<String, dynamic> item,
    bool isSyncingGlobal, {
    required bool autoSyncEnabled,
  }) {
    final clientUuid = item['client_uuid']?.toString() ?? '';
    final namaPaket = item['nama_paket']?.toString() ?? 'Paket #${item['proyekid']}';
    final majufreal = (item['majufreal'] is num) ? (item['majufreal'] as num).toDouble() : 0.0;
    final majukeuangan = (item['majukeuangan'] is num) ? (item['majukeuangan'] as num).toDouble() : 0.0;
    final keterangan = item['keterangan']?.toString() ?? '';
    final foto1Path = item['foto1_local_path']?.toString() ?? '';
    final foto2Path = item['foto2_local_path']?.toString() ?? '';
    final syncStatus = item['sync_status']?.toString() ?? 'pending_sync';
    final syncError = item['sync_error']?.toString();
    final createdAt = item['created_at']?.toString() ?? '';
    final int kendaliId =
        item['kendaliid'] is num ? (item['kendaliid'] as num).toInt() : 0;

    final isFailed = syncStatus == 'failed_validation';
    final isCurrentlyUploading = isSyncingGlobal && !isFailed;
    final int proyekId = item['proyekid'] is num ? (item['proyekid'] as num).toInt() : 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFailed ? AppColors.error.withAlpha(100) : AppColors.borderOf(context),
          width: isFailed ? 1.2 : 0.8,
        ),
        boxShadow: AppColors.isDark(context)
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withAlpha(10),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row Judul & Badge Status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        namaPaket,
                        style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimaryOf(context),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (createdAt.isNotEmpty || kendaliId > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (kendaliId > 0) 'Revisi Kendali #$kendaliId',
                            if (createdAt.isNotEmpty) _formatDate(createdAt),
                          ].join(' • '),
                          style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondaryOf(context)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isCurrentlyUploading
                        ? AppColors.infoBgOf(context)
                        : (isFailed ? AppColors.errorBgOf(context) : AppColors.warningBgOf(context)),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isCurrentlyUploading
                          ? AppColors.info.withAlpha(80)
                          : (isFailed ? AppColors.error.withAlpha(80) : AppColors.warning.withAlpha(80)),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCurrentlyUploading
                            ? Icons.cloud_upload_rounded
                            : (isFailed ? Icons.error_rounded : Icons.schedule_rounded),
                        size: 11,
                        color: isCurrentlyUploading
                            ? AppColors.info
                            : (isFailed ? AppColors.error : AppColors.warning),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isCurrentlyUploading
                            ? 'Sedang Mengunggah...'
                            : (isFailed ? 'Gagal Validasi' : 'Menunggu Sync'),
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isCurrentlyUploading
                              ? AppColors.info
                              : (isFailed ? AppColors.error : AppColors.warning),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Nilai Progres & Keuangan
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariantOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Kemajuan', style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondaryOf(context))),
                        Text('${majufreal.toStringAsFixed(1)}%',
                            style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primaryOf(context))),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 26, color: AppColors.borderOf(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Nominal Tagihan', style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondaryOf(context))),
                        Text(CurrencyFormatter.format(majukeuangan),
                            style: GoogleFonts.robotoMono(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimaryOf(context))),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (keterangan.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Catatan: $keterangan',
                style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondaryOf(context), fontStyle: FontStyle.italic),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            // Preview Foto Thumbnail
            const SizedBox(height: 10),
            Row(
              children: [
                if (foto1Path.isNotEmpty) _buildPhotoThumb(foto1Path, 'Foto 1'),
                const SizedBox(width: 8),
                if (foto2Path.isNotEmpty) _buildPhotoThumb(foto2Path, 'Foto 2'),
              ],
            ),

            // Pesan Error jika Gagal
            if (isFailed && syncError != null && syncError.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 14, color: AppColors.error),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        syncError,
                        style: GoogleFonts.inter(fontSize: 11, color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const Divider(height: 20),

            // Tombol Aksi (Edit, Hapus Draf, & Kirim Ulang)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.edit_rounded, size: 14, color: AppColors.primary),
                  label: Text('Edit', style: GoogleFonts.inter(fontSize: 12, color: AppColors.primary)),
                  onPressed: isSyncingGlobal ? null : () => _editQueueItem(context, item, proyekId),
                ),
                const SizedBox(width: 4),
                // Tombol Hapus
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline_rounded, size: 14, color: AppColors.error),
                  label: Text('Hapus Draf', style: GoogleFonts.inter(fontSize: 12, color: AppColors.error)),
                  onPressed: isSyncingGlobal ? null : () => _confirmDelete(context, clientUuid, namaPaket),
                ),
                // Tombol Kirim Ulang (hanya tampil jika gagal validasi atau mode sinkronisasi Manual)
                if (isFailed || !autoSyncEnabled) ...[
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 14),
                    label: Text('Kirim Ulang', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: isSyncingGlobal ? null : () => _retrySingle(context, clientUuid),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editQueueItem(
    BuildContext context,
    Map<String, dynamic> item,
    int proyekId,
  ) async {
    final paketProvider = Provider.of<PaketProvider>(context, listen: false);
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);
    final PaketPekerjaan pkg =
        (await paketProvider.getPaketDetail(proyekId)) ??
        PaketPekerjaan(
          id: proyekId,
          kodePaket: 'PKT-$proyekId',
          namaPaket: item['nama_paket']?.toString() ?? 'Paket #$proyekId',
          tahunAnggaran: '',
          nilaiKontrak: 0,
          rekanan: '',
          kegiatan: '',
          bidang: '',
        );

    final kendaliItem = FotoKendali.fromLocalMap(item);
    if (!context.mounted) return;
    final updated = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditKendaliScreen(
          package: pkg,
          kendaliItem: kendaliItem,
        ),
      ),
    );
    if (updated == true) {
      await syncProvider.loadSyncQueue();
    }
  }

  Widget _buildPhotoThumb(String filePath, String label) {
    final bool isNetwork =
        filePath.startsWith('http://') || filePath.startsWith('https://');
    final file = File(filePath);
    final exists = !isNetwork && file.existsSync();

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 64,
        height: 64,
        color: AppColors.surfaceVariantOf(context),
        child: exists
            ? Image.file(file, fit: BoxFit.cover)
            : (isNetwork
                ? Image.network(
                    filePath,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Center(
                      child: Text(
                        label,
                        style: GoogleFonts.inter(
                            fontSize: 9,
                            color: AppColors.textSecondaryOf(context)),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      label,
                      style: GoogleFonts.inter(
                          fontSize: 9,
                          color: AppColors.textSecondaryOf(context)),
                    ),
                  )),
      ),
    );
  }

  // Disimpan untuk blok Informasi Koneksi API yang sedang di-comment.
  // Widget _buildInfoRow(String label, String value) {
  //   return Row(
  //     mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //     children: [
  //       Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
  //       Flexible(
  //         child: Text(
  //           value,
  //           style: GoogleFonts.robotoMono(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
  //           overflow: TextOverflow.ellipsis,
  //         ),
  //       ),
  //     ],
  //   );
  // }
}
