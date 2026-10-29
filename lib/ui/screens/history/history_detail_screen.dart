import 'package:flutter/material.dart';

import '../../../core/constants.dart';
import '../../../providers/history_provider.dart';
import '../../widgets/confidence_bar.dart';
import '../../widgets/leaf_photo.dart';

/// Menampilkan kembali satu hasil deteksi yang diambil dari Riwayat
/// (bukan dari ML API) - memakai tata letak yang sama dengan halaman
/// Hasil Deteksi agar konsisten bagi pengguna.
class HistoryDetailScreen extends StatelessWidget {
  final HistoryItem item;

  const HistoryDetailScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final disease = item.disease;
    final d = item.detection;

    return Scaffold(
      appBar: AppBar(title: const Text('Hasil Deteksi')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LeafPhoto(imagePath: d.imagePath, size: 84, borderRadius: 10),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(disease?.name ?? 'Tidak diketahui',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('Tanaman: ${item.plant?.name ?? '-'}',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 14)),
                      Text(
                        '${d.createdAt.day}/${d.createdAt.month}/${d.createdAt.year}',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ConfidenceBar(confidence: d.confidence),
            const SizedBox(height: 16),
            const Text('Penjelasan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 4),
            Text(disease?.description ?? '-', style: const TextStyle(fontSize: 14)),
            if (disease != null && !disease.isHealthy) ...[
              const SizedBox(height: 14),
              const Text('Rekomendasi Penanganan',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              Text(disease.treatment, style: const TextStyle(fontSize: 14, height: 1.4)),
            ],
          ],
        ),
      ),
    );
  }
}
