import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import 'low_confidence_screen.dart';
import 'result_screen.dart';

/// Halaman Galat Jaringan (F-10, NF-06): menangani kegagalan koneksi,
/// batas waktu, atau galat server saat mengirim foto ke ML API.
class NetworkErrorScreen extends StatelessWidget {
  const NetworkErrorScreen({super.key});

  Future<void> _retry(BuildContext context) async {
    final userId = context.read<AuthProvider>().currentUser!.id;
    final provider = context.read<ScanProvider>();
    await provider.retrySubmit(userId: userId);

    if (!context.mounted) return;
    switch (provider.step) {
      case ScanStep.success:
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ResultScreen()));
        break;
      case ScanStep.lowConfidence:
        Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const LowConfidenceScreen()));
        break;
      default:
        // Tetap di halaman ini (masih error) - provider.errorMessage sudah diperbarui.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Galat Jaringan'), automaticallyImplyLeading: false),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 80),
            Container(
              width: 110,
              height: 110,
              decoration: const BoxDecoration(color: AppColors.errorBg, shape: BoxShape.circle),
              child: const Icon(Icons.wifi_off, color: AppColors.error, size: 56),
            ),
            const SizedBox(height: 18),
            const Text(
              'Tidak ada koneksi internet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ?? 'Foto belum dapat dikirim. Periksa sinyal Anda, lalu coba lagi.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const Spacer(),
            PrimaryButton(label: 'Coba Lagi', onPressed: () => _retry(context)),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Kembali ke Beranda',
              onPressed: () {
                context.read<ScanProvider>().reset();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
            const SizedBox(height: 14),
            const Text(
              'Riwayat lama tetap dapat dibuka tanpa internet.',
              style: TextStyle(fontSize: 14, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
