import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/shell_navigation.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/history_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/leaf_photo.dart';
import '../history/history_detail_screen.dart';
import '../scan/scan_screen.dart';

/// Halaman Beranda (halaman utama): pintu masuk cepat ke pemeriksaan
/// daun dan ringkasan deteksi terakhir, sesuai rancangan Laporan
/// Tahap 2 bagian 7.1.
class BerandaScreen extends StatefulWidget {
  const BerandaScreen({super.key});

  @override
  State<BerandaScreen> createState() => _BerandaScreenState();
}

class _BerandaScreenState extends State<BerandaScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHistory());
  }

  Future<void> _loadHistory() async {
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId != null) {
      await context.read<HistoryProvider>().load(userId);
    }
  }

  void _startScan() {
    context.read<ScanProvider>().reset();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final history = context.watch<HistoryProvider>();
    final recent = history.items.take(2).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('DaunSehat')),
      body: RefreshIndicator(
        onRefresh: _loadHistory,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Halo, ${auth.currentUser?.name ?? 'Pengguna'}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text('Sudah cek tanamanmu hari ini?', style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5E8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.camera_alt, color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 10),
                  const Text('Periksa Daun', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const Text(
                    'Foto daun untuk mengetahui penyakitnya',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  PrimaryButton(label: 'Mulai Periksa', onPressed: _startScan),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Deteksi Terakhir',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                TextButton(
                  onPressed: () => ShellNavigation.goTo(ShellNavigation.tabRiwayat),
                  child: const Text('Lihat semua',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (history.isLoading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Belum ada deteksi. Yuk periksa daun pertamamu!',
                    style: TextStyle(color: AppColors.textMuted)),
              )
            else
              ...recent.map((item) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: LeafPhoto(imagePath: item.detection.imagePath),
                      title: Text(item.disease?.name ?? 'Tidak diketahui',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${item.plant?.name ?? '-'} • '
                          '${item.detection.createdAt.day}/${item.detection.createdAt.month}/${item.detection.createdAt.year}'),
                      trailing: Chip(label: Text('${(item.detection.confidence * 100).toStringAsFixed(0)}%')),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => HistoryDetailScreen(item: item)),
                      ),
                    ),
                  )),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tips foto: daun memenuhi bingkai, cahaya cukup, latar tidak ramai.',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
