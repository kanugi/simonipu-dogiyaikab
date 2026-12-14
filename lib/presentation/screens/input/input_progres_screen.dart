import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/geo_payload_helper.dart';
import '../../../core/utils/geotagging_service.dart';
import '../../../core/utils/gps_location_helper.dart';
import '../../../core/utils/image_storage_helper.dart';
import '../../../core/utils/permission_service.dart';
import '../../../data/datasources/api_service.dart';
import '../../../data/datasources/database_helper.dart';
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

class InputProgresScreen extends StatefulWidget {
  final PaketPekerjaan package;

  const InputProgresScreen({super.key, required this.package});

  @override
  State<InputProgresScreen> createState() => _InputProgresScreenState();
}

class _InputProgresScreenState extends State<InputProgresScreen> {
  final _formKey = GlobalKey<FormState>();
  late PaketPekerjaan _package;
  late double _progresFisik;
  bool _hasUserEditedProgres = false;
  final TextEditingController _progresTextController = TextEditingController();
  final TextEditingController _keuanganTextController = TextEditingController();
  final TextEditingController _catatanController = TextEditingController();
  final TextEditingController _info1Controller = TextEditingController();
  final TextEditingController _info2Controller = TextEditingController();

  String? _foto1Path;
  String? _foto2Path;
  bool _foto1Watermarked = false; // true = watermark sudah ter-burn ke file
  bool _foto2Watermarked = false;

  // GPS state — nullable, diisi saat lokasi berhasil didapat
  double? _latitude;
  double? _longitude;
  double? _gpsAccuracy;
  bool _hasLocation = false;
  bool _isGettingLocation = false;
  String? _gpsStatusMessage;
  StreamSubscription<Position>? _gnssSub;

  DateTime _currentTimestamp = DateTime.now();
  bool _isSubmitting = false;
  bool _isProcessingPhoto = false;
  bool _hasTriedSubmit = false;
  String? _foto1Error;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _package = widget.package;
    _progresFisik = _package.kemajuanTerakhir.clamp(0.0, 100.0);
    _progresTextController.text = _progresFisik.toStringAsFixed(1);
    // Nominal tagihan termin baru mulai dari 0 (bukan kumulatif realisasi sebelumnya)
    _keuanganTextController.text = '0';
    _initDeviceLocation();
    _syncLatestPackageDetail();
  }

  Future<void> _syncLatestPackageDetail() async {
    try {
      final paketProvider = Provider.of<PaketProvider>(context, listen: false);
      final detail = await paketProvider.getPaketDetail(_package.id);
      if (!mounted || detail == null) return;
      setState(() {
        _package = detail;
        if (!_hasUserEditedProgres) {
          _progresFisik = detail.kemajuanTerakhir.clamp(0.0, 100.0);
          _progresTextController.text = _progresFisik.toStringAsFixed(1);
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _gnssSub?.cancel();
    _progresTextController.dispose();
    _keuanganTextController.dispose();
    _catatanController.dispose();
    _info1Controller.dispose();
    _info2Controller.dispose();
    super.dispose();
  }

  // ── Location (Stream GNSS + Fallback forceLocationManager) ──────────────────

  Future<void> _initDeviceLocation() async {
    await _gnssSub?.cancel();
    _gnssSub = null;

    if (mounted) {
      setState(() {
        _isGettingLocation = true;
        _gpsStatusMessage = null;
      });
    }

    final String? readyError = await GpsLocationHelper.checkReadyError();
    if (readyError != null) {
      if (mounted) {
        setState(() {
          _isGettingLocation = false;
          _gpsStatusMessage = readyError;
        });
      }
      return;
    }

    // Stream pasif chip GNSS untuk pemanasan satelit & perbaikan akurasi bertahap
    _gnssSub = GpsLocationHelper.listenGnssStream(
      onPosition: (pos) {
        if (!mounted) return;
        if (GpsLocationHelper.shouldAcceptUpdate(
          currentLat: _latitude,
          currentLon: _longitude,
          currentAccuracy: _gpsAccuracy,
          incoming: pos,
        )) {
          setState(() {
            _latitude = pos.latitude;
            _longitude = pos.longitude;
            _gpsAccuracy = pos.accuracy;
            _hasLocation = true;
            _gpsStatusMessage = null;
          });
        }
      },
      onError: (_) {},
    );

    await _fetchLocation();
    if (mounted) {
      setState(() => _isGettingLocation = false);
      return;
    }
  }

  Future<void> _fetchLocation() async {
    final result = await GpsLocationHelper.acquireCurrentPosition();
    if (!mounted) return;

    if (result.hasPosition) {
      final pos = result.position!;
      if (GpsLocationHelper.shouldAcceptUpdate(
        currentLat: _latitude,
        currentLon: _longitude,
        currentAccuracy: _gpsAccuracy,
        incoming: pos,
      )) {
        setState(() {
          _latitude = pos.latitude;
          _longitude = pos.longitude;
          _gpsAccuracy = pos.accuracy;
          _hasLocation = true;
          _gpsStatusMessage = null;
        });
      }
    } else if (!_hasLocation && result.statusMessage != null) {
      setState(() => _gpsStatusMessage = result.statusMessage);
      return;
    }
  }

  Future<GpsModalAcquireResult> _acquirePositionForModal() async {
    await _initDeviceLocation();
    if (_hasLocation && _latitude != null && _longitude != null) {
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
      acquireLocation: _acquirePositionForModal,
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

      // Pastikan titik lokasi sudah didapatkan sebelum membuka kamera (tanpa opsi tanpa GPS)
      if (!_hasLocation) {
        final bool gpsReady = await showGpsAcquireModal(
          context: context,
          openCameraOnSuccess: true,
          acquireLocation: _acquirePositionForModal,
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

      // Update timestamp saat foto diambil
      final DateTime captureTime = DateTime.now();
      setState(() {
        _currentTimestamp = captureTime;
        _isProcessingPhoto = true;
      });

      // ── BURN WATERMARK ke file foto kamera (di background Isolate + modal loading) ──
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
              debugPrint('✅ Watermark ter-burn ke: $finalPath');
            } catch (burnError) {
              capturedBurnError = burnError;
              debugPrint('⚠️ Burn watermark gagal: $burnError');
              finalPath =
                  await GeotaggingService.ensureSafeUploadSize(pickedFile.path);
            }
          },
        );
        if (capturedBurnError != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Peringatan: Watermark gagal diterapkan ke foto. ($capturedBurnError)',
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
      return;
    } catch (e) {
      if (mounted) {
        await AppFeedbackDialog.show(
          context,
          type: AppFeedbackType.error,
          title: 'Gagal Mengambil Foto',
          message: 'Terjadi kendala saat mengambil foto: $e',
        );
      }
      return;
    }
  }

  // ── Submit (Smart-Mode: Online Direct POST / Offline Fallback) ───────────────

  void _submitProgressToApi() async {
    if (_isSubmitting) return;

    final bool isFormValid = _formKey.currentState!.validate();
    final bool isFoto1Valid = _foto1Path != null && _foto1Path!.isNotEmpty;

    setState(() {
      _hasTriedSubmit = true;
      _foto1Error = isFoto1Valid ? null : 'Foto 1 dokumentasi wajib diambil';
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
    setState(() => _isSubmitting = true);

    final paketProvider = Provider.of<PaketProvider>(context, listen: false);
    final syncProvider = Provider.of<SyncProvider>(context, listen: false);

    final double majukeuangan =
        CurrencyFormatter.parseFormatted(_keuanganTextController.text) ?? 0.0;

      final clientUuid = const Uuid().v4();
      final bool hasValidGps = _hasLocation &&
          GeoPayloadHelper.hasValidCoordinates(_latitude, _longitude);
      final String capturedAtIso = DateFormatter.toWitIso8601(_currentTimestamp);

      try {
        // 1. Amankan file foto ke storage permanen aplikasi
        final savedFoto1 = await ImageStorageHelper.saveImageToAppStorage(
          _foto1Path!,
          prefix: 'k1_${widget.package.id}',
        );
        final savedFoto2 = (_foto2Path != null && _foto2Path!.isNotEmpty)
            ? await ImageStorageHelper.saveImageToAppStorage(
                _foto2Path!,
                prefix: 'k2_${widget.package.id}',
              )
            : null;

        try {
          // 2. Coba kirim langsung via Direct REST API (Online Mode)
          final postResult = await paketProvider.postKendaliProgress(
            proyekId: widget.package.id,
            majufreal: _progresFisik,
            majukeuangan: majukeuangan,
            keterangan: _catatanController.text.trim(),
            foto1Path: savedFoto1,
            foto2Path: savedFoto2,
            info1: _info1Controller.text.trim().isNotEmpty ? _info1Controller.text.trim() : null,
            info2: _info2Controller.text.trim().isNotEmpty ? _info2Controller.text.trim() : null,
            clientUuid: clientUuid,
            lat: hasValidGps ? _latitude : null,
            lon: hasValidGps ? _longitude : null,
            gpsAccuracy: hasValidGps ? _gpsAccuracy : null,
            capturedAt: capturedAtIso,
          );

          int? serverKendaliId;
          final serverData = postResult['data'];
          if (serverData is Map<String, dynamic>) {
            serverKendaliId = serverData['kendaliid'] is num
                ? (serverData['kendaliid'] as num).toInt()
                : int.tryParse(serverData['kendaliid']?.toString() ?? '');
          }

          // Simpan juga ke SQLite lokal sebagai 'synced' agar cache lokal tetap up-to-date
          try {
            await DatabaseHelper().insertKendali({
              'client_uuid': clientUuid,
              'kendaliid': serverKendaliId,
              'proyekid': widget.package.id,
              'nama_paket': widget.package.namaPaket,
              'majufreal': _progresFisik,
              'majukeuangan': majukeuangan,
              'keterangan': _catatanController.text.trim(),
              'info1': _info1Controller.text.trim(),
              'info2': _info2Controller.text.trim(),
              'foto1_local_path': savedFoto1,
              'foto2_local_path': savedFoto2 ?? '',
              'lat': hasValidGps ? _latitude : null,
              'lon': hasValidGps ? _longitude : null,
              'gps_accuracy': hasValidGps ? _gpsAccuracy : null,
              'captured_at': capturedAtIso,
              'sync_status': 'synced',
              'status_bisnis': 'pending',
            });
          } catch (dbErr) {
            debugPrint('[InputProgress] Local SQLite cache error (ignored since server succeeded): $dbErr');
          }

          if (mounted) {
            AppFeedbackDialog.show(
              context,
              type: AppFeedbackType.success,
              title: 'Laporan Terkirim',
              message:
                  'Lembar kendali progres fisik ${_progresFisik.toStringAsFixed(1)}% berhasil diterima server dan menunggu verifikasi.',
              barrierDismissible: false,
              onOk: () => Navigator.of(context).pop(true),
            );
          }
        } on ApiException catch (e) {
          if (e.isNetworkError) {
            // FALLBACK OFFLINE KARENA JARINGAN
            await syncProvider.saveKendaliOffline(
              proyekid: widget.package.id,
              namaPaket: widget.package.namaPaket,
              majufreal: _progresFisik,
              majukeuangan: majukeuangan,
              keterangan: _catatanController.text.trim(),
              info1: _info1Controller.text.trim(),
              info2: _info2Controller.text.trim(),
              foto1Path: savedFoto1,
              foto2Path: savedFoto2,
              clientUuid: clientUuid,
              lat: _latitude,
              lon: _longitude,
              gpsAccuracy: _gpsAccuracy,
              capturedAt: _currentTimestamp,
            );

            if (mounted) {
              AppFeedbackDialog.show(
                context,
                type: AppFeedbackType.warning,
                title: 'Tersimpan Offline',
                message:
                    'Perangkat sedang offline atau sinyal tidak stabil. Laporan kendali berhasil disimpan di antrean perangkat dan siap dikirim saat online.',
                barrierDismissible: false,
                onOk: () => Navigator.of(context).pop(true),
              );
            }
          } else {
            // Error validasi bisnis server (misal: 400 Bad Request, melebihi kontrak)
            if (mounted) _showErrorDialog(e.message);
          }
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          if (errStr.contains('socket') || errStr.contains('timeout') || errStr.contains('network') || errStr.contains('connection')) {
            // FALLBACK OFFLINE
            await syncProvider.saveKendaliOffline(
              proyekid: widget.package.id,
              namaPaket: widget.package.namaPaket,
              majufreal: _progresFisik,
              majukeuangan: majukeuangan,
              keterangan: _catatanController.text.trim(),
              info1: _info1Controller.text.trim(),
              info2: _info2Controller.text.trim(),
              foto1Path: savedFoto1,
              foto2Path: savedFoto2,
              clientUuid: clientUuid,
              lat: _latitude,
              lon: _longitude,
              gpsAccuracy: _gpsAccuracy,
              capturedAt: _currentTimestamp,
            );

            if (mounted) {
              AppFeedbackDialog.show(
                context,
                type: AppFeedbackType.warning,
                title: 'Tersimpan Offline',
                message:
                    'Koneksi terputus. Laporan kendali disimpan di antrean offline perangkat dan akan dikirim saat online.',
                barrierDismissible: false,
                onOk: () => Navigator.of(context).pop(true),
              );
            }
          } else {
            if (mounted) _showErrorDialog('Terjadi kesalahan: $e');
          }
        }
      } catch (e) {
        if (mounted) _showErrorDialog('Gagal memproses data laporan: $e');
      } finally {
        if (mounted) {
          setState(() => _isSubmitting = false);
        }
      }
  }

  void _showErrorDialog(String message) {
    AppFeedbackDialog.show(
      context,
      type: AppFeedbackType.error,
      title: 'Gagal Mengirim',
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
        syncProvider.pendingOfflineKeuanganForPaket(_package.id);
    final double sisaPlafonEfektif = _package.effectiveSisaPlafonKendali(
      pendingOfflineKeuangan: pendingOfflineKeuangan,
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
          'Input Progres Kendali',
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
                // ── Package Info Header Card ─────────────────────────────────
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
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'ID Paket: ${widget.package.id}',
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
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.location_on_rounded,
                              size: 13, color: AppColors.textSecondaryOf(context)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _package.lokasi ?? '-',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppColors.textSecondaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── GPS Status Bar ───────────────────────────────────────────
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

                // ── Realisasi Fisik Section ──────────────────────────────────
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
                              _hasUserEditedProgres = true;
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
                            setState(() {
                              _hasUserEditedProgres = true;
                              _progresFisik = parsed;
                            });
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

                // ── Nilai Tagihan Keuangan Section ───────────────────────────
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Input Nominal Tagihan Baru (Rp)',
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

                      // Informasi Plafon Anggaran Proyek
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

                // ── Catatan Section ──────────────────────────────────────────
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

                // ── Foto 1 (Wajib) Section ───────────────────────────────────
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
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
                              color: AppColors.error.withAlpha(25),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '*Required',
                              style: GoogleFonts.robotoMono(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Watermark Preview Foto 1
                      WatermarkPreview(
                        imagePath: _foto1Path,
                        latitude: _latitude,
                        longitude: _longitude,
                        accuracy: _gpsAccuracy,
                        hasLocation: _hasLocation,
                        timestamp: _currentTimestamp,
                        packageName: widget.package.packageName,
                        kegiatanName: widget.package.kegiatan,
                        previewTitle: 'Foto 1 Dokumentasi',
                        errorText: _foto1Error,
                        onPickCamera: () => _pickImage(1),
                        onRemove: _foto1Path != null
                            ? () => setState(() {
                                  _foto1Path = null;
                                  if (_hasTriedSubmit) {
                                    _foto1Error = 'Foto 1 dokumentasi wajib diambil';
                                  }
                                })
                            : null,
                      ),
                      const SizedBox(height: 6),

                      // Status watermark burn
                      if (_foto1Path != null)
                        _buildWatermarkBadge(_foto1Watermarked),
                      const SizedBox(height: 10),

                      // Info 1 field
                      IosTextField(
                        label: 'Keterangan Foto 1 (info1)',
                        hint:
                            'Contoh: Kondisi jembatan tampak depan, progres 70%...',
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

                // ── Foto 2 (Opsional) Section ────────────────────────────────
                IosCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Foto 2 Dokumentasi',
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
                              'Optional',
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

                      // Watermark Preview Foto 2 (sama seperti foto 1)
                      WatermarkPreview(
                        imagePath: _foto2Path,
                        latitude: _latitude,
                        longitude: _longitude,
                        accuracy: _gpsAccuracy,
                        hasLocation: _hasLocation,
                        timestamp: _currentTimestamp,
                        packageName: widget.package.packageName,
                        kegiatanName: widget.package.kegiatan,
                        previewTitle: 'Foto 2 Dokumentasi',
                        onPickCamera: () => _pickImage(2),
                        onRemove: _foto2Path != null
                            ? () => setState(() => _foto2Path = null)
                            : null,
                      ),
                      const SizedBox(height: 6),

                      // Status watermark burn foto 2
                      if (_foto2Path != null)
                        _buildWatermarkBadge(_foto2Watermarked),
                      const SizedBox(height: 10),

                      // Info 2 field (hanya aktif jika foto 2 ada)
                      AnimatedOpacity(
                        opacity: 1.0,
                        duration: const Duration(milliseconds: 300),
                        child: IosTextField(
                          label: 'Keterangan Foto 2 (info2)',
                          hint:
                              'Contoh: Detail penulangan beton, tampak samping...',
                          controller: _info2Controller,
                          prefixIcon: Icons.info_outline_rounded,
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ── Submit Button ────────────────────────────────────────────
                IosButton(
                  label: !canWrite
                      ? 'Mode Baca Saja (${authProvider.roleName})'
                      : (_isProcessingPhoto
                          ? 'Memproses Foto...'
                          : (_isSubmitting
                              ? 'Memproses Laporan...'
                              : 'Kirim Lembar Kendali')),
                  icon: Icons.cloud_upload_rounded,
                  isLoading: _isSubmitting || paketProvider.isLoading,
                  onPressed: (!canWrite ||
                          _isProcessingPhoto ||
                          _isSubmitting ||
                          paketProvider.isLoading)
                      ? null
                      : _submitProgressToApi,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Watermark Status Badge ───────────────────────────────────────────────────

  Widget _buildWatermarkBadge(bool isWatermarked) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isWatermarked
            ? AppColors.success.withAlpha(20)
            : Colors.orange.withAlpha(20),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isWatermarked
              ? AppColors.success.withAlpha(80)
              : Colors.orange.withAlpha(80),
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
            color: isWatermarked ? AppColors.success : Colors.orange,
          ),
          const SizedBox(width: 5),
          Text(
            isWatermarked
                ? 'Watermark ter-burn ke file foto ✓'
                : 'Watermark belum diterapkan ke file',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isWatermarked ? AppColors.success : Colors.orange.shade700,
            ),
          ),
        ],
      ),
    );
  }
}
