import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import 'low_confidence_screen.dart';
import 'result_screen.dart';
import 'scan_screen.dart';

/// Halaman Penanganan Galat Jaringan & Validasi Server (F-10, NF-06, E-02):
/// menangani kegagalan koneksi (TC-21), galat server 5xx (TC-22), batas waktu
/// habis / timeout (TC-23), serta penolakan foto bukan daun atau tanaman
/// tidak cocok (E-02).
class NetworkErrorScreen extends StatelessWidget {
  const NetworkErrorScreen({super.key});

  Future<void> _retry(BuildContext context) async {
    final userId = context.read<AuthProvider>().currentUser!.id;
    final provider = context.read<ScanProvider>();
    await provider.retrySubmit(userId: userId);

    if (!context.mounted) return;
    switch (provider.step) {
      case ScanStep.success:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ResultScreen()),
        );
        break;
      case ScanStep.lowConfidence:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LowConfidenceScreen()),
        );
        break;
      default:
        break;
    }
  }

  void _retakeFromScan(BuildContext context) {
    context.read<ScanProvider>().reset();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ScanScreen()),
      (route) => route.isFirst,
    );
  }

  IconData _resolveIcon(ScanErrorKind? kind) {
    switch (kind) {
      case ScanErrorKind.timeout:
        return Icons.timer_off_outlined;
      case ScanErrorKind.serverError:
        return Icons.cloud_off;
      case ScanErrorKind.rejectedImage:
        return Icons.hide_image_outlined;
      case ScanErrorKind.offline:
      case ScanErrorKind.unknown:
      case null:
        return Icons.wifi_off;
    }
  }

  String _resolveTitle(ScanProvider provider) {
    switch (provider.errorKind) {
      case ScanErrorKind.timeout:
        return 'Permintaan melebihi batas waktu';
      case ScanErrorKind.serverError:
        return 'Server sedang bermasalah';
      case ScanErrorKind.rejectedImage:
        if (provider.errorCode == 'PLANT_MISMATCH') {
          return 'Tanaman tidak sesuai';
        }
        return 'Foto tidak dapat dianalisis';
      case ScanErrorKind.offline:
        return 'Tidak ada koneksi internet';
      case ScanErrorKind.unknown:
      case null:
        return 'Gagal memproses permintaan';
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();
    final isRejected = provider.errorKind == ScanErrorKind.rejectedImage;

    return Scaffold(
      appBar: AppBar(
        title: Text(isRejected ? 'Validasi Foto' : 'Galat Jaringan'),
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 70),
            Container(
              width: 110,
              height: 110,
              decoration: const BoxDecoration(
                color: AppColors.errorBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _resolveIcon(provider.errorKind),
                color: AppColors.error,
                size: 56,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _resolveTitle(provider),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ??
                  'Foto belum dapat dikirim. Periksa sinyal Anda, lalu coba lagi.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14.5),
            ),
            const Spacer(),
            if (isRejected)
              PrimaryButton(
                label: 'Foto Ulang / Pilih Tanaman',
                icon: Icons.camera_alt,
                onPressed: () => _retakeFromScan(context),
              )
            else
              PrimaryButton(
                label: 'Coba Lagi',
                onPressed: () => _retry(context),
              ),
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
