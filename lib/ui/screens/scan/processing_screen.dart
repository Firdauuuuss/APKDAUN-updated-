import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/leaf_photo.dart';
import 'low_confidence_screen.dart';
import 'network_error_screen.dart';
import 'result_screen.dart';

/// Halaman Memproses (F-06, F-10): mengirim foto ke ML API sambil
/// menampilkan indikator proses, lalu mengarahkan ke halaman yang
/// sesuai berdasarkan hasilnya.
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key});

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final userId = context.read<AuthProvider>().currentUser!.id;
    final provider = context.read<ScanProvider>();
    await provider.submit(userId: userId);

    if (!mounted) return;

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
      case ScanStep.networkError:
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const NetworkErrorScreen()),
        );
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('Memproses'), automaticallyImplyLeading: false),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 90),
              LeafPhoto(imagePath: provider.compressedImage?.dataUri, size: 120, borderRadius: 12),
              const SizedBox(height: 20),
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 16),
              const Text('Menganalisis daun…', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text(
                'Mohon tunggu, biasanya kurang dari 5 detik',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted),
              ),
              const Spacer(),
              SecondaryButton(
                label: 'Batal',
                onPressed: () {
                  context.read<ScanProvider>().reset();
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
