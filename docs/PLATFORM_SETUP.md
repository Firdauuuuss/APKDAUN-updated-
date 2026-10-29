# Pengaturan Platform dan Pembuatan APK

Repositori ini tidak menyertakan folder `android/` dan `ios/`. Buat sekali:

```bash
flutter create .
flutter pub get
```

## Android (APK kandidat akhir)

```bash
flutter clean
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Hasil: `build/app/outputs/flutter-apk/app-release.apk`.

`image_picker` untuk Android tidak memerlukan izin tambahan di
`AndroidManifest.xml` untuk kamera dan galeri pada penggunaan standar.
Bila APK akan memanggil ML API lewat HTTP (bukan HTTPS), tambahkan
`android:usesCleartextTraffic="true"` pada tag `<application>` dan pastikan
izin internet ada di `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
```

## iOS (opsional)

Tambahkan kunci berikut pada `ios/Runner/Info.plist`, di dalam `<dict>`:

```xml
<key>NSCameraUsageDescription</key>
<string>DaunSehat memakai kamera untuk memotret daun tanaman.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>DaunSehat memakai galeri untuk memilih foto daun.</string>
```

## Mengaktifkan ML API sungguhan

1. Isi `AppConfig.mlApiBaseUrl` di `lib/core/constants.dart`.
2. Di `lib/providers/scan_provider.dart`, ganti `MockMlApiService()` menjadi
   `RestMlApiService()` pada konstruktor `ScanProvider`.
3. Uji dengan kasus TC-18 sampai TC-24, TC-37, dan TC-38 pada Laporan Tahap 4.
