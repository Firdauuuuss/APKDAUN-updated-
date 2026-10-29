import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/history_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import '../scan/scan_screen.dart';
import '../../widgets/leaf_photo.dart';
import 'history_detail_screen.dart';

/// Halaman Riwayat Deteksi (F-11, UC-08, UC-09): menampilkan daftar
/// deteksi yang pernah dilakukan dan memungkinkan penghapusan item.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId != null) await context.read<HistoryProvider>().load(userId);
  }

  @override
  Widget build(BuildContext context) {
    final history = context.watch<HistoryProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Deteksi')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: history.isLoading
            ? const Center(child: CircularProgressIndicator())
            : history.items.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 120),
                      const Icon(Icons.history, size: 56, color: AppColors.textMuted),
                      const SizedBox(height: 12),
                      const Center(
                        child: Text('Belum ada riwayat deteksi.', style: TextStyle(color: AppColors.textMuted)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
                        child: PrimaryButton(
                          label: 'Periksa Daun',
                          icon: Icons.camera_alt,
                          onPressed: () {
                            context.read<ScanProvider>().reset();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ScanScreen()),
                            );
                          },
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: history.items.length,
                    itemBuilder: (context, index) {
                      final item = history.items[index];
                      final d = item.detection;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: LeafPhoto(imagePath: d.imagePath),
                          title: Text(item.disease?.name ?? 'Tidak diketahui',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${item.plant?.name ?? '-'} • ${d.createdAt.day}/${d.createdAt.month}/${d.createdAt.year}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Chip(label: Text('${(d.confidence * 100).toStringAsFixed(0)}%')),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AppColors.textMuted),
                                onPressed: () async {
                                  final userId = context.read<AuthProvider>().currentUser!.id;
                                  await context.read<HistoryProvider>().delete(d.id, userId);
                                },
                              ),
                            ],
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => HistoryDetailScreen(item: item)),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
