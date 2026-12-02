import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import 'processing_screen.dart';

/// Halaman Pratinjau Foto (F-04): memastikan foto layak sebelum dikirim
/// ke ML API.
class PreviewScreen extends StatelessWidget {
  const PreviewScreen({super.key});

  String _formatSize(int? bytes) {
    if (bytes == null) return '-';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();
    final image = provider.compressedImage;

    return Scaffold(
      appBar: AppBar(title: const Text('Pratinjau Foto')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(
                aspectRatio: 1,
                child: image != null
                    ? Image.memory(image.bytes, fit: BoxFit.cover)
                    : Container(color: AppColors.primaryLight),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Pastikan daun terlihat jelas dan tidak buram.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tanaman: ${provider.selectedPlant?.name ?? 'Deteksi Otomatis'}',
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    Text(
                      '${_formatSize(provider.compressedSizeBytes)} (dikompresi)',
                      style: const TextStyle(fontSize: 14, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Kirim untuk Dideteksi',
              onPressed: () {
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const ProcessingScreen()));
              },
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Ulangi Foto',
              onPressed: () {
                context.read<ScanProvider>().retakePhoto();
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}
