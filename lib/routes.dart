/// Kumpulan nama rute (named routes) tingkat atas, dipakai oleh
/// `MaterialApp.routes` pada `lib/app.dart`. Dikumpulkan di satu tempat
/// agar nama rute tidak tersebar sebagai string literal.
///
/// Halaman pada alur pemeriksaan daun (Periksa Daun, Pratinjau,
/// Memproses, Hasil, Keyakinan Rendah, Galat Jaringan) sengaja TIDAK
/// didaftarkan sebagai named route di sini. Halaman-halaman tersebut
/// tidak menerima argumen dari luar - seluruh datanya diambil dari
/// `ScanProvider` - sehingga dibuka langsung melalui
/// `Navigator.push(MaterialPageRoute(...))` dari halaman sebelumnya
/// (lihat `lib/ui/screens/scan/`), sesuai urutan pada diagram alur
/// Laporan Tahap 2 Gambar 2 dan 3.
class Routes {
  Routes._();

  static const splash = '/';
  static const login = '/login';
  static const register = '/register';

  /// Kerangka aplikasi berisi navigasi bawah (Beranda, Riwayat, Pindai,
  /// Pustaka, Profil) - lihat `MainShell`.
  static const main = '/main';
}
