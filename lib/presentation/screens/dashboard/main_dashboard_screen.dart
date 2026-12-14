import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';

import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';

import '../../../core/constants/app_styles.dart';

import '../../../core/utils/currency_formatter.dart';

import '../../../core/utils/date_formatter.dart';

import '../../../data/models/paket_pekerjaan.dart';

import '../../../widgets/card.dart';

import '../../../widgets/feedback_dialog.dart';

import '../../../widgets/kendali_form_helpers.dart';

import '../../../widgets/status_badge.dart';

import '../../providers/auth_provider.dart';

import '../../providers/paket_provider.dart';

import '../../providers/sync_provider.dart';

import '../detail/package_detail_screen.dart';

import '../input/input_progres_screen.dart';

import '../queue/sync_queue_screen.dart';

import '../settings/settings_screen.dart';

class MainDashboardScreen extends StatefulWidget {
  const MainDashboardScreen({super.key});

  @override
  State<MainDashboardScreen> createState() => _MainDashboardScreenState();
}

class _MainDashboardScreenState extends State<MainDashboardScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  bool _offlineBannerDismissed = false;

  final List<String> _categories = [
    'Semua',

    'BINA MARGA',

    'SUMBER DAYA AIR',

    'CIPTA KARYA',

    'PENATAAN RUANG',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final paketProv = Provider.of<PaketProvider>(context, listen: false);
        final syncProv = Provider.of<SyncProvider>(context, listen: false);

        syncProv.onAutoSyncSuccess = () {
          if (mounted) {
            paketProv.loadPackages();
          }
        };

        final authProv = Provider.of<AuthProvider>(context, listen: false);
        paketProv.loadPackages();

        if (syncProv.autoSyncEnabled &&
            authProv.canWrite &&
            syncProv.queueCount > 0 &&
            !syncProv.isSyncing) {
          syncProv.performBiDirectionalSync();
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      Provider.of<SyncProvider>(context, listen: false).checkAutoSyncOnResume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final paketProvider = Provider.of<PaketProvider>(context);
    final isTablet = MediaQuery.of(context).size.width >= 600;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      body: _buildDashboardBody(context, authProvider, paketProvider, isTablet),
    );
  }

  Widget _buildDashboardBody(
    BuildContext context,

    AuthProvider authProvider,

    PaketProvider paketProvider,

    bool isTablet,
  ) {
    final topPadding = MediaQuery.of(context).padding.top;

    return RefreshIndicator(
      color: AppColors.primary,

      onRefresh: () async {
        final syncProv = Provider.of<SyncProvider>(context, listen: false);

        final futures = <Future>[paketProvider.loadPackages()];

        if (authProvider.canWrite &&
            syncProv.queueCount > 0 &&
            !syncProv.isSyncing) {
          futures.add(syncProv.performBiDirectionalSync());
        }

        await Future.wait(futures);
      },

      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),

        slivers: [
          // ── 1. Curved Header (Bergeser ke atas saat di-scroll) ──────
          SliverToBoxAdapter(child: _buildCurvedHeader(context, authProvider)),

          // ── 2. Sticky Header: Kolom Search & Filter Kategori Tetap Fix di Atas ──
          SliverPersistentHeader(
            pinned: true,

            delegate: _StickySearchAndCategoryDelegate(
              topPadding: topPadding,

              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  _buildSearchBar(paketProvider),

                  const SizedBox(height: 8),

                  _buildCategoryChips(paketProvider),
                ],
              ),
            ),
          ),

          // ── 3. Content Header & Metrics ───────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 10.0, 16.0, 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Highlight / Sync Alert Banner (jika ada data antrean)
                  Consumer<SyncProvider>(
                    builder: (context, syncProv, _) {
                      if (authProvider.canWrite && syncProv.queueCount > 0) {
                        return _buildSyncAlertBanner(
                          context,
                          syncProv.queueCount,
                        );
                      }
                      return const SizedBox.shrink();
                    },
                  ),

                  if (!authProvider.canWrite) ...[
                    ReadOnlyRoleBanner(roleName: authProvider.roleName),
                    const SizedBox(height: 12),
                  ],

                  // Error Alert Banner (jika koneksi gagal)
                  if (paketProvider.errorMessage != null) ...[
                    _buildErrorBanner(paketProvider),
                    const SizedBox(height: 16),
                  ],

                  // Summary Metric Cards (Total Paket & Rata-rata Progres)
                  _buildSummaryMetrics(context, paketProvider),

                  // Offline Readiness Card (Smart Auto-Hide: hilang otomatis saat semua paket tersimpan)
                  if (_shouldShowOfflineBanner(paketProvider)) ...[
                    const SizedBox(height: 12),
                    _buildOfflineReadinessBanner(context, paketProvider),
                  ],

                  const SizedBox(height: 18),

                  // Package List Header (Title + TA Filter + Limit Filter + Refresh)
                  _buildListHeader(context, paketProvider),
                ],
              ),
            ),
          ),

          // ── 4. Lazy Adaptive Package List (SliverList) ─────────────────
          if (paketProvider.isLoading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(48),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            )
          else if (paketProvider.packages.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: _buildEmptyState(),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 32.0),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final pkgs = paketProvider.packages;
                    if (isTablet) {
                      final leftIdx = index * 2;
                      final rightIdx = leftIdx + 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildPackageCard(
                                context,
                                pkgs[leftIdx],
                                canWrite: authProvider.canWrite,
                                margin: EdgeInsets.zero,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: rightIdx < pkgs.length
                                  ? _buildPackageCard(
                                      context,
                                      pkgs[rightIdx],
                                      canWrite: authProvider.canWrite,
                                      margin: EdgeInsets.zero,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      );
                    }

                    return _buildPackageCard(
                      context,
                      pkgs[index],
                      canWrite: authProvider.canWrite,
                    );
                  },
                  childCount: isTablet
                      ? (paketProvider.packages.length / 2).ceil()
                      : paketProvider.packages.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── WIDGETS SECTION ────────────────────────────────────────────────────────

  /// 1. Curved Header dengan Desain Opsi B:

  /// - Logo PUPR Dogiyai di kiri + Judul SIMONI PU & Subjudul Dinas PUPR Kab. Dogiyai

  /// - Avatar profil pengguna di kanan

  /// - Sapaan pengguna yang dinamis ('Halo,  👋')

  /// - Status peran & tanggal hari ini

  Widget _buildCurvedHeader(BuildContext context, AuthProvider authProvider) {
    final rawName = authProvider.name.trim();
    final displayName = rawName.isNotEmpty
        ? rawName
        : (authProvider.username.trim().isNotEmpty
              ? authProvider.username.trim()
              : 'Petugas');

    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.headerGradient,
        borderRadius: AppStyles.headerBorderRadius,
      ),
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 16,
        left: 20,
        right: 20,
        bottom: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Bar Row: Logo PUPR Dogiyai di Kiri, Tombol Aksi di Kanan
          Row(
            children: [
              // Badge Logo PUPR Dogiyai
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/logo-pupr-dogiyai.png',
                  height: 36,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),

              // Title SIMONI PU & Department Subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SIMONI PU',
                      style: GoogleFonts.outfit(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Dinas PUPR Kab. Dogiyai',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: Colors.white.withAlpha(215),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Action 1: Tombol Sinkronisasi dengan Badge Antrean
              Consumer<SyncProvider>(
                builder: (context, syncProv, _) {
                  final count = syncProv.queueCount;
                  return Tooltip(
                    message: 'Antrean Sinkronisasi',
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SyncQueueScreen(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.white.withAlpha(35),
                          border: Border.all(
                            color: Colors.white.withAlpha(90),
                            width: 1.2,
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Icon(
                              count > 0
                                  ? Icons.cloud_sync_rounded
                                  : Icons.cloud_done_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            if (count > 0)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withAlpha(40),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 14,
                                    minHeight: 14,
                                  ),
                                  child: Text(
                                    count > 99 ? '99+' : count.toString(),
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.robotoMono(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),

              // Action 2: Tombol Pengaturan
              Tooltip(
                message: 'Pengaturan',
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: Colors.white.withAlpha(35),
                      border: Border.all(
                        color: Colors.white.withAlpha(90),
                        width: 1.2,
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.settings_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // User Greeting & Role/Date
          Text(
            'Halo, $displayName 👋',
            style: GoogleFonts.outfit(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: -0.4,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            '${authProvider.roleName} • ${DateFormatter.formatDateOnly(DateTime.now())}',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: Colors.white.withAlpha(215),
              fontWeight: FontWeight.w400,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  /// 2. Kolom Pencarian Paket Pekerjaan

  Widget _buildSearchBar(PaketProvider paketProvider) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),

        borderRadius: BorderRadius.circular(16),

        boxShadow: AppColors.isDark(context) ? const [] : AppStyles.floatingShadow,

        border: Border.all(color: AppColors.borderOf(context), width: 0.8),
      ),

      padding: const EdgeInsets.symmetric(horizontal: 4),

      child: TextField(
        controller: _searchController,

        onChanged: (val) => paketProvider.searchPackages(val),

        style: GoogleFonts.inter(fontSize: 14, color: AppColors.textPrimaryOf(context)),

        decoration: InputDecoration(
          isDense: true,

          hintText: 'Cari nama paket, rekanan, atau bidang...',

          hintStyle: GoogleFonts.inter(
            fontSize: 13.5,
            color: AppColors.textMutedOf(context),
          ),

          prefixIcon: Icon(
            Icons.search_rounded,
            color: AppColors.primaryOf(context),
            size: 22,
          ),

          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.cancel_rounded,
                    size: 18,
                    color: AppColors.textMutedOf(context),
                  ),

                  onPressed: () {
                    _searchController.clear();

                    paketProvider.searchPackages('');
                  },
                )
              : null,

          border: InputBorder.none,

          enabledBorder: InputBorder.none,

          focusedBorder: InputBorder.none,

          filled: false,

          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
        ),
      ),
    );
  }

  /// 3. Filter Bidang Chips (Kapsul Horisontal)

  Widget _buildCategoryChips(PaketProvider paketProvider) {
    return SizedBox(
      height: 38,

      child: ListView.separated(
        scrollDirection: Axis.horizontal,

        itemCount: _categories.length,

        separatorBuilder: (context, index) => const SizedBox(width: 8),

        itemBuilder: (context, index) {
          final cat = _categories[index];

          final isSelected = paketProvider.selectedCategory == cat;

          return ChoiceChip(
            label: Text(cat),

            selected: isSelected,

            selectedColor: AppColors.primary,

            backgroundColor: AppColors.cardOf(context),

            labelStyle: AppStyles.chipText(context, isSelected: isSelected),

            elevation: isSelected ? 2 : 0,

            shadowColor: AppColors.primary.withAlpha(50),

            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),

              side: BorderSide(
                color: isSelected ? AppColors.primary : AppColors.borderOf(context),

                width: 0.8,
              ),
            ),

            onSelected: (selected) {
              if (selected) {
                paketProvider.filterByCategory(cat);
              }
            },
          );
        },
      ),
    );
  }

  /// 4. Highlight / Sync Alert Banner (Aksen Orange PU)

  Widget _buildSyncAlertBanner(BuildContext context, int count) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),

      decoration: BoxDecoration(
        color: AppColors.accentLightOf(context),

        borderRadius: BorderRadius.circular(16),

        border: Border.all(color: AppColors.accent.withAlpha(80), width: 1),

        boxShadow: AppColors.isDark(context) ? const [] : AppStyles.softShadow,
      ),

      child: Material(
        color: Colors.transparent,

        child: InkWell(
          borderRadius: BorderRadius.circular(16),

          onTap: () {
            Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SyncQueueScreen()));
          },

          child: Padding(
            padding: const EdgeInsets.all(14),

            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),

                  decoration: BoxDecoration(
                    color: AppColors.accent,

                    borderRadius: BorderRadius.circular(12),
                  ),

                  child: const Icon(
                    Icons.cloud_upload_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        '⚡ $count Data di Antrean Offline',

                        style: GoogleFonts.outfit(
                          fontSize: 14,

                          fontWeight: FontWeight.bold,

                          color: AppColors.isDark(context)
                              ? AppColors.accent
                              : AppColors.accentDark,
                        ),
                      ),

                      const SizedBox(height: 2),

                      Text(
                        'Tersimpan di perangkat lokal. Ketuk untuk sinkronisasi.',

                        style: GoogleFonts.inter(
                          fontSize: 12,

                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),

                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Error Banner jika API Gagal

  Widget _buildErrorBanner(PaketProvider paketProvider) {
    return Container(
      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.errorBgOf(context),

        borderRadius: BorderRadius.circular(14),

        border: Border.all(color: AppColors.error.withAlpha(80)),
      ),

      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.error,
            size: 22,
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              paketProvider.errorMessage!,

              style: GoogleFonts.inter(fontSize: 12, color: AppColors.error),
            ),
          ),

          TextButton(
            onPressed: () => paketProvider.loadPackages(),

            child: const Text(
              'Coba Lagi',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// 5. Metric Summary Cards (Material 3 Dual Cards)

  Widget _buildSummaryMetrics(
    BuildContext context,
    PaketProvider paketProvider,
  ) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricCard(
            context,

            title: 'Total Paket PU',

            value: '${paketProvider.totalPackages}',

            subtitle: paketProvider.isFromOfflineCache
                ? 'Mode Luring (${paketProvider.cachedOfflineCount} cache)'
                : 'Tersimpan Luring (${paketProvider.cachedOfflineCount})',

            icon: Icons.folder_special_rounded,

            iconColor: AppColors.primaryOf(context),

            iconBgColor: AppColors.primaryLightOf(context),
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: _buildMetricCard(
            context,

            title: 'Rata-rata Progres',

            value: '${paketProvider.averageProgress.toStringAsFixed(1)}%',

            subtitle: 'Realisasi Lapangan',

            icon: Icons.trending_up_rounded,

            iconColor: AppColors.accent,

            iconBgColor: AppColors.accentLightOf(context),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {

    required String title,

    required String value,

    required String subtitle,

    required IconData icon,

    required Color iconColor,

    required Color iconBgColor,
  }) {
    return SimoniCard(
      margin: EdgeInsets.zero,

      padding: const EdgeInsets.all(14),

      borderRadius: 16,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [
              Container(
                padding: const EdgeInsets.all(8),

                decoration: BoxDecoration(
                  color: iconBgColor,

                  borderRadius: BorderRadius.circular(10),
                ),

                child: Icon(icon, color: iconColor, size: 18),
              ),

              Text(
                title,

                style: GoogleFonts.inter(
                  fontSize: 11,

                  fontWeight: FontWeight.w600,

                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            value,

            style: GoogleFonts.outfit(
              fontSize: 22,

              fontWeight: FontWeight.bold,

              color: AppColors.textPrimaryOf(context),
            ),
          ),

          const SizedBox(height: 2),

          Text(
            subtitle,

            style: GoogleFonts.inter(fontSize: 10, color: AppColors.textMutedOf(context)),
          ),
        ],
      ),
    );
  }

  bool _shouldShowOfflineBanner(PaketProvider paketProvider) {
    if (paketProvider.isPreparingOffline) return true;
    if (paketProvider.isFromOfflineCache) return !_offlineBannerDismissed;
    final total = paketProvider.totalPackages;
    final cached = paketProvider.cachedOfflineCount;
    if (total > 0 && cached >= total) return false;
    return !_offlineBannerDismissed && total > 0;
  }

  /// 5b. Offline Readiness Banner (Smart Auto-Hide saat data luring sudah lengkap)
  Widget _buildOfflineReadinessBanner(
    BuildContext context,
    PaketProvider paketProvider,
  ) {
    final isOffline = paketProvider.isFromOfflineCache;
    final isPreparing = paketProvider.isPreparingOffline;
    final cachedCount = paketProvider.cachedOfflineCount;
    final totalCount = paketProvider.totalPackages;

    return SimoniCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 14,
      color: isOffline ? AppColors.warningBgOf(context) : AppColors.infoBgOf(context),
      border: Border.all(
        color: (isOffline ? AppColors.warning : AppColors.info).withAlpha(70),
      ),
      child: Row(
        children: [
          Icon(
            isOffline ? Icons.cloud_off_rounded : Icons.offline_pin_rounded,
            color: isOffline ? AppColors.warning : AppColors.info,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPreparing
                      ? 'Mengunduh data luring (${paketProvider.offlinePreparedCount}/$totalCount)...'
                      : (isOffline
                          ? 'Mode Luring Aktif • $cachedCount Paket Tersedia'
                          : 'Kesiapan Luring: $cachedCount/$totalCount Paket Tersimpan'),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  isOffline
                      ? 'Input progres disimpan di antrean terenkripsi gawai.'
                      : 'Unduh riwayat semua paket sebelum masuk area blank spot.',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: isPreparing
                ? null
                : () async {
                    final ok = await paketProvider.prepareOfflineData();
                    if (!context.mounted) return;
                    await AppFeedbackDialog.show(
                      context,
                      type: ok ? AppFeedbackType.success : AppFeedbackType.warning,
                      title: ok
                          ? 'Data Luring Siap'
                          : 'Unduhan Luring Belum Lengkap',
                      message: ok
                          ? 'Seluruh paket (${paketProvider.cachedOfflineCount}) & riwayat siap digunakan secara luring.'
                          : 'Perlu koneksi internet untuk memperbarui data luring.',
                    );
                  },
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: AppColors.cardOf(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: (isOffline ? AppColors.warning : AppColors.info).withAlpha(90),
                ),
              ),
            ),
            child: isPreparing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    'Siapkan',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isOffline ? AppColors.warning : AppColors.info,
                    ),
                  ),
          ),
          if (!isPreparing) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: () => setState(() => _offlineBannerDismissed = true),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 6. Package List Header Section

  Widget _buildListHeader(BuildContext context, PaketProvider paketProvider) {
    final years = paketProvider.availableYears;
    final selectedYear = years.contains(paketProvider.selectedYear)
        ? paketProvider.selectedYear
        : 'Semua';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daftar Paket Pekerjaan (${paketProvider.packages.length})',
                    style: AppStyles.titleMedium(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Menampilkan ${paketProvider.packages.length} dari ${paketProvider.filteredTotalCount} paket',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.refresh_rounded,
                color: AppColors.primary,
                size: 22,
              ),
              onPressed: () => paketProvider.loadPackages(),
              tooltip: 'Refresh',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Dropdown Filter Tahun Anggaran
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.cardOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selectedYear != 'Semua'
                      ? AppColors.primary
                      : AppColors.borderOf(context),
                ),
                boxShadow: AppColors.isDark(context)
                    ? const []
                    : [
                        BoxShadow(
                          color: Colors.black.withAlpha(5),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  dropdownColor: AppColors.cardOf(context),
                  value: selectedYear,
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: AppColors.textSecondaryOf(context),
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selectedYear != 'Semua'
                        ? AppColors.primaryOf(context)
                        : AppColors.textPrimaryOf(context),
                  ),
                  onChanged: (String? newYear) {
                    if (newYear != null) {
                      paketProvider.filterByYear(newYear);
                    }
                  },
                  items: years.map<DropdownMenuItem<String>>((String year) {
                    return DropdownMenuItem<String>(
                      value: year,
                      child: Text(
                        year == 'Semua' ? 'TA: Semua' : 'TA: $year',
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // Dropdown Limit Selector
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.cardOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderOf(context)),
                boxShadow: AppColors.isDark(context)
                    ? const []
                    : [
                        BoxShadow(
                          color: Colors.black.withAlpha(5),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  dropdownColor: AppColors.cardOf(context),
                  value:
                      paketProvider.limitOptions.contains(paketProvider.limit)
                          ? paketProvider.limit
                          : paketProvider.limitOptions.first,
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: AppColors.textSecondaryOf(context),
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryOf(context),
                  ),
                  onChanged: (int? newValue) {
                    if (newValue != null) {
                      paketProvider.setLimit(newValue);
                    }
                  },
                  items: paketProvider.limitOptions.map<DropdownMenuItem<int>>((
                    int value,
                  ) {
                    return DropdownMenuItem<int>(
                      value: value,
                      child: Text(value == -1 ? 'Semua' : '$value item'),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 7. Package Card Item (Material 3 Card dengan Dual Progress & Action Buttons)

  Widget _buildPackageCard(
    BuildContext context,
    PaketPekerjaan pkg, {
    required bool canWrite,
    EdgeInsetsGeometry? margin,
  }) {
    return SimoniCard(
      margin: margin ?? const EdgeInsets.only(bottom: 12),

      padding: const EdgeInsets.all(14),

      borderRadius: 18,

      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                PackageDetailScreen(packageIdInt: pkg.id, initialPackage: pkg),
          ),
        );
      },

      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          // Header Row: Bidang Badge & Tahun Anggaran
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [
              Flexible(
                child: StatusBadge(
                  isSynced: true,

                  customLabel: pkg.bidang.toUpperCase(),

                  customColor: AppColors.primaryOf(context),

                  customBgColor: AppColors.primaryLightOf(context),

                  icon: Icons.category_rounded,
                ),
              ),
              const SizedBox(width: 8),

              if (pkg.tahunAnggaran.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),

                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariantOf(context),

                    borderRadius: BorderRadius.circular(6),

                    border: Border.all(
                      color: AppColors.borderOf(context),
                      width: 0.8,
                    ),
                  ),

                  child: Text(
                    'TA ${pkg.tahunAnggaran}',

                    style: GoogleFonts.robotoMono(
                      fontSize: 10,

                      fontWeight: FontWeight.bold,

                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          // Package Title
          Text(
            pkg.namaPaket,

            style: GoogleFonts.outfit(
              fontSize: 16,

              fontWeight: FontWeight.bold,

              color: AppColors.textPrimaryOf(context),

              height: 1.3,
            ),

            maxLines: 2,

            overflow: TextOverflow.ellipsis,
          ),

          // Rekanan Contractor Info
          if (pkg.rekanan.isNotEmpty) ...[
            const SizedBox(height: 4),

            Row(
              children: [
                Icon(
                  Icons.apartment_rounded,
                  size: 14,
                  color: AppColors.textMutedOf(context),
                ),

                const SizedBox(width: 5),

                Expanded(
                  child: Text(
                    pkg.rekanan,

                    style: GoogleFonts.inter(
                      fontSize: 12,

                      color: AppColors.textSecondaryOf(context),

                      fontWeight: FontWeight.w500,
                    ),

                    maxLines: 1,

                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 10),

          // Value & Location Row
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                size: 15,
                color: AppColors.primaryOf(context),
              ),

              const SizedBox(width: 5),

              Text(
                CurrencyFormatter.formatShort(pkg.nilaiKontrak),

                style: GoogleFonts.inter(
                  fontSize: 13,

                  fontWeight: FontWeight.w700,

                  color: AppColors.textPrimaryOf(context),
                ),
              ),

              const Spacer(),

              Icon(
                Icons.location_on_rounded,
                size: 14,
                color: AppColors.textMutedOf(context),
              ),

              const SizedBox(width: 4),

              Text(
                pkg.lokasi ?? 'Kab. Dogiyai',

                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Compact Progres vs Kendali Summary
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.trending_up_rounded,
                        size: 13,
                        color: AppColors.primaryOf(context),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Progres ${pkg.realisasiProgres.toStringAsFixed(1)}%',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 14, color: AppColors.borderOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 13,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Kendali ${pkg.kemajuanTerakhir.toStringAsFixed(1)}%',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondaryOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Action Buttons: Input Progres (Orange PU) & Detail (Tonal / Outlined)
          Row(
            children: [
              if (canWrite) ...[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => InputProgresScreen(package: pkg),
                        ),
                      );
                    },

                    icon: const Icon(Icons.add_task_rounded, size: 17),

                    label: Text(
                      'Input Progres',

                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,

                      foregroundColor: Colors.white,

                      elevation: 1,

                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),

                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),

                const SizedBox(width: 10),
              ],

              Expanded(
                flex: canWrite ? 0 : 1,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PackageDetailScreen(
                          packageIdInt: pkg.id,

                          initialPackage: pkg,
                        ),
                      ),
                    );
                  },

                  icon: const Icon(Icons.visibility_rounded, size: 16),

                  label: Text(
                    canWrite ? 'Detail' : 'Lihat Detail & Riwayat',

                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryOf(context),

                    side: BorderSide(color: AppColors.borderOf(context)),

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),

                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Empty State Display

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),

      child: Center(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),

              decoration: BoxDecoration(
                color: AppColors.surfaceVariantOf(context),

                shape: BoxShape.circle,
              ),

              child: Icon(
                Icons.search_off_rounded,
                size: 48,
                color: AppColors.textMutedOf(context),
              ),
            ),

            const SizedBox(height: 16),

            Text(
              'Paket Pekerjaan Tidak Ditemukan',

              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimaryOf(context),
              ),
            ),

            const SizedBox(height: 6),

            Text(
              'Coba ubah kata kunci pencarian atau pilih filter bidang lainnya.',

              textAlign: TextAlign.center,

              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.textSecondaryOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Delegate untuk membuat kolom search dan badge kategori fix di atas saat di-scroll

class _StickySearchAndCategoryDelegate extends SliverPersistentHeaderDelegate {
  final double topPadding;

  final Widget child;

  _StickySearchAndCategoryDelegate({
    required this.topPadding,

    required this.child,
  });

  @override
  double get minExtent => topPadding + 116.0;

  @override
  double get maxExtent => topPadding + 116.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.backgroundOf(context),

          boxShadow: overlapsContent
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha(16),

                    blurRadius: 10,

                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),

        padding: EdgeInsets.only(
          top: topPadding + 6,

          left: 16,

          right: 16,

          bottom: 8,
        ),

        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickySearchAndCategoryDelegate oldDelegate) {
    return oldDelegate.topPadding != topPadding || oldDelegate.child != child;
  }
}
