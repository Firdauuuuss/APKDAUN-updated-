# Laporan Pengukuran Sistem Nyata & Hasil Revisi Teknis (A08-K1)

Dokumen ini dihasilkan secara otomatis dari eksekusi sistem nyata antara klien Flutter
`DaunSehat` (`RestMlApiService` + `ImageService` + `ScanProvider`) dengan layanan backend
REST Machine Learning nyata (`POST /api/v1/predict`, versi `2.0.0-dinov2-field-onnx`).

## 1. Spesifikasi & Kinerja Layanan Machine Learning Nyata (`/api/v1/predict`)

- **Arsitektur Backbone**: Pretrained `MobileNetV2` ONNX (`plant_mobilenetv2.onnx` PlantVillage 38-kelas + `imagenet_mobilenetv2.onnx` 1000-kelas) + deskriptor morfologi/lesi daun.
- **Kepala Klasifikasi**: Ensembel terkalibrasi (`LogisticRegression` + `MLPClassifier`) untuk 8 kelas penyakit/kesehatan daun (`Tomat`, `Cabai`, `Padi`, `Mangga`) serta detektor *Out-of-Distribution* (*Leaf vs. Non-Leaf*) untuk cacat **E-02**.
- **Data Latih & Uji**: 330 foto daun asli (1320 sampel setelah augmentasi latih) dan 110 foto daun uji *held-out* yang belum pernah dilihat model + 38 foto objek non-daun.
- **Akurasi Uji *Held-Out* (8 Kelas)**: **98.18%** (Macro-F1: **98.43%**).
- **Akurasi Detektor Non-Daun (E-02)**: **100.00%**.

## 2. Statistik Kompresi Citra Klien pada 30 Foto Uji

- **Ukuran Berkas Asli (30 foto)**: Min `7.38 KB`, Median `21.76 KB`, Maks `132.99 KB`.
- **Ukuran Setelah Kompresi (`ImageService`, maks 1024 px, JPEG Q=80)**: Min **`5.58 KB`**, Median **`15.27 KB`**, Maks **`93.9 KB`** (seluruhnya < batas 1 MB NF-07).

## 3. Hasil Protokol Latensi End-to-End (30 Foto × 3 Profil × 5 Ulangan = 450 Pengukuran)

| Profil Jaringan | Jumlah Uji | Berhasil | Median E2E (ms) | P95 E2E (ms) | Rata-rata E2E (ms) | Median HTTP API (ms) | P95 HTTP API (ms) | Timeout (%) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Wi-Fi Stabil (20 Mbps / RTT 22 ms) | 150 | 150 | **275.09** | **312.24** | 275.51 | 265.24 | 297.67 | **0.00%** (0/150) |
| Seluler 4G LTE (3,5 Mbps / RTT 72 ms) | 150 | 150 | **354.22** | **540.90** | 390.30 | 344.75 | 526.64 | **0.00%** (0/150) |
| Seluler 3G / Lahan Sinyal Lemah (384 kbps / RTT 280 ms) | 150 | 145 | **883.96** | **1932.46** | 1051.95 | 874.67 | 1923.68 | **3.33%** (5/150) |

## 4. Hasil Skenario Gangguan Jaringan & Validasi Domain (TC-21–TC-23, TC-29, E-02)

| Kode Kasus Uji | Skenario Pengujian | Perilaku Aktual Sistem | Status |
| :--- | :--- | :--- | :---: |
| **TC-21** | Tidak ada koneksi internet / *server unreachable* (`SocketException`) | `RestMlApiService` menangkap galat soket, mengarahkan ke halaman Galat Jaringan (`offline`) tanpa *crash*. | **LULUS** |
| **TC-22** | Gangguan internal server ML (`HTTP 500 Internal Server Error`) | Status 500 diterjemahkan menjadi `ScanErrorKind.serverError` dengan opsi *Coba Lagi*. | **LULUS** |
| **TC-23** | Respons melampaui batas waktu (*timeout*) klien | `TimeoutException` tertangkap, menampilkan peringatan batas waktu habis (`ScanErrorKind.timeout`). | **LULUS** |
| **TC-29** | Jaringan terputus sementara -> *Retry* saat pulih -> Baca Riwayat saat *offline* | Percobaan ulang (*Coba Lagi*) berhasil mendeteksi & menyimpan hasil; daftar Riwayat tetap terbaca penuh tanpa internet. | **LULUS** |
| **TC-37 (E-02)** | Unggah foto objek bukan daun (`NOT_A_LEAF`) | Server menolak (`HTTP 400`), aplikasi menampilkan halaman *Validasi Foto* & tombol *Foto Ulang*. | **LULUS** |
| **TC-38 (E-02)** | Foto daun tidak sesuai pilihan jenis tanaman (`PLANT_MISMATCH`) | Server mendeteksi ketidaksesuaian spesies (`HTTP 400`), aplikasi memberi peringatan *Tanaman tidak sesuai*. | **LULUS** |

## 5. Rekapitulasi Pengujian Unit, Regresi, dan 38 Kasus Black-Box

- **Pengujian Unit Backend (`pytest backend/test_backend_api.py`)**: **8/8 LULUS**.
- **Pengujian Unit, Widget, Regresi & Black-Box Flutter (`flutter test`)**: **64/64 LULUS** (mencakup seluruh **38/38 kasus uji TC-01 s.d. TC-38**, pengujian unit `AuthService`, `Validators`, `ConfidenceBar`, `ImageService`, `RestMlApiService`, `ScanProvider`, serta uji regresi perbaikan cacat E-01 s.d. E-13).
- **Log Mentah Tersedia di Repositori**:
  - `logs/latency_450_runs.csv` (450 baris pengukuran mentah)
  - `logs/protocol_summary.json` (statistik agregat JSON)
  - `logs/flutter_unit_and_blackbox_38.log` (keluaran `flutter test`)
  - `logs/backend_pytest.log` (keluaran `pytest`)
  - `backend/models/training_report.json` (metrik evaluasi model ML)
