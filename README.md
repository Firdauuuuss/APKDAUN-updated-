# DaunSehat — Aplikasi Deteksi Penyakit Daun Tanaman (Flutter + REST Machine Learning)

Implementasi lengkap aplikasi **DaunSehat** berbasis Flutter yang terintegrasi dengan layanan backend **REST Machine Learning nyata (`POST /api/v1/predict`)** untuk mendeteksi penyakit daun tanaman pertanian (Tomat, Cabai, Padi, dan Mangga), dilengkapi evaluasi latensi *end-to-end* pada tiga profil jaringan serta mekanisme ketahanan gangguan jaringan.

## Arsitektur Sistem

1. **Klien Mobile (`lib/` — Flutter)**:
   - `ui/`: Antarmuka pengguna (`screens/` & `widgets/`) tanpa logika bisnis langsung.
   - `providers/`: Logika aplikasi & *state management* (`AuthProvider`, `ScanProvider`, `HistoryProvider`).
   - `services/`: Layanan eksternal (`RestMlApiService` untuk komunikasi HTTP multipart + pengukuran latensi `Stopwatch`, `ImageService` untuk validasi & kompresi JPEG ≤ 1024 px, `AuthService` dengan SHA-256 *salted*).
   - `data/`: Repositori lokal (`DetectionRepository`, `DiseaseRepository`, `SessionRepository`, `ApiConfigRepository`).
   - `models/` & `core/`: Model data murni, konstanta, tema, dan *exception* terstruktur.

2. **Backend Machine Learning (`backend/` — FastAPI + ONNX Runtime + Scikit-Learn)**:
   - Menggunakan ekstraktor fitur *deep learning* CNN `MobileNetV2` ONNX (`onnx-community/mobilenet_v2_1.0_224-plant-disease-identification-ONNX` + `onnxmodelzoo/mobilenetv2-12`) yang digabungkan dengan deskriptor morfologi/lesi daun.
   - Ensembel klasifikasi terkalibrasi (`LogisticRegression` + `MLPClassifier`) untuk 8 kelas daun:
     - `Tomato_Late_blight`, `Tomato_healthy`
     - `Pepper_Bacterial_spot`, `Pepper_healthy`
     - `Rice_Blast`, `Rice_healthy`
     - `Mango_Anthracnose`, `Mango_healthy`
   - Detektor *Out-of-Distribution* (*Leaf vs. Non-Leaf*) dan verifikasi kesesuaian spesies tanaman (`NOT_A_LEAF` & `PLANT_MISMATCH`) untuk menangani **E-02**.

## Cara Menjalankan

### 1. Jalankan Server REST Machine Learning
```powershell
.\backend\.venv\Scripts\python.exe -m uvicorn backend.app:app --host 0.0.0.0 --port 8000
```

### 2. Jalankan Aplikasi Flutter
```powershell
flutter pub get
flutter run
```
> Untuk pengujian pada ponsel Android fisik (UAT & uji kompatibilitas lintas perangkat), buka menu **Profil → Pengaturan Server ML** di aplikasi dan masukkan alamat IP lokal komputer server (misalnya `http://192.168.1.10:8000`).

### 3. Jalankan Seluruh Pengujian & Protokol Evaluasi Latensi
```powershell
# Uji unit backend API (8 pengujian)
.\backend\.venv\Scripts\python.exe -m pytest backend\test_backend_api.py -v

# Uji unit, widget, regresi & 38 kasus black-box Flutter (64 pengujian)
flutter test

# Protokol evaluasi latensi end-to-end (30 foto × 3 profil × 5 ulangan = 450 kombinasi)
# beserta skenario gangguan jaringan TC-21–TC-23, TC-29, TC-37, dan TC-38
.\backend\.venv\Scripts\python.exe -m backend.run_full_protocol
```

## Log Pengujian & Artefak Evaluasi (`logs/`)

Seluruh bukti eksekusi pengujian disimpan di dalam repositori pada direktori `logs/`:
- `logs/LAPORAN_PENGUJIAN_REVISI.md`: Ringkasan metrik akurasi ML, kompresi citra, tabel Median/P95/% Timeout latensi 450 uji, dan status skenario gangguan jaringan.
- `logs/latency_450_runs.csv`: Data mentah 450 percobaan *end-to-end*.
- `logs/protocol_summary.json`: Rekapitulasi statistik terstruktur dalam format JSON.
- `logs/flutter_unit_and_blackbox_38.log`: Log eksekusi 64 pengujian Flutter (`TC-01` s.d. `TC-38` + uji unit & regresi).
- `logs/backend_pytest.log`: Log eksekusi pengujian endpoint `/api/v1/predict` & `/api/v1/health`.
- `backend/models/training_report.json`: Laporan pelatihan & evaluasi model ML pada *held-out test set*.
