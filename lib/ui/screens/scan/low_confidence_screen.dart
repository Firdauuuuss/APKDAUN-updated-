import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/leaf_photo.dart';
import 'result_screen.dart';
import 'scan_screen.dart';

/// Halaman Keyakinan Rendah (F-09): mencegah hasil deteksi yang lemah
/// dianggap sebagai diagnosis pasti.
class LowConfidenceScreen extends StatelessWidget {
  const LowConfidenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();
    final pct = ((provider.resultConfidence ?? 0) * 100).toStringAsFixed(0);

    return Scaffold(
      appBar: AppBar(title: const Text('Hasil Deteksi'), automaticallyImplyLeading: false),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Center(
              child: LeafPhoto(imagePath: provider.compressedImage?.dataUri, size: 160, borderRadius: 12),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                border: Border.all(color: AppColors.warningBorder, width: 1.4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 26),
                      const SizedBox(width: 8),
                      Text('Keyakinan rendah ($pct%)',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Hasil belum dapat dipercaya. Foto kurang jelas. Coba foto ulang '
                    'dengan cahaya cukup, daun memenuhi bingkai, dan latar tidak ramai.',
                    style: TextStyle(fontSize: 14.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            PrimaryButton(
              label: 'Foto Ulang',
              icon: Icons.camera_alt,
              onPressed: () {
                context.read<ScanProvider>().reset();
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const ScanScreen()),
                  (route) => route.isFirst,
                );
              },
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Tetap Lihat Hasil',
              onPressed: () async {
                final userId = context.read<AuthProvider>().currentUser!.id;
                await context.read<ScanProvider>().acceptLowConfidenceResult(userId: userId);
                if (!context.mounted) return;
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const ResultScreen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
