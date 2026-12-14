import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/foto_kendali.dart';
import '../../../data/models/paket_pekerjaan.dart';
import '../../../widgets/card.dart';
import '../../../widgets/feedback_dialog.dart';
import '../../../widgets/kendali_form_helpers.dart';
import '../../../widgets/status_badge.dart';
import '../../providers/auth_provider.dart';
import '../../providers/paket_provider.dart';
import '../../providers/sync_provider.dart';
import '../edit/edit_kendali_screen.dart';
import '../input/input_progres_screen.dart';

class PackageDetailScreen extends StatefulWidget {
  final int packageIdInt;
  final PaketPekerjaan? initialPackage;

  const PackageDetailScreen({
    super.key,
    required this.packageIdInt,
    this.initialPackage,
  });

  @override
  State<PackageDetailScreen> createState() => _PackageDetailScreenState();
}

class _PackageDetailScreenState extends State<PackageDetailScreen> {
  late Future<PaketPekerjaan?> _detailFuture;
  late Future<List<FotoKendali>> _fotoHistoryFuture;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    final paketProvider = Provider.of<PaketProvider>(context, listen: false);
    _detailFuture = paketProvider.getPaketDetail(widget.packageIdInt);
    _fotoHistoryFuture = paketProvider.getPaketFotoHistory(widget.packageIdInt);
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final bool canWrite = authProvider.canWrite;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.cardOf(context),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimaryOf(context)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Detail Paket & Riwayat Kendali',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimaryOf(context),
          ),
        ),
        actions: [
          Consumer<SyncProvider>(
            builder: (context, syncProv, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: syncProv.isSyncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                          )
                        : const Icon(Icons.refresh_rounded, color: AppColors.primary),
                    tooltip: canWrite
                        ? 'Sinkronkan Data Offline'
                        : 'Muat Ulang Data Paket',
                    onPressed: (canWrite && syncProv.isSyncing)
                        ? null
                        : () async {
                            if (canWrite) {
                              await syncProv.performBiDirectionalSync();
                            }
                            if (mounted) {
                              setState(() {
                                _loadData();
                              });
                            }
                          },
                  ),
                  if (canWrite && syncProv.queueCount > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.warning,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${syncProv.queueCount}',
                          style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<PaketPekerjaan?>(
          initialData: widget.initialPackage,
          future: _detailFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: AppColors.primary));
            }

            final package = snapshot.data;
            if (package == null) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 48,
                      color: AppColors.warning,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Detail Paket Tidak Ditemukan',
                      style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () => setState(() => _loadData()),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              );
            }

            return Stack(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isLandscapeSplit =
                        MediaQuery.of(context).orientation ==
                            Orientation.landscape &&
                        constraints.maxWidth >= 600;

                    if (isLandscapeSplit) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 4,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.only(bottom: 24.0),
                                child: _buildPackageSummarySection(
                                  package,
                                  authProvider,
                                  canWrite,
                                  labelWidth:
                                      constraints.maxWidth < 860 ? 115 : 132,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Foto Dokumentasi Lembar Kendali',
                                    style: AppStyles.titleMedium(context),
                                  ),
                                  const SizedBox(height: 12),
                                  Expanded(
                                    child: _buildKendaliHistoryFuture(
                                      package,
                                      canWrite,
                                      isSplitPane: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildPackageSummarySection(
                            package,
                            authProvider,
                            canWrite,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Foto Dokumentasi Lembar Kendali',
                            style: AppStyles.titleMedium(context),
                          ),
                          const SizedBox(height: 12),
                          _buildKendaliHistoryFuture(
                            package,
                            canWrite,
                            isSplitPane: false,
                          ),
                          SizedBox(height: canWrite ? 80 : 24),
                        ],
                      ),
                    );
                  },
                ),

                // FAB Input Progres (khusus role Surveyor & Rekanan)
                if (canWrite)
                  Positioned(
                    bottom: 20,
                    right: 16,
                    child: FloatingActionButton.extended(
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => InputProgresScreen(package: package),
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            _loadData();
                          });
                        }
                      },
                      backgroundColor: AppColors.accent,
                      icon: const Icon(Icons.add_task_rounded, color: Colors.white),
                      label: Text(
                        'Input Progres',
                        style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showZoomablePhotoDialog({
    required String url,
    required String label,
    required String info,
  }) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => _PhotoZoomDialog(
        url: url,
        label: label,
        info: info,
      ),
    );
  }

  /// Helper widget untuk render foto per item beserta label & deskripsi infonya
  Widget _buildPhotoCard({
    required String url,
    required String label,
    required String info,
  }) {
    final bool isNetworkUrl = url.startsWith('http://') || url.startsWith('https://');
    final bool isLocalFile = !isNetworkUrl && url.isNotEmpty && File(url).existsSync();

    return Material(
      color: AppColors.surfaceVariantOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: url.isNotEmpty
            ? () => _showZoomablePhotoDialog(url: url, label: label, info: info)
            : null,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                child: Stack(
                  children: [
                    if (isLocalFile)
                      Image.file(
                        File(url),
                        height: 130,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => Container(
                          height: 130,
                          color: Colors.grey.shade200,
                          child: const Center(
                            child: Icon(Icons.image_outlined, color: Colors.grey, size: 30),
                          ),
                        ),
                      )
                    else
                      Image.network(
                        FotoKendali.sanitizeUrl(url),
                        height: 130,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => Container(
                          height: 130,
                          color: Colors.grey.shade200,
                          child: const Center(
                            child: Icon(Icons.image_outlined, color: Colors.grey, size: 30),
                          ),
                        ),
                        loadingBuilder: (ctx, child, progress) {
                          if (progress == null) return child;
                          return Container(
                            height: 130,
                            color: Colors.grey.shade100,
                            child: const Center(
                              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)),
                            ),
                          );
                        },
                      ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          label,
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (url.isNotEmpty)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.zoom_in_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: AppColors.textSecondaryOf(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        info.isNotEmpty ? info : 'Tanpa Keterangan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: info.isNotEmpty
                              ? AppColors.textPrimaryOf(context)
                              : AppColors.textSecondaryOf(context),
                        ),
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
  }

  Widget _buildFinancialMetricPanel({
    required String title,
    required Color accentColor,
    required String primaryLabel,
    required String primaryValue,
    required String secondaryLabel,
    required String secondaryValue,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.backgroundOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withAlpha(55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            primaryLabel,
            style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondaryOf(context)),
          ),
          Text(
            primaryValue,
            style: GoogleFonts.robotoMono(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimaryOf(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          Text(
            secondaryLabel,
            style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondaryOf(context)),
          ),
          Text(
            secondaryValue,
            style: GoogleFonts.robotoMono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondaryOf(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildPackageSummarySection(
    PaketPekerjaan package,
    AuthProvider authProvider,
    bool canWrite, {
    double labelWidth = 140,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IosCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatusBadge(
                    isSynced: true,
                    customLabel: package.bidang.toUpperCase(),
                    customColor: AppColors.primaryOf(context),
                    customBgColor: AppColors.primaryLightOf(context),
                  ),
                  if (package.kodePaket.isNotEmpty)
                    Text(
                      package.kodePaket,
                      style: GoogleFonts.robotoMono(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                package.namaPaket,
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              if (package.rekanan.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  package.rekanan,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Key Values Table
              _buildInfoRow('Tahun Anggaran', package.tahunAnggaran, labelWidth: labelWidth),
              const SizedBox(height: 8),
              _buildInfoRow('Kegiatan', package.kegiatan.isNotEmpty ? package.kegiatan : '-', labelWidth: labelWidth),
              const SizedBox(height: 8),
              _buildInfoRow('Nilai Kontrak', CurrencyFormatter.format(package.nilaiKontrak), labelWidth: labelWidth),
              const SizedBox(height: 8),
              _buildInfoRow('Biaya', CurrencyFormatter.format(package.biaya ?? package.nilaiKontrak), labelWidth: labelWidth),
              const SizedBox(height: 8),
              _buildInfoRow('Lokasi', package.lokasi ?? '-', labelWidth: labelWidth),
              if (package.tglKontrak != null) ...[
                const SizedBox(height: 8),
                _buildInfoRow('Tgl Kontrak', '${package.tglKontrak} s/d ${package.batasKontrak ?? '-'}', labelWidth: labelWidth),
              ],
              const SizedBox(height: 14),

              // Dual Financial Summary: Lembar Progres vs Lembar Kendali
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _buildFinancialMetricPanel(
                      title: 'Lembar Progres',
                      accentColor: AppColors.primary,
                      primaryLabel: 'Realisasi Keuangan',
                      primaryValue: CurrencyFormatter.format(package.realisasiKeuangan),
                      secondaryLabel: 'Sisa Keuangan',
                      secondaryValue: CurrencyFormatter.format(package.effectiveSisaKeuangan),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildFinancialMetricPanel(
                      title: 'Kendali (Approved)',
                      accentColor: AppColors.success,
                      primaryLabel: 'Telah Terbayar',
                      primaryValue: CurrencyFormatter.format(package.kendaliTerbayar),
                      secondaryLabel: 'Sisa Dana Kendali',
                      secondaryValue: CurrencyFormatter.format(package.sisaDanaKendali),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Physical Progress Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Progres Realisasi (Lembar Progres)',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondaryOf(context),
                      ),
                    ),
                  ),
                  Text(
                    '${package.realisasiProgres.toStringAsFixed(1)}%',
                    style: GoogleFonts.outfit(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: package.realisasiProgres >= 50
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (package.realisasiProgres / 100).clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: AppColors.surfaceVariantOf(context),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    package.realisasiProgres >= 50
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.primaryLightOf(context).withAlpha(140),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Kemajuan Terakhir (Kendali Approved)',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${package.kemajuanTerakhir.toStringAsFixed(1)}%',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!canWrite) ...[
          const SizedBox(height: 12),
          ReadOnlyRoleBanner(roleName: authProvider.roleName),
        ],
      ],
    );
  }

  Widget _buildKendaliHistoryFuture(
    PaketPekerjaan package,
    bool canWrite, {
    required bool isSplitPane,
  }) {
    return FutureBuilder<List<FotoKendali>>(
      future: _fotoHistoryFuture,
      builder: (context, fotoSnapshot) {
        if (fotoSnapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          );
        }

        if (fotoSnapshot.hasError) {
          final errorBox = Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.cardOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.info_outline_rounded,
                      color: AppColors.warning, size: 32),
                  const SizedBox(height: 8),
                  Text(
                    'Gagal memuat foto: ${fotoSnapshot.error}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
          );
          return isSplitPane
              ? Align(alignment: Alignment.topCenter, child: errorBox)
              : errorBox;
        }

        final fotoList = fotoSnapshot.data ?? [];
        if (fotoList.isEmpty) {
          final emptyBox = Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.cardOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Center(
              child: Text(
                'Belum ada foto lembar kendali untuk paket ini.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
          );
          return isSplitPane
              ? Align(alignment: Alignment.topCenter, child: emptyBox)
              : emptyBox;
        }

        return ListView.builder(
          shrinkWrap: !isSplitPane,
          physics: isSplitPane
              ? const AlwaysScrollableScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: isSplitPane
              ? EdgeInsets.only(bottom: canWrite ? 88 : 24)
              : EdgeInsets.zero,
          itemCount: fotoList.length,
          itemBuilder: (context, index) => _buildKendaliItemCard(
            package: package,
            item: fotoList[index],
            canWrite: canWrite,
          ),
        );
      },
    );
  }

  Widget _buildKendaliItemCard({
    required PaketPekerjaan package,
    required FotoKendali item,
    required bool canWrite,
  }) {
    final statusLower = item.status.trim().toLowerCase();
    final bool isPending = statusLower == 'pending' ||
        statusLower == 'draft' ||
        statusLower == 'menunggu';
    final bool isApproved = statusLower == 'approved' ||
        statusLower == 'verified' ||
        statusLower == 'terverifikasi';
    final bool isRejected =
        statusLower == 'rejected' || statusLower == 'ditolak';

    Color badgeBgColor;
    Color badgeTextColor;
    String displayStatus;

    if (isApproved) {
      badgeBgColor = AppColors.successBgOf(context);
      badgeTextColor = AppColors.success;
      displayStatus = 'APPROVED';
    } else if (isRejected) {
      badgeBgColor = AppColors.errorBgOf(context);
      badgeTextColor = AppColors.error;
      displayStatus = 'REJECTED';
    } else {
      badgeBgColor = AppColors.warningBgOf(context);
      badgeTextColor = AppColors.warning;
      displayStatus =
          item.status.isNotEmpty ? item.status.toUpperCase() : 'PENDING';
    }

    return IosCard(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Kendali ID, Edit/Delete Action Buttons, & Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item.kendaliId > 0
                    ? 'Kendali #${item.kendaliId}'
                    : (item.syncStatus == 'failed_validation'
                        ? 'Draft (Gagal Validasi)'
                        : 'Draft Kendali (Offline)'),
                style: GoogleFonts.robotoMono(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: item.kendaliId > 0
                      ? AppColors.primary
                      : (item.syncStatus == 'failed_validation'
                          ? AppColors.error
                          : const Color(0xFFD97706)),
                ),
              ),
              Row(
                children: [
                  // Aksi untuk data resmi server
                  if (canWrite && item.kendaliId > 0) ...[
                    if ((isPending || isRejected) && item.canEdit) ...[
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () async {
                            final updated = await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => EditKendaliScreen(
                                  package: package,
                                  kendaliItem: item,
                                ),
                              ),
                            );
                            if (updated == true && mounted) {
                              setState(() {
                                _loadData();
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withAlpha(20),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.edit_rounded,
                                    size: 12, color: AppColors.primary),
                                const SizedBox(width: 4),
                                Text(
                                  'Edit',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (isPending && item.canDelete) ...[
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => _confirmDeleteKendali(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.error.withAlpha(20),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.delete_outline_rounded,
                                    size: 12, color: AppColors.error),
                                const SizedBox(width: 4),
                                Text(
                                  'Hapus',
                                  style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ] else if (canWrite) ...[
                    // Aksi untuk draft lokal (Offline): Edit & Hapus Draf
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () async {
                          final updated = await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => EditKendaliScreen(
                                package: package,
                                kendaliItem: item,
                              ),
                            ),
                          );
                          if (updated == true && mounted) {
                            setState(() {
                              _loadData();
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withAlpha(20),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.edit_rounded,
                                  size: 12, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Text(
                                'Edit',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final syncProv =
                              Provider.of<SyncProvider>(context, listen: false);
                          final ok =
                              await syncProv.deleteQueueItem(item.clientUuid);
                          if (mounted) {
                            setState(() {
                              _loadData();
                            });
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(ok
                                    ? 'Draf lokal berhasil dihapus.'
                                    : 'Gagal menghapus draf.'),
                                backgroundColor:
                                    ok ? AppColors.success : AppColors.error,
                              ),
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.error.withAlpha(20),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.delete_outline_rounded,
                                  size: 12, color: AppColors.error),
                              const SizedBox(width: 4),
                              Text(
                                'Hapus Draf',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeBgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      displayStatus,
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryLightOf(context),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Kemajuan: ${item.majufreal.toStringAsFixed(1)}%',
                  style: GoogleFonts.robotoMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariantOf(context),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Tagihan: ${CurrencyFormatter.format(item.majukeuangan)}',
                  style: GoogleFonts.robotoMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          if (item.keterangan.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.keterangan,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
          ],
          if (isRejected) ...[
            const SizedBox(height: 10),
            RejectedReasonBanner(
              reason: item.rejectReason,
              actionHint: (canWrite && item.canEdit)
                  ? 'Tekan tombol Edit untuk memperbaiki lalu kirim ulang agar diverifikasi kembali.'
                  : null,
            ),
          ],
          const SizedBox(height: 12),

          // Tampilkan semua foto secara dinamis
          if (item.fotoItems.isEmpty)
            Center(
              child: Text(
                'Tidak ada foto tersedia.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < item.fotoItems.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _buildPhotoCard(
                      url: item.fotoItems[i].url,
                      label: 'Foto ${i + 1}',
                      info: item.fotoItems[i].info,
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {double labelWidth = 140}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondaryOf(context)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
        ),
      ],
    );
  }

  void _confirmDeleteKendali(FotoKendali item) async {
    final confirmed = await AppFeedbackDialog.confirm(
      context,
      title: 'Hapus Kendali #${item.kendaliId}',
      message:
          'Apakah Anda yakin ingin menghapus lembar kendali ini? Tindakan ini tidak dapat dibatalkan.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDanger: true,
      icon: Icons.delete_rounded,
    );
    if (!confirmed || !mounted) return;

    final paketProvider = Provider.of<PaketProvider>(context, listen: false);
    final success = await paketProvider.deleteKendali(item.kendaliId);
    if (!mounted) return;
    if (success) {
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.success,
        title: 'Kendali Dihapus',
        message: 'Lembar kendali #${item.kendaliId} berhasil dihapus.',
      );
      if (mounted) {
        setState(() {
          _loadData();
        });
      }
    } else {
      await AppFeedbackDialog.show(
        context,
        type: AppFeedbackType.error,
        title: 'Gagal Menghapus',
        message: paketProvider.errorMessage ?? 'Gagal menghapus lembar kendali.',
      );
    }
  }
}

class _PhotoZoomDialog extends StatefulWidget {
  final String url;
  final String label;
  final String info;

  const _PhotoZoomDialog({
    required this.url,
    required this.label,
    required this.info,
  });

  @override
  State<_PhotoZoomDialog> createState() => _PhotoZoomDialogState();
}

class _PhotoZoomDialogState extends State<_PhotoZoomDialog> {
  final TransformationController _transformationController =
      TransformationController();
  double _currentScale = 1.0;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _setScale(double newScale) {
    final clamped = newScale.clamp(1.0, 5.0);
    _transformationController.value = Matrix4.diagonal3Values(clamped, clamped, 1.0);
    setState(() {
      _currentScale = clamped;
    });
  }

  void _toggleDoubleTapZoom() {
    if (_currentScale > 1.2) {
      _setScale(1.0);
    } else {
      _setScale(2.5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isNetworkUrl =
        widget.url.startsWith('http://') || widget.url.startsWith('https://');
    final bool isLocalFile =
        !isNetworkUrl && widget.url.isNotEmpty && File(widget.url).existsSync();

    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            // Interactive Zoomable Image
            Positioned.fill(
              child: GestureDetector(
                onDoubleTap: _toggleDoubleTapZoom,
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 1.0,
                  maxScale: 5.0,
                  panEnabled: true,
                  scaleEnabled: true,
                  onInteractionEnd: (_) {
                    final scale =
                        _transformationController.value.getMaxScaleOnAxis();
                    if (mounted && (scale - _currentScale).abs() > 0.01) {
                      setState(() => _currentScale = scale);
                    }
                  },
                  child: Center(
                    child: isLocalFile
                        ? Image.file(
                            File(widget.url),
                            fit: BoxFit.contain,
                            errorBuilder: (ctx, err, stack) => const Icon(
                              Icons.broken_image_rounded,
                              color: Colors.white54,
                              size: 56,
                            ),
                          )
                        : Image.network(
                            FotoKendali.sanitizeUrl(widget.url),
                            fit: BoxFit.contain,
                            loadingBuilder: (ctx, child, progress) {
                              if (progress == null) return child;
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                ),
                              );
                            },
                            errorBuilder: (ctx, err, stack) => const Icon(
                              Icons.broken_image_rounded,
                              color: Colors.white54,
                              size: 56,
                            ),
                          ),
                  ),
                ),
              ),
            ),

            // Top Bar (Label + Zoom Controls + Close)
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      '${widget.label} • ${_currentScale.toStringAsFixed(1)}x',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _zoomControlButton(
                    icon: Icons.zoom_out_rounded,
                    tooltip: 'Perkecil',
                    onTap: () => _setScale(_currentScale - 0.5),
                  ),
                  const SizedBox(width: 6),
                  _zoomControlButton(
                    icon: Icons.zoom_in_rounded,
                    tooltip: 'Perbesar',
                    onTap: () => _setScale(_currentScale + 0.5),
                  ),
                  const SizedBox(width: 6),
                  if (_currentScale > 1.05) ...[
                    _zoomControlButton(
                      icon: Icons.fit_screen_rounded,
                      tooltip: 'Reset Zoom',
                      onTap: () => _setScale(1.0),
                    ),
                    const SizedBox(width: 6),
                  ],
                  _zoomControlButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Tutup',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Bottom Caption Bar
            Positioned(
              bottom: 12,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.info.isNotEmpty ? widget.info : 'Tanpa Keterangan',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Cubit layar atau ketuk ganda untuk memperbesar / memperkecil foto',
                      style: GoogleFonts.inter(
                        fontSize: 10.5,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _zoomControlButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.65),
        shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}