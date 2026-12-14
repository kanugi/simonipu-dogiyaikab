import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/geo_payload_helper.dart';
import '../../../core/utils/geotagging_service.dart';
import '../../../core/utils/gps_location_helper.dart';
import '../../../core/utils/permission_service.dart';
import '../../../data/models/foto_kendali.dart';
import '../../../data/models/paket_pekerjaan.dart';
import '../../../widgets/button.dart';
import '../../../widgets/card.dart';
import '../../../widgets/feedback_dialog.dart';
import '../../../widgets/kendali_form_helpers.dart';
import '../../../widgets/text_field.dart';
import '../../../widgets/watermark_preview.dart';
import '../../providers/auth_provider.dart';
import '../../providers/paket_provider.dart';
import '../../providers/sync_provider.dart';

class EditKendaliScreen extends StatefulWidget {
  final PaketPekerjaan package;
  final FotoKendali kendaliItem;

  const EditKendaliScreen({
    super.key,
    required this.package,
    required this.kendaliItem,
  });

  @override
  State<EditKendaliScreen> createState() => _EditKendaliScreenState();
}

class _EditKendaliScreenState extends State<EditKendaliScreen> {
  final _formKey = GlobalKey<FormState>();
  late PaketPekerjaan _package;
  late double _progresFisik;
  final TextEditingController _progresTextController = TextEditingController();
  final TextEditingController _keuanganTextController = TextEditingController();
  final TextEditingController _catatanController = TextEditingController();
  final TextEditingController _info1Controller = TextEditingController();
  final TextEditingController _info2Controller = TextEditingController();

  String? _foto1Path;
  String? _foto2Path;
  bool _foto1Watermarked = false;
  bool _foto2Watermarked = false;

  // GPS state — diinisialisasi dari data kendali asli agar tidak tertimpa saat edit tanpa foto baru
  double? _latitude;
  double? _longitude;
  double? _gpsAccuracy;
  bool _hasLocation = false;
  bool _hasFreshDeviceGps = false;
  bool _isGettingLocation = false;
  bool _geoModified = false;
  bool _isProcessingPhoto = false;
  bool _hasTriedSubmit = false;
  String? _foto1Error;
  String? _gpsStatusMessage;

  DateTime _currentTimestamp = DateTime.now();

  final ImagePicker _picker = ImagePicker();

  bool get _isOfflineDraft => widget.kendaliItem.kendaliId <= 0;

  @override
  void initState() {
    super.initState();
    _package = widget.package;
    // Pre-fill data asli milik entri kendali ini (jangan fallback ke paketprogres)
    _progresFisik = widget.kendaliItem.majufreal.clamp(0.0, 100.0);
    _progresTextController.text = _progresFisik.toStringAsFixed(1);

    // Pre-fill nominal tagihan milik entri kendali ini dengan format ribuan
    double initialKeuangan = widget.kendaliItem.majukeuangan;
    _keuanganTextController.text =
        CurrencyFormatter.formatGrouping(initialKeuangan);

    _catatanController.text = widget.kendaliItem.keterangan;
    _info1Controller.text = widget.kendaliItem.info1;
    _info2Controller.text = widget.kendaliItem.info2;

    // Pertahankan koordinat dan waktu asli lapangan
    final bool hasOriginalCoords = GeoPayloadHelper.hasValidCoordinates(
      widget.kendaliItem.lat,
      widget.kendaliItem.lon,
    );
    _latitude = hasOriginalCoords ? widget.kendaliItem.lat : null;
    _longitude = hasOriginalCoords ? widget.kendaliItem.lon : null;
    _gpsAccuracy = hasOriginalCoords ? widget.kendaliItem.gpsAccuracy : null;
    _hasLocation = hasOriginalCoords;

    final String? normalizedOriginalTime =
        DateFormatter.normalizeCapturedAt(widget.kendaliItem.capturedAt);
    if (normalizedOriginalTime != null) {
      final parsed = DateTime.tryParse(normalizedOriginalTime);
      if (parsed != null) {
        _currentTimestamp = parsed;
      }
    }
    _syncLatestPackageDetail();
  }

  Future<void> _syncLatestPackageDetail() async {
    try {
      final paketProvider = Provider.of<PaketProvider>(context, listen: false);
      final detail = await paketProvider.getPaketDetail(_package.id);
      if (!mounted || detail == null) return;
      setState(() => _package = detail);
    } catch (_) {}
  }

  @override
  void dispose() {
    _progresTextController.dispose();
    _keuanganTextController.dispose();
    _catatanController.dispose();
    _info1Controller.dispose();
    _info2Controller.dispose();
    super.dispose();
  }

  // ── Location (Fused + Fallback forceLocationManager) ──────────────────────

  Future<bool> _fetchLocation() async {
    final result = await GpsLocationHelper.acquireCurrentPosition();
    if (!mounted) return result.hasPosition;

    if (result.hasPosition) {
      final pos = result.position!;
      setState(() {
        _latitude = pos.latitude;
        _longitude = pos.longitude;
        _gpsAccuracy = pos.accuracy;
        _hasLocation = true;
        _hasFreshDeviceGps = true;
        _geoModified = true;
        _gpsStatusMessage = null;
      });
      return true;
    }

    if (result.statusMessage != null) {
      setState(() => _gpsStatusMessage = result.statusMessage);
    }
    return false;
  }

  Future<GpsModalAcquireResult> _acquireFreshGpsForModal() async {
    if (mounted) {
      setState(() {
        _isGettingLocation = true;
        _gpsStatusMessage = null;
      });
    }
    final ok = await _fetchLocation();
    if (mounted) {
      setState(() => _isGettingLocation = false);
    }
    if (ok && _latitude != null && _longitude != null) {
      return GpsModalAcquireResult(
        success: true,
        coordinates:
            '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)} (±${_gpsAccuracy?.toStringAsFixed(1) ?? '?'} m)',
      );
    }
    return GpsModalAcquireResult(
      success: false,
      message: _gpsStatusMessage,
    );
  }

  Future<void> _onRefreshGpsPressed() async {
    await showGpsAcquireModal(
      context: context,
      acquireLocation: _acquireFreshGpsForModal,
    );
  }

  // ── Image Picking + Geotagging ───────────────────────────────────────────────

  Future<void> _pickImage(int photoIndex) async {
    if (_isProcessingPhoto) return;
    try {
      // ── Periksa & Minta Izin Runtime Kamera ───────────────────────────────
      final bool hasPermission =
          await PermissionService.requestCameraPermission(context);
      if (!hasPermission || !mounted) return;

      // Pastikan koordinat perangkat aktif tersedia sebelum membuka kamera
      if (!_hasFreshDeviceGps) {
        final bool gpsReady = await showGpsAcquireModal(
          context: context,
          openCameraOnSuccess: true,
          acquireLocation: _acquireFreshGpsForModal,
        );
        if (!gpsReady || !_hasLocation || !mounted) return;
      }

      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
      );
      if (pickedFile == null || !mounted) return;

      final DateTime captureTime = DateTime.now();
      setState(() {
        _currentTimestamp = captureTime;
        _geoModified = true;
        _isProcessingPhoto = true;
      });

      String finalPath = pickedFile.path;
      bool burnSuccess = false;
      Object? capturedBurnError;

      try {
        await runWithWatermarkLoadingModal<void>(
          context,
          () async {
            try {
              final GeotagResult result = await GeotaggingService.burnWatermark(
                imagePath: pickedFile.path,
                packageName: _package.packageName,
                kegiatanName: _package.kegiatan,
                timestamp: captureTime,
                latitude: _hasLocation ? _latitude : null,
                longitude: _hasLocation ? _longitude : null,
                accuracy: _gpsAccuracy,
              );
              finalPath = result.path;
              burnSuccess = true;
              debugPrint('✅ Watermark edit ter-burn ke: $finalPath');
            } catch (burnError) {
              capturedBurnError = burnError;
              debugPrint('⚠️ Burn watermark edit gagal: $burnError');
              finalPath =
                  await GeotaggingService.ensureSafeUploadSize(pickedFile.path);
            }
          },
        );
        if (capturedBurnError != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Peringatan: Watermark gagal diterapkan. ($capturedBurnError)',
              ),
              backgroundColor: Colors.orange.shade700,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isProcessingPhoto = false);
        }
      }

      if (mounted) {
        setState(() {
          if (photoIndex == 1) {
            _foto1Path = finalPath;
            _foto1Watermarked = burnSuccess;
            _foto1Error = null;
          } else {
            _foto2Path = finalPath;
            _foto2Watermarked = burnSuccess;
          }
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        final bool isDenied = e.code == 'camera_access_denied';
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.warning,
          title: isDenied ? 'Izin Kamera Belum Aktif' : 'Gagal Membuka Kamera',
          message: isDenied
              ? 'Akses kamera belum diizinkan atau dibatalkan. Berikan izin kamera saat diminta atau aktifkan melalui Pengaturan HP.'
              : (e.message ?? 'Kamera gagal dijalankan. Silakan coba lagi.'),
        );
      }
    } catch (e) {
      if (mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.error,
          title: 'Gagal Mengambil Foto',
          message: 'Terjadi kendala saat mengambil foto: $e',
        );
      }
    }
  }

  // ── Submit Edit ─────────────────────────────────────────────────────────────

  void _submitEditToApi() async {
    final bool isFormValid = _formKey.currentState!.validate();
    final bool isFoto1Valid =
        (_foto1Path != null && _foto1Path!.isNotEmpty) ||
        widget.kendaliItem.foto1Url.isNotEmpty;

    setState(() {
      _hasTriedSubmit = true;
      _foto1Error = isFoto1Valid ? null : 'Foto 1 dokumentasi wajib tersedia';
    });

    if (!isFormValid || !isFoto1Valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Periksa kolom bertanda merah yang belum diisi atau melebihi batas.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    final paketProvider = Provider.of<PaketProvider>(context, listen: false);
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);

    final double majukeuangan =
        CurrencyFormatter.parseFormatted(_keuanganTextController.text) ?? 0.0;

      final bool hasNewPhoto =
          (_foto1Path != null && _foto1Path!.isNotEmpty) ||
          (_foto2Path != null && _foto2Path!.isNotEmpty);
      final bool shouldUpdateGeo = hasNewPhoto || _geoModified;
      final bool hasValidGps = _hasLocation &&
          GeoPayloadHelper.hasValidCoordinates(_latitude, _longitude);

      try {
        if (_isOfflineDraft) {
          final ok = await syncProvider.updateKendaliOffline(
            clientUuid: widget.kendaliItem.clientUuid,
            proyekid: widget.package.id,
            majufreal: _progresFisik,
            majukeuangan: majukeuangan,
            keterangan: _catatanController.text.trim(),
            info1: _info1Controller.text.trim(),
            info2: _info2Controller.text.trim(),
            newFoto1Path: _foto1Path,
            newFoto2Path: _foto2Path,
            lat: shouldUpdateGeo && hasValidGps ? _latitude : null,
            lon: shouldUpdateGeo && hasValidGps ? _longitude : null,
            gpsAccuracy: shouldUpdateGeo && hasValidGps ? _gpsAccuracy : null,
            capturedAt: shouldUpdateGeo ? _currentTimestamp : null,
          );
          if (mounted) {
            if (ok) {
              AppFeedbackDialog.show(
                context,
                type: AppFeedbackType.success,
                title: 'Draf Diperbarui',
                message:
                    'Perubahan draf kendali luring berhasil disimpan dan siap disinkronkan.',
                barrierDismissible: false,
                onOk: () => Navigator.of(context).pop(true),
              );
            } else {
              _showErrorDialog('Gagal menyimpan perubahan draf luring.');
            }
          }
          return;
        }

        final success = await paketProvider.putEditKendali(
          kendaliId: widget.kendaliItem.kendaliId,
          majufreal: _progresFisik,
          majukeuangan: majukeuangan,
          keterangan: _catatanController.text.trim(),
          foto1Path: _foto1Path,
          foto2Path: _foto2Path,
          info1: _info1Controller.text.trim().isNotEmpty
              ? _info1Controller.text.trim()
              : null,
          info2: _info2Controller.text.trim().isNotEmpty
              ? _info2Controller.text.trim()
              : null,
          lat: shouldUpdateGeo && hasValidGps ? _latitude : null,
          lon: shouldUpdateGeo && hasValidGps ? _longitude : null,
          gpsAccuracy: shouldUpdateGeo && hasValidGps ? _gpsAccuracy : null,
          capturedAt: shouldUpdateGeo
              ? DateFormatter.toWitIso8601(_currentTimestamp)
              : null,
        );

        if (mounted) {
          if (success) {
            await syncProvider
                .markServerEditSyncedIfQueued(widget.kendaliItem.kendaliId);
            if (!mounted) return;
            AppFeedbackDialog.show(
              context,
              type: AppFeedbackType.success,
              title: 'Berhasil Diperbarui',
              message:
                  'Perubahan lembar kendali #${widget.kendaliItem.kendaliId} berhasil disimpan.',
              barrierDismissible: false,
              onOk: () => Navigator.of(context).pop(true),
            );
          } else if (paketProvider.lastErrorIsNetwork) {
            final savedUuid = await syncProvider.saveEditKendaliOffline(
              kendaliId: widget.kendaliItem.kendaliId,
              proyekid: widget.package.id,
              namaPaket: widget.package.namaPaket,
              preferredClientUuid: widget.kendaliItem.clientUuid,
              majufreal: _progresFisik,
              majukeuangan: majukeuangan,
              keterangan: _catatanController.text.trim(),
              info1: _info1Controller.text.trim(),
              info2: _info2Controller.text.trim(),
              newFoto1Path: _foto1Path,
              newFoto2Path: _foto2Path,
              fallbackFoto1Url: widget.kendaliItem.foto1Url,
              fallbackFoto2Url: widget.kendaliItem.foto2Url,
              lat: shouldUpdateGeo && hasValidGps ? _latitude : null,
              lon: shouldUpdateGeo && hasValidGps ? _longitude : null,
              gpsAccuracy: shouldUpdateGeo && hasValidGps ? _gpsAccuracy : null,
              capturedAt: shouldUpdateGeo ? _currentTimestamp : null,
              statusBisnis: widget.kendaliItem.status,
              rejectReason: widget.kendaliItem.rejectReason,
              canDelete: widget.kendaliItem.canDelete,
            );
            if (!mounted) return;
            if (savedUuid != null) {
              AppFeedbackDialog.show(
                context,
                type: AppFeedbackType.warning,
                title: 'Tersimpan Offline',
                message:
                    'Perangkat sedang offline atau gagal terhubung ke server. Perubahan lembar kendali #${widget.kendaliItem.kendaliId} disimpan ke antrean perangkat dan akan disinkronkan saat online.',
                barrierDismissible: false,
                onOk: () => Navigator.of(context).pop(true),
              );
            } else {
              _showErrorDialog(
                  'Gagal menyimpan perubahan ke antrean offline perangkat.');
            }
          } else {
            _showErrorDialog(paketProvider.errorMessage ??
                'Gagal menyimpan perubahan lembar kendali.');
          }
        }
      } catch (e) {
        if (mounted) _showErrorDialog('Terjadi kesalahan: $e');
      }
  }

  void _showErrorDialog(String message) {
    AppFeedbackDialog.show(
      context,
      type: AppFeedbackType.error,
      title: 'Gagal Memperbarui',
      message: message,
      buttonLabel: 'Tutup',
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final paketProvider = Provider.of<PaketProvider>(context);
    final syncProvider = Provider.of<SyncProvider>(context);
    final bool canWrite = authProvider.canWrite;
    final double pendingOfflineKeuangan =
        syncProvider.pendingOfflineKeuanganForPaket(
      _package.id,
      excludeClientUuid: _isOfflineDraft ? widget.kendaliItem.clientUuid : null,
    );
    final double sisaPlafonEfektif = _package.effectiveSisaPlafonKendali(
      pendingOfflineKeuangan: pendingOfflineKeuangan,
      isPendingServerEntry: !_isOfflineDraft && widget.kendaliItem.isPending,
      currentEntryKeuangan: widget.kendaliItem.majukeuangan,
    );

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
          _isOfflineDraft
              ? 'Edit Draf Kendali (Luring)'
              : 'Edit Lembar Kendali #${widget.kendaliItem.kendaliId}',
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
          child: Form(
            key: _formKey,
            autovalidateMode: _hasTriedSubmit
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Info Card
                IosCard(
                  color: AppColors.primaryLightOf(context),
                  border: Border.all(color: AppColors.primaryOf(context).withAlpha(51)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            widget.package.packageId,
                            style: GoogleFonts.robotoMono(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryOf(context),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.warning,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _isOfflineDraft
                                  ? 'Edit Draf Offline'
                                  : 'Edit Kendali #${widget.kendaliItem.kendaliId}',
                              style: GoogleFonts.robotoMono(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.package.packageName,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      if (widget.package.kegiatan.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.package.kegiatan,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.kendaliItem.isRejected) ...[
                  const SizedBox(height: 12),
                  RejectedReasonBanner(
                    title: 'Catatan Penolakan Sebelumnya',
                    reason: widget.kendaliItem.rejectReason,
                    actionHint:
                        'Setelah perubahan disimpan, status laporan otomatis kembali ke Pending untuk diverifikasi ulang.',
                  ),
                ],
                const SizedBox(height: 16),

                // GPS Status Bar
                GpsStatusPanel(
                  isGettingLocation: _isGettingLocation,
                  hasLocation: _hasLocation,
                  latitude: _latitude,
                  longitude: _longitude,
                  accuracy: _gpsAccuracy,
                  packageLat: _package.lat,
                  packageLon: _package.long,
                  statusMessage: _gpsStatusMessage,
                  onRefreshPressed: _onRefreshGpsPressed,
                ),
                const SizedBox(height: 8),
                if (!canWrite) ...[
                  ReadOnlyRoleBanner(roleName: authProvider.roleName),
                  const SizedBox(height: 12),
                ],
                if (_isProcessingPhoto) const PhotoProcessingBanner(),

                // Realisasi Fisik Section
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Kemajuan Kendali (%)',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLightOf(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_progresFisik.toStringAsFixed(1)}%',
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      KemajuanComparisonBanner(
                        realisasiProgres: _package.realisasiProgres,
                        kemajuanTerakhir: _package.kemajuanTerakhir,
                        currentKemajuan: _progresFisik,
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderThemeData(
                          activeTrackColor: AppColors.primaryOf(context),
                          inactiveTrackColor: AppColors.borderOf(context),
                          thumbColor: Colors.white,
                          overlayColor: AppColors.primaryOf(context).withAlpha(51),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 12,
                            elevation: 4,
                          ),
                        ),
                        child: Slider(
                          value: _progresFisik.clamp(0.0, 100.0),
                          min: 0.0,
                          max: 100.0,
                          divisions: 200,
                          onChanged: (val) {
                            final maxAllowed =
                                _package.realisasiProgres.clamp(0.0, 100.0);
                            final capped = val > maxAllowed ? maxAllowed : val;
                            setState(() {
                              _progresFisik = capped;
                              _progresTextController.text =
                                  capped.toStringAsFixed(1);
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      IosTextField(
                        label: 'Input Persentase Kemajuan (0 - 100)',
                        hint: 'Contoh: 48.5',
                        controller: _progresTextController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (val) {
                          final parsed = double.tryParse(
                              val.trim().replaceAll(',', '.'));
                          if (parsed != null &&
                              parsed >= 0 &&
                              parsed <= 100) {
                            setState(() => _progresFisik = parsed);
                          }
                        },
                        validator: (val) => KendaliFormValidators.validateKemajuan(
                          val,
                          maxProgres: _package.realisasiProgres,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),

                // Nilai Tagihan Keuangan Section
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nominal Tagihan Termin (Rp)',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Nominal tagihan termin berjalan ini (parsial, bukan total kumulatif)',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: AppColors.textSecondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      KendaliPlafonInfoBox(
                        package: _package,
                        sisaPlafon: sisaPlafonEfektif,
                        pendingOfflineKeuangan: pendingOfflineKeuangan,
                      ),
                      const SizedBox(height: 12),
                      IosTextField(
                        label: 'Nominal Tagihan Keuangan (Rp)',
                        hint: 'Contoh: 90.000.000 (isi 0 jika tanpa tagihan)',
                        controller: _keuanganTextController,
                        keyboardType: TextInputType.number,
                        prefixIcon: Icons.payments_rounded,
                        prefixText: 'Rp ',
                        inputFormatters: const [
                          ThousandsSeparatorInputFormatter(),
                        ],
                        validator: (val) => KendaliFormValidators.validateKeuangan(
                          val,
                          nilaiKontrak: _package.nilaiKontrak,
                          sisaPlafon: sisaPlafonEfektif,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),

                // Catatan Section
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan Field / Kendala',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      IosTextField(
                        label: '',
                        hint: 'Catatan kondisi lapangan, kendala teknis/cuaca...',
                        controller: _catatanController,
                        maxLines: 3,
                        validator: (val) =>
                            KendaliFormValidators.validateRequiredText(
                          val,
                          'Catatan kondisi lapangan / kendala wajib diisi',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),

                // Foto 1 Section
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Foto 1 Dokumentasi',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withAlpha(25),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _foto1Path != null ? 'Foto Baru' : 'Foto Saat Ini',
                              style: GoogleFonts.robotoMono(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Seragam dengan InputProgresScreen: preview fullscreen zoom + bar aksi bawah
                      WatermarkPreview(
                        imagePath: _foto1Path,
                        existingImageUrl: widget.kendaliItem.foto1Url,
                        latitude: _latitude,
                        longitude: _longitude,
                        accuracy: _gpsAccuracy,
                        hasLocation: _hasLocation,
                        timestamp: _currentTimestamp,
                        packageName: widget.package.packageName,
                        kegiatanName: widget.package.kegiatan,
                        previewTitle: 'Foto 1 Dokumentasi',
                        removeLabel: widget.kendaliItem.foto1Url.isNotEmpty
                            ? 'Batal Foto Baru'
                            : 'Hapus',
                        errorText: _foto1Error,
                        onPickCamera: () => _pickImage(1),
                        onRemove: _foto1Path != null
                            ? () => setState(() {
                                  _foto1Path = null;
                                  if (_hasTriedSubmit &&
                                      widget.kendaliItem.foto1Url.isEmpty) {
                                    _foto1Error =
                                        'Foto 1 dokumentasi wajib diambil';
                                  }
                                })
                            : null,
                      ),

                      const SizedBox(height: 6),
                      if (_foto1Path != null)
                        _buildWatermarkBadge(_foto1Watermarked),
                      const SizedBox(height: 10),

                      IosTextField(
                        label: 'Keterangan Foto 1',
                        hint: 'Contoh: Kondisi jembatan tampak depan...',
                        controller: _info1Controller,
                        prefixIcon: Icons.info_outline_rounded,
                        maxLines: 2,
                        validator: (val) =>
                            KendaliFormValidators.validateRequiredText(
                          val,
                          'Keterangan Foto 1 wajib diisi',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),

                // Foto 2 Section
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Foto 2',
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.info.withAlpha(25),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _foto2Path != null ? 'Foto Baru' : 'Optional',
                              style: GoogleFonts.robotoMono(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.info,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      WatermarkPreview(
                        imagePath: _foto2Path,
                        existingImageUrl: widget.kendaliItem.foto2Url,
                        latitude: _latitude,
                        longitude: _longitude,
                        accuracy: _gpsAccuracy,
                        hasLocation: _hasLocation,
                        timestamp: _currentTimestamp,
                        packageName: widget.package.packageName,
                        kegiatanName: widget.package.kegiatan,
                        previewTitle: 'Foto 2 Dokumentasi',
                        removeLabel: widget.kendaliItem.foto2Url.isNotEmpty
                            ? 'Batal Foto Baru'
                            : 'Hapus',
                        onPickCamera: () => _pickImage(2),
                        onRemove: _foto2Path != null
                            ? () => setState(() => _foto2Path = null)
                            : null,
                      ),

                      const SizedBox(height: 6),
                      if (_foto2Path != null)
                        _buildWatermarkBadge(_foto2Watermarked),
                      const SizedBox(height: 10),

                      IosTextField(
                        label: 'Keterangan Foto 2',
                        hint: 'Contoh: Detail penulangan beton...',
                        controller: _info2Controller,
                        prefixIcon: Icons.info_outline_rounded,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Submit Button
                IosButton(
                  label: !canWrite
                      ? 'Mode Baca Saja (${authProvider.roleName})'
                      : (_isProcessingPhoto
                          ? 'Memproses Foto...'
                          : 'Simpan Perubahan Kendali'),
                  icon: Icons.verified_rounded,
                  isLoading: paketProvider.isLoading,
                  onPressed: (!canWrite || _isProcessingPhoto || paketProvider.isLoading)
                      ? null
                      : _submitEditToApi,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWatermarkBadge(bool isWatermarked) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isWatermarked
            ? AppColors.success.withAlpha(20)
            : AppColors.warning.withAlpha(20),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isWatermarked
              ? AppColors.success.withAlpha(80)
              : AppColors.warning.withAlpha(80),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isWatermarked
                ? Icons.verified_rounded
                : Icons.warning_amber_rounded,
            size: 13,
            color: isWatermarked ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 5),
          Text(
            isWatermarked
                ? 'Watermark GPS & Waktu Ter-burn ke File Foto'
                : 'Foto asli tanpa Watermark',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isWatermarked ? AppColors.success : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}
