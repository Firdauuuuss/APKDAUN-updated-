# Catatan Perkembangan Aplikasi

## Tahap 4 - v0.4.0 (kandidat akhir, belum diuji di perangkat)
Penyempurnaan berdasarkan daftar kekurangan Laporan Tahap 3.

- Ukuran teks isi pada halaman dinaikkan ke minimal 14 sp (E-03).
- Menambahkan tautan "Lihat semua" di Beranda yang membuka tab Riwayat
  (E-04).
- Halaman Hasil Deteksi: tombol "Selesai" diganti "Riwayat" sesuai
  rancangan Tahap 2 (E-04).
- Riwayat kosong kini memiliki tombol "Periksa Daun" (E-04).
- Kata sandi disimpan dengan SHA-256 ber-salt acak per akun dengan
  pengulangan; akun lama otomatis ditingkatkan saat login (E-05).
- Menambahkan `docs/PLATFORM_SETUP.md` (izin iOS, langkah build APK,
  cara mengaktifkan ML API) (E-06).
- Menambahkan `test/auth_service_test.dart` (6 uji) dan
  `test/confidence_bar_test.dart` (2 uji) (E-07).
- Menambahkan `lib/core/shell_navigation.dart` untuk berpindah tab dari
  halaman mana pun.

### Belum diselesaikan
- Deteksi masih memakai `MockMlApiService` (E-01).
- Belum ada pengecekan foto bukan daun atau tanaman tidak cocok (E-02);
  butuh model/API.
- Riwayat masih di SharedPreferences (belum SQLite).

## Tahap 3 - v0.3.0 (MVP)
Implementasi awal berdasarkan rancangan Laporan Tahap 2.

- Menyiapkan struktur proyek dengan pemisahan `ui/`, `providers/`,
  `data/`, `services/`, dan `models/`.
- Implementasi autentikasi lokal: registrasi, login, sesi tersimpan,
  dan logout (F-01).
- Implementasi alur pemeriksaan daun end-to-end: pilih tanaman, ambil
  foto (kamera/galeri), validasi format, kompresi, pratinjau, kirim ke
  ML API, hingga hasil ditampilkan (F-02 - F-08).
- Implementasi penanganan keyakinan rendah dan galat jaringan dengan
  opsi coba lagi (F-09, F-10).
- Implementasi riwayat deteksi: simpan otomatis, lihat, dan hapus
  (F-11).
- Implementasi Pustaka Penyakit dengan pencarian dan filter tanaman
  (F-12).
- Implementasi halaman Profil (F-13).
- Menyediakan `MockMlApiService` agar seluruh alur dapat
  didemonstrasikan tanpa backend ML sungguhan, berdampingan dengan
  kerangka `RestMlApiService` yang siap dipakai saat backend tersedia.
- Menambahkan pengujian unit awal untuk lapisan validasi
  (`test/validators_test.dart`).

### Diketahui perlu ditindaklanjuti
- Mengganti `MockMlApiService` dengan `RestMlApiService` setelah
  backend ML API tersedia.
- Memindahkan akun pengguna dari penyimpanan lokal ke layanan
  autentikasi sungguhan (mis. Firebase Auth atau backend sendiri) bila
  dibutuhkan multi-perangkat.
- Mengisi data pustaka penyakit dari referensi pertanian yang dapat
  dipertanggungjawabkan.
- Menambahkan pengujian widget/integrasi untuk alur pemeriksaan daun.
