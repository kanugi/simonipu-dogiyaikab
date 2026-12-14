# Panduan Palet Warna (Color Palette Guide)
## Aplikasi SIMONI PU Android (Tahun Anggaran 2026)
### Dinas Pekerjaan Umum dan Penataan Ruang Kabupaten Dogiyai

Dokumen ini merupakan panduan spesifikasi dan dokumentasi teknis palet warna resmi yang diimplementasikan pada aplikasi mobile **SIMONI PU** (Sistem Informasi Monitoring Pekerjaan Umum). Seluruh nilai warna didefinisikan secara terpusat pada file [`lib/core/constants/app_colors.dart`](file:///d:/Learning_code/Flutter/simonipu/lib/core/constants/app_colors.dart).

---

## 1. Filosofi & Konsep Desain

Palet warna SIMONI PU mengusung konsep **Modern Material UI (Material 3)** dengan memadukan 4 (empat) pilar identitas visual:
1. **Biru Dinas PU (Royal & Navy Blue)**: Melambangkan wibawa kedinasan, integritas, dan stabilitas instansi Pekerjaan Umum.
2. **Ungu SIMONI Web (Royal & Indigo Purple)**: Diadopsi dari antarmuka portal web SIMONI PU untuk menjaga keselarasan identitas (*brand consistency*) antara sistem web dan mobile.
3. **Orange Lapangan & Gold PU (Vibrant Orange & Kuning Keemasan)**: Mencerminkan keselamatan konstruksi (*safety orange*), semangat operasional lapangan, dan aksen khas lambang PU.
4. **Slate Canvas & Neutral (Slate 900 - 50)**: Palet abu-abu kebiruan netral yang bersih, modern, dan memberikan tingkat keterbacaan tinggi (*high-contrast accessibility*).

---

## 2. Katalog Warna Lengkap

### A. Primary Colors (Biru Dinas PU)
Digunakan sebagai warna penanda utama aplikasi, header navigasi, tautan, dan elemen fokus.

| Nama Variabel | Kode Hex | Nilai Flutter | Representasi RGB | Peruntukan Utama pada UI |
| :--- | :---: | :--- | :---: | :--- |
| `primary` | `#1565C0` | `Color(0xFF1565C0)` | `rgb(21, 101, 192)` | Tombol utama, tab aktif, ikon utama, progress bar |
| `primaryDark` | `#0D47A1` | `Color(0xFF0D47A1)` | `rgb(13, 71, 161)` | Awal gradasi header curved, app bar status bar |
| `primaryLight` | `#E3F2FD` | `Color(0xFFE3F2FD)` | `rgb(227, 242, 253)` | Latar belakang chip filter aktif, container badge biru |

---

### B. Secondary Colors (Ungu SIMONI Web)
Diadopsi dari template web dinas untuk aksen gradasi header dan elemen penyeimbang visual.

| Nama Variabel | Kode Hex | Nilai Flutter | Representasi RGB | Peruntukan Utama pada UI |
| :--- | :---: | :--- | :---: | :--- |
| `secondary` | `#4A148C` | `Color(0xFF4A148C)` | `rgb(74, 20, 140)` | Akhir gradasi header utama, aksen bidang Cipta Karya |
| `secondaryMedium` | `#5E35B1` | `Color(0xFF5E35B1)` | `rgb(94, 53, 177)` | Ikon kategori sekunder, lencana bidang khusus |
| `secondaryLight` | `#EDE7F6` | `Color(0xFFEDE7F6)` | `rgb(237, 231, 246)` | Latar belakang kartu sekunder, tag chip ungu |

---

### C. Accent Colors (Orange Khas Lapangan & Gold PU)
Warna aksen berenergi tinggi untuk tombol tindakan lapangan (*Call to Action*), penanda proyek, dan identitas fisik PU.

| Nama Variabel | Kode Hex | Nilai Flutter | Representasi RGB | Peruntukan Utama pada UI |
| :--- | :---: | :--- | :---: | :--- |
| `accent` | `#F57C00` | `Color(0xFFF57C00)` | `rgb(245, 124, 0)` | Tombol "Input Progres" (CTA), floating action button |
| `accentDark` | `#E65100` | `Color(0xFFE65100)` | `rgb(230, 81, 0)` | Status hover/pressed tombol input, border aksen |
| `accentLight` | `#FFF3E0` | `Color(0xFFFFF3E0)` | `rgb(255, 243, 224)` | Latar kartu metrik progres, badge peringatan ringan |
| `goldPU` | `#FFB300` | `Color(0xFFFFB300)` | `rgb(255, 179, 0)` | Aksen logo PU, bintang penanda proyek prioritas |

---

### D. Canvas & Backgrounds (Permukaan Material 3)
Menyediakan latar belakang yang bersih, kontras, dan memisahkan setiap tingkat kedalaman (*elevation layering*).

| Nama Variabel | Kode Hex | Nilai Flutter | Representasi RGB | Peruntukan Utama pada UI |
| :--- | :---: | :--- | :---: | :--- |
| `background` | `#F8FAFC` | `Color(0xFFF8FAFC)` | `rgb(248, 250, 252)` | Latar belakang layar aplikasi (Slate Canvas 50) |
| `cardBackground` | `#FFFFFF` | `Color(0xFFFFFFFF)` | `rgb(255, 255, 255)` | Permukaan kartu paket pekerjaan, form input, modal |
| `modalBackground`| `#FFFFFF` | `Color(0xFFFFFFFF)` | `rgb(255, 255, 255)` | Dialog modal konfirmasi logout, dialog detail |
| `surfaceVariant` | `#F1F5F9` | `Color(0xFFF1F5F9)` | `rgb(241, 245, 249)` | Wadah kolom isian disabled, latar box placeholder foto |

---

### E. Typography & Text Colors (Slate Series)
Skema tipografi berbasis *Slate Gray* netral untuk kenyamanan membaca dalam waktu lama.

| Nama Variabel | Kode Hex | Nilai Flutter | Representasi RGB | Peruntukan Utama pada UI |
| :--- | :---: | :--- | :---: | :--- |
| `textPrimary` | `#0F172A` | `Color(0xFF0F172A)` | `rgb(15, 23, 42)` | Judul paket, nama pengguna, angka metrik (Slate 900) |
| `textSecondary`| `#475569` | `Color(0xFF475569)` | `rgb(71, 85, 105)` | Label sub-judul, nama rekanan, teks deskripsi (Slate 600) |
| `textMuted` | `#94A3B8` | `Color(0xFF94A3B8)` | `rgb(148, 163, 184)` | Placeholder input teks, caption tanggal kecil (Slate 400) |
| `textOnPrimary`| `#FFFFFF` | `Colors.white` | `rgb(255, 255, 255)` | Teks di atas tombol biru/orange dan header gradasi |

---

### F. Status & Notification Colors (Indikator Sinkronisasi & Deviasi)
Digunakan pada kartu antrean sinkronisasi offline, indikator deviasi kurva S, dan banner notifikasi sistem.

| Kategori Status | Warna Utama | Latar Belakang (*Bg*) | Peruntukan pada Fitur SIMONI PU |
| :--- | :---: | :---: | :--- |
| **Success / Synced** | `#10B981`<br>`Color(0xFF10B981)` | `#ECFDF5`<br>`Color(0xFFECFDF5)` | Lencana **Berhasil Tersinkron (Synced)**, banner "Semua Data Tersinkronisasi", deviasi positif. |
| **Warning / Pending** | `#F59E0B`<br>`Color(0xFFF59E0B)` | `#FFFBEB`<br>`Color(0xFFFFFBEB)` | Lencana **Menunggu Sinkronisasi (Pending)**, peringatan batas kontrak, deviasi ringan (-5%). |
| **Danger / Failed** | `#EF4444`<br>`Color(0xFFEF4444)` | `#FEF2F2`<br>`Color(0xFFFEF2F2)` | Lencana **Gagal Sinkronisasi (Failed)**, banner error login, border validasi salah, deviasi kritis (<-10%). |
| **Info / API** | `#0284C7`<br>`Color(0xFF0284C7)` | `#F0F9FF`<br>`Color(0xFFF0F9FF)` | Indikator koneksi API, info watermark GPS aktif, tips panduan pengisian. |

---

### G. Borders, Outlines & Elevation Shadows
Pengaturan garis tepi dan bayangan lembut (*soft shadows*) pengganti garis tebal kaku.

| Nama Variabel | Nilai Hex / RGBA | Peruntukan Utama pada UI |
| :--- | :--- | :--- |
| `borderLight` | `#E2E8F0` (`Slate 200`) | Garis tepi kartu paket pekerjaan, pembatas list item |
| `borderMedium` | `#CBD5E1` (`Slate 300`) | Garis tepi kolom input teks normal (unfocused) |
| `shadowColor` | `Color(0x0C0F172A)` (`rgba(15, 23, 42, 0.05)`) | Bayangan halus kartu beranda & form input |
| `shadowElevated`| `Color(0x180F172A)` (`rgba(15, 23, 42, 0.10)`) | Bayangan tombol mengambang (*floating*) & bottom dock |

---

## 3. Skema Gradasi (*Gradients*)

```dart
// 1. Header Melengkung Utama (Curved Dashboard Header)
static const LinearGradient headerGradient = LinearGradient(
  colors: [Color(0xFF0D47A1), Color(0xFF4A148C)], // Deep Navy PU -> Deep Royal Purple
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// 2. Tombol Aksi Lapangan (CTA Action Gradient)
static const LinearGradient accentGradient = LinearGradient(
  colors: [Color(0xFFF57C00), Color(0xFFFF9800)], // Vibrant PU Orange -> Amber Orange
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
);

// 3. Kartu Ringkasan Metrik (Blue Metric Card)
static const LinearGradient blueGradient = LinearGradient(
  colors: [Color(0xFF1E88E5), Color(0xFF1565C0)], // Bright Blue -> Royal Ocean Blue
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
```

---

## 4. Panduan Penggunaan dalam Kode (*Code Usage*)

### A. Menggunakan Warna Dasar pada Komponen
```dart
import 'package:simonipu/core/constants/app_colors.dart';

// Tombol Aksi Utama
ElevatedButton(
  style: ElevatedButton.styleFrom(
    backgroundColor: AppColors.accent,
    foregroundColor: AppColors.textOnPrimary,
  ),
  onPressed: () {},
  child: const Text('Input Progres'),
);

// Teks Judul Kontras Tinggi
Text(
  'Rehabilitasi Jembatan',
  style: TextStyle(
    color: AppColors.textPrimary,
    fontWeight: FontWeight.bold,
  ),
);
```

### B. Membuat Lencana Status Sinkronisasi
```dart
Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  decoration: BoxDecoration(
    color: isSynced ? AppColors.successBg : AppColors.warningBg,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(
      color: (isSynced ? AppColors.success : AppColors.warning).withAlpha(60),
    ),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        isSynced ? Icons.check_circle_rounded : Icons.schedule_rounded,
        size: 13,
        color: isSynced ? AppColors.success : AppColors.warning,
      ),
      const SizedBox(width: 5),
      Text(
        isSynced ? 'Tersinkron' : 'Menunggu Sync',
        style: TextStyle(
          color: isSynced ? AppColors.success : AppColors.warning,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    ],
  ),
);
```

---

## 5. Ringkasan Quick Reference (Tabel Nilai Hex)

```text
[ PRIMARY ]
#1565C0 ── Primary Blue (Royal Ocean)
#0D47A1 ── Primary Dark (Deep Navy)
#E3F2FD ── Primary Light (Soft Tint)

[ SECONDARY ]
#4A148C ── Secondary Purple (Royal Purple)
#5E35B1 ── Secondary Medium (Indigo Purple)
#EDE7F6 ── Secondary Light (Soft Lavender)

[ ACCENT & BRAND ]
#F57C00 ── Accent Orange (Vibrant PU)
#E65100 ── Accent Dark (Deep Orange)
#FFF3E0 ── Accent Light (Soft Orange Tint)
#FFB300 ── Gold PU (Kuning Emas)

[ SURFACE & TEXT ]
#F8FAFC ── Canvas Background (Slate 50)
#FFFFFF ── Card / Surface (Pure White)
#0F172A ── Text Primary (Slate 900)
#475569 ── Text Secondary (Slate 600)
#94A3B8 ── Text Muted (Slate 400)

[ STATUS ]
#10B981 / #ECFDF5 ── Success (Synced)
#F59E0B / #FFFBEB ── Warning (Pending Sync)
#EF4444 / #FEF2F2 ── Danger / Error (Failed)
#0284C7 / #F0F9FF ── Info (API & Geotag)
```

---
*Dokumen ini diterbitkan sebagai standar acuan UI/UX Aplikasi SIMONI PU Tahun Anggaran 2026.*

