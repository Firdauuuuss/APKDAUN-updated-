# DaunSehat — Tahap 4 (kandidat akhir)

Implementasi awal (Minimum Viable Product) aplikasi **DaunSehat**: aplikasi
Flutter untuk mendeteksi penyakit daun tanaman dari foto, terintegrasi
dengan Machine Learning (ML) API. Proyek ini adalah kelanjutan dari
Laporan Tahap 1 (analisis kebutuhan) dan Laporan Tahap 2 (perancangan)
Kelompok 8.

## Cara menjalankan

Proyek ini dibuat tanpa folder platform (`android/`, `ios/`, dsb.) karena
disusun di luar Flutter SDK. Jalankan sekali di root proyek untuk
membuatnya:

```bash
flutter create .
flutter pub get
flutter run
```

Perintah `flutter create .` aman dijalankan pada proyek yang sudah ada —
perintah ini hanya menambahkan folder platform yang belum ada dan tidak
menimpa `lib/` maupun `pubspec.yaml`.

Langkah build APK dan pengaturan platform: lihat `docs/PLATFORM_SETUP.md`.

Untuk menjalankan pengujian:

```bash
flutter test
```

## Status fitur (MVP Tahap 3)

| Fitur | Status | Kode kebutuhan |
|---|---|---|
| Registrasi & Login | Selesai (akun lokal di perangkat) | F-01 |
| Pilih tanaman & ambil/pilih foto | Selesai | F-02, F-03, F-05 |
| Validasi format & kompresi gambar | Selesai | F-04 |
| Kirim ke ML API & tampilkan proses | Selesai (ML API memakai **mock**, lihat di bawah) | F-06 |
| Hasil deteksi + rekomendasi | Selesai | F-07, F-08 |
| Peringatan keyakinan rendah | Selesai | F-09 |
| Penanganan galat jaringan | Selesai | F-10 |
| Riwayat deteksi (lihat & hapus) | Selesai | F-11 |
| Pustaka penyakit | Selesai | F-12 |
| Profil & keluar | Selesai | F-13 |

## Mengapa ML API memakai implementasi mock?

Backend ML API sungguhan belum tersedia pada tahap ini. Agar seluruh
alur F-06 sampai F-10 tetap dapat dijalankan dan didemonstrasikan secara
end-to-end, `lib/services/ml_api_service.dart` berisi:

- `MlApiService` — kontrak abstrak (interface).
- `MockMlApiService` — implementasi tiruan yang dipakai saat ini
  (`lib/app.dart` melalui `ScanProvider`); mensimulasikan jeda jaringan,
  sesekali keyakinan rendah, dan sesekali galat jaringan.
- `RestMlApiService` — implementasi nyata yang memanggil
  `POST /api/v1/predict` sesuai rancangan kontrak API pada Laporan
  Tahap 1. Siap dipakai dengan mengganti satu baris di
  `ScanProvider(mlApiService: RestMlApiService())`.

## Arsitektur & pemisahan komponen

```
lib/
  core/        Konstanta, tema, dan exception bersama
  models/      Struktur data murni (Plant, Disease, Detection, AppUser)
  services/    Layanan eksternal: AuthService, ImageService, MlApiService
  data/        Repository pengelolaan data (penyimpanan lokal)
  providers/   Logika aplikasi (ChangeNotifier) - penghubung UI & data/service
  ui/
    screens/   Halaman (hanya membaca/memanggil provider, tanpa logika bisnis)
    widgets/   Komponen antarmuka yang dipakai ulang
```

Aturan ketergantungan: `ui/` → `providers/` → `services/` & `data/` →
`models/`. Widget pada `ui/screens` tidak pernah memanggil
`SharedPreferences`, `http`, atau `image_picker` secara langsung — semua
melalui provider, sesuai arahan pemisahan "komponen antarmuka, logika
aplikasi, pengelolaan data, dan layanan".

## Pengelolaan data

Karena backend belum tersedia, data berikut disimpan secara lokal pada
perangkat memakai `SharedPreferences` (lihat `lib/data/`), sesuai
keputusan pada Laporan Tahap 2 bagian 4.1:

- Akun pengguna & sesi login (`AuthService`, `SessionRepository`).
- Riwayat deteksi (`DetectionRepository`), termasuk berkas foto hasil
  kompresi yang disalin ke direktori dokumen aplikasi.
- Data penyakit & tanaman (`DiseaseRepository`) disimpan sebagai daftar
  statis di dalam kode sebagai sumber data awal MVP.

## Validasi masukan pengguna

- Form Login/Registrasi memakai `Form` + `TextFormField` dengan aturan
  pada `lib/ui/widgets/validators.dart` (format email, panjang kata
  sandi minimal 8 karakter, kecocokan ulang kata sandi).
- Pemilihan foto divalidasi formatnya (`ImageService.validateImage`)
  sebelum dikompresi dan dikirim.

## Keterbatasan MVP ini

- Akun & sesi disimpan lokal (bukan di server) — cocok untuk demonstrasi
  MVP, bukan untuk produksi multi-perangkat.
- ML API masih berupa mock; gantikan dengan `RestMlApiService` setelah
  backend tersedia.
- Data penyakit/tanaman masih statis di dalam kode (`DiseaseRepository`),
  belum bersumber dari referensi pertanian yang terverifikasi.

Lihat `CHANGELOG.md` untuk catatan perkembangan per iterasi.
