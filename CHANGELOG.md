# Catatan Perkembangan Aplikasi

## Tahap 5 - v1.0.0 (Revisi Integrasi REST Machine Learning Nyata & Protokol Latensi)
Penyelesaian revisi kritis (`A08-K1`) dan kesiapan teknis multi-perangkat (`A08-M3`).

- **Layanan Backend REST Machine Learning Nyata (`backend/`) (E-01)**:
  - Membangun server FastAPI (`POST /api/v1/predict` & `GET /api/v1/health`) menggunakan ekstraktor fitur CNN *pretrained* `MobileNetV2` ONNX (`plant_mobilenetv2.onnx` + `imagenet_mobilenetv2.onnx`) serta ensembel klasifikasi terkalibrasi (`LogisticRegression` + `MLPClassifier`) yang dilatih pada 8 kelas citra daun asli (Tomat, Cabai, Padi, Mangga).
  - Mengganti layanan default `ScanProvider` dari `MockMlApiService` ke `RestMlApiService`.
- **Validasi Foto Bukan Daun & Ketidaksesuaian Tanaman (E-02)**:
  - Menambahkan detektor *Out-of-Distribution* (*Leaf vs. Non-Leaf*) dan verifikasi kesesuaian spesies tanaman (`NOT_A_LEAF` & `PLANT_MISMATCH`) di backend dan lapisan UI (`NetworkErrorScreen` mode *Validasi Foto*).
- **Perbaikan Bug & Ketahanan Jaringan (TC-21–TC-23, TC-29)**:
  - Memperbaiki bug `LowConfidenceScreen` yang sebelumnya menampilkan `0%` karena `resultConfidence` belum terisi sebelum `_finalize`.
  - Memperbaiki `ImageService.validateAndCompress` agar menangkap `ImageException` pada berkas non-gambar/rusak dan mengonversinya menjadi `InvalidImageException`.
  - Membedakan tampilan halaman galat untuk kondisi *offline* (`TC-21`), gangguan server HTTP 500 (`TC-22`), dan batas waktu habis/*timeout* 30 detik (`TC-23`).
- **Pengukuran Latensi Aktual & Konfigurasi Lintas Perangkat (A08-K1, A08-M3)**:
  - Menambahkan `Stopwatch` di `RestMlApiService` dan `ScanProvider` untuk mencatat waktu kompresi, waktu HTTP API, dan waktu *end-to-end* (`latencyMs`).
  - Menambahkan izin `INTERNET` dan `usesCleartextTraffic="true"` pada `AndroidManifest.xml` serta fitur **Pengaturan Server ML** di halaman Profil agar pengujian pada ≥ 2 perangkat Android fisik dan UAT petani dapat terhubung ke server LAN/cloud tanpa *rebuild* APK.
- **Eksekusi Pengujian Lengkap & Protokol 450 Kombinasi**:
  - Menjalankan 64 pengujian otomatis Flutter (`test/`, mencakup seluruh 38 kasus uji *black-box* `TC-01` s.d. `TC-38`, uji unit, dan uji regresi) serta 8 pengujian API backend (`pytest`).
  - Menjalankan protokol latensi **30 foto asli × 3 profil jaringan × 5 ulangan = 450 kombinasi** dan menyimpan seluruh log di folder `logs/`.

## Tahap 4 - v0.4.0 (kandidat akhir)
Penyempurnaan berdasarkan daftar kekurangan Laporan Tahap 3.

- Ukuran teks isi pada halaman dinaikkan ke minimal 14 sp (E-03).
- Menambahkan tautan "Lihat semua" di Beranda yang membuka tab Riwayat (E-04).
- Halaman Hasil Deteksi: tombol "Selesai" diganti "Riwayat" sesuai rancangan Tahap 2 (E-04).
- Riwayat kosong kini memiliki tombol "Periksa Daun" (E-04).
- Kata sandi disimpan dengan SHA-256 ber-salt acak per akun dengan pengulangan; akun lama otomatis ditingkatkan saat login (E-05).
- Menambahkan `docs/PLATFORM_SETUP.md` (izin iOS, langkah build APK, cara mengaktifkan ML API) (E-06).
- Menambahkan `test/auth_service_test.dart` (6 uji) dan `test/confidence_bar_test.dart` (2 uji) (E-07).
- Menambahkan `lib/core/shell_navigation.dart` untuk berpindah tab dari halaman mana pun.

## Tahap 3 - v0.3.0 (MVP)
Implementasi awal berdasarkan rancangan Laporan Tahap 2.
