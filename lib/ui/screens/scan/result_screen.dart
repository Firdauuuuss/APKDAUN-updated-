import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/shell_navigation.dart';
import '../../../data/disease_repository.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/confidence_bar.dart';
import '../../widgets/leaf_photo.dart';
import 'scan_screen.dart';

/// Halaman Hasil Deteksi (F-07, F-08): menampilkan diagnosis, tingkat
/// keyakinan, latensi respons, penjelasan, rekomendasi penanganan, dan penafian.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();
    final disease = provider.resultDisease;
    final confidence = provider.resultConfidence ?? 0;
    final detectedPlantName = provider.selectedPlant?.name ??
        DiseaseRepository().findPlantById(disease?.plantId)?.name ??
        '-';
    final latencyMs = provider.lastEndToEndMs ?? provider.lastDetection?.latencyMs;
    final modelVersion = provider.lastDetection?.modelVersion;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Deteksi'),
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LeafPhoto(
                  imagePath: provider.compressedImage?.dataUri,
                  size: 84,
                  borderRadius: 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: disease?.isHealthy == true
                              ? AppColors.primaryLight
                              : AppColors.errorBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          disease?.isHealthy == true ? 'Sehat' : 'Terdeteksi',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: disease?.isHealthy == true
                                ? AppColors.primary
                                : AppColors.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        disease?.name ?? 'Tidak diketahui',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Tanaman: $detectedPlantName',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                        ),
                      ),
                      if (latencyMs != null)
                        Text(
                          'Waktu deteksi: ${latencyMs.toStringAsFixed(0)} ms'
                          '${modelVersion != null ? ' • $modelVersion' : ''}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ConfidenceBar(confidence: confidence),
            const SizedBox(height: 16),
            const Text(
              'Penjelasan',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              disease?.description ?? '-',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 14),
            if (disease != null && !disease.isHealthy) ...[
              const Text(
                'Rekomendasi Penanganan',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 4),
              Text(
                disease.treatment,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 14),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Hasil ini bantuan awal, bukan diagnosis ahli. Kasus serius: '
                      'konsultasikan dengan penyuluh.',
                      style: TextStyle(fontSize: 14.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Hasil tersimpan otomatis di Riwayat.',
              style: TextStyle(fontSize: 14, color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: 'Periksa Lagi',
                    onPressed: () {
                      context.read<ScanProvider>().reset();
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const ScanScreen()),
                        (route) => route.isFirst,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SecondaryButton(
                    label: 'Riwayat',
                    onPressed: () {
                      context.read<ScanProvider>().reset();
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      ShellNavigation.goTo(ShellNavigation.tabRiwayat);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
