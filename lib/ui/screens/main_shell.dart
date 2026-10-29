import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/shell_navigation.dart';
import '../../providers/scan_provider.dart';
import 'history/history_screen.dart';
import 'home/beranda_screen.dart';
import 'library/disease_library_screen.dart';
import 'profile/profile_screen.dart';
import 'scan/scan_screen.dart';

/// Kerangka aplikasi setelah login: navigasi bawah dengan lima menu
/// (Beranda, Riwayat, Pindai, Pustaka, Profil), sesuai struktur
/// navigasi pada Laporan Tahap 2 (Gambar 5).
///
/// Tombol "Pindai" di tengah bukan tab biasa - ia membuka alur
/// pemeriksaan daun sebagai layar baru (push), bukan berganti konten
/// IndexedStack, karena alur tersebut memiliki beberapa langkah dan
/// tombol kembali tersendiri.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0; // indeks ke dalam _pages (Beranda, Riwayat, Pustaka, Profil)

  final _pages = const [
    BerandaScreen(),
    HistoryScreen(),
    DiseaseLibraryScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    ShellNavigation.request.addListener(_onTabRequested);
  }

  @override
  void dispose() {
    ShellNavigation.request.removeListener(_onTabRequested);
    super.dispose();
  }

  void _onTabRequested() {
    final target = ShellNavigation.request.value;
    if (target != null && target >= 0 && target < _pages.length) {
      setState(() => _tabIndex = target);
    }
  }

  void _openScanFlow() {
    context.read<ScanProvider>().reset();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // Peta indeks BottomNavigationBar (5 item, "Pindai" di tengah bukan
    // halaman) ke indeks _pages (4 halaman).
    const navToPage = {0: 0, 1: 1, 3: 2, 4: 3};
    final currentNavIndex = navToPage.entries
        .firstWhere((e) => e.value == _tabIndex, orElse: () => const MapEntry(0, 0))
        .key;

    return Scaffold(
      body: IndexedStack(index: _tabIndex, children: _pages),
      floatingActionButton: FloatingActionButton(
        onPressed: _openScanFlow,
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        height: 64,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(Icons.home_outlined, 'Beranda', 0, currentNavIndex, () => setState(() => _tabIndex = 0)),
            _navItem(Icons.schedule, 'Riwayat', 1, currentNavIndex, () => setState(() => _tabIndex = 1)),
            const SizedBox(width: 48), // ruang untuk FloatingActionButton
            _navItem(Icons.menu_book_outlined, 'Pustaka', 3, currentNavIndex, () => setState(() => _tabIndex = 2)),
            _navItem(Icons.person_outline, 'Profil', 4, currentNavIndex, () => setState(() => _tabIndex = 3)),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int navIndex, int currentNavIndex, VoidCallback onTap) {
    final active = navIndex == currentNavIndex;
    final color = active ? AppColors.primary : AppColors.textMuted;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
