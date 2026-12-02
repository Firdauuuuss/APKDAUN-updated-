# Pengaturan Platform, Server ML, dan Pembuatan APK

## 1. Menjalankan Backend REST Machine Learning (`/api/v1/predict`)

Pastikan Python 3.11+ tersedia. Dari root proyek:

```powershell
python -m venv backend\.venv
.\backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt

# Bila model belum diunduh/dilatih:
.\backend\.venv\Scripts\python.exe backend\download_assets.py
.\backend\.venv\Scripts\python.exe backend\fill_remaining_classes.py
.\backend\.venv\Scripts\python.exe -m backend.train_model

# Jalankan server REST ML (akses dari jaringan lokal/Wi-Fi untuk HP fisik):
.\backend\.venv\Scripts\python.exe -m uvicorn backend.app:app --host 0.0.0.0 --port 8000
```

Cek kesiapan server melalui `http://127.0.0.1:8000/api/v1/health`.

## 2. Membangun APK Android untuk Uji Multi-Perangkat & UAT (A08-M3)

Izin `android.permission.INTERNET` dan `android:usesCleartextTraffic="true"` telah dikonfigurasi di `android/app/src/main/AndroidManifest.xml`.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Berkas keluaran: `build/app/outputs/flutter-apk/app-release.apk`.

### Menghubungkan ≥ 2 Perangkat Android Fisik ke Server ML:
1. Hubungkan laptop (tempat `uvicorn` berjalan) dan ponsel Android ke jaringan Wi-Fi / Hotspot yang sama.
2. Catat alamat IP lokal laptop (`ipconfig`, misalnya `192.168.1.10`).
3. Buka aplikasi **DaunSehat** di masing-masing ponsel → buka tab **Profil** → ketuk **Pengaturan Server ML** → masukkan `http://192.168.1.10:8000` → ketuk **Tes Koneksi** → **Simpan**.

## 3. Menjalankan Ulang Protokol Evaluasi Latensi 450 Kombinasi

```powershell
.\backend\.venv\Scripts\python.exe -m backend.run_full_protocol
```

Hasil log tersimpan otomatis di folder `logs/`:
- `logs/latency_450_runs.csv`
- `logs/protocol_summary.json`
- `logs/LAPORAN_PENGUJIAN_REVISI.md`
