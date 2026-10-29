import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/scan_provider.dart';
import '../../widgets/app_buttons.dart';
import 'preview_screen.dart';

/// Halaman "Periksa Daun" (F-02, F-03, F-05): memilih jenis tanaman
/// (opsional) lalu mengambil foto dari kamera atau galeri.
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  Future<void> _pick(BuildContext context, ImageSource source) async {
    final provider = context.read<ScanProvider>();
    await provider.pickImage(source);

    if (!context.mounted) return;

    if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(provider.errorMessage!)));
      return;
    }
    if (provider.step == ScanStep.preview) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PreviewScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScanProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Periksa Daun')),
      body: provider.isBusy
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. Pilih jenis tanaman (opsional)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: provider.plants.map((plant) {
                      final selected = provider.selectedPlant?.id == plant.id;
                      return ChoiceChip(
                        label: Text(plant.name),
                        selected: selected,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) => context
                            .read<ScanProvider>()
                            .selectPlant(selected ? null : plant),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    '2. Ambil foto daun',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Panduan foto', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        _GuideLine('Daun memenuhi bingkai'),
                        _GuideLine('Cahaya cukup, tidak buram'),
                        _GuideLine('Latar tidak ramai'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    label: 'Buka Kamera',
                    icon: Icons.camera_alt,
                    onPressed: () => _pick(context, ImageSource.camera),
                  ),
                  const SizedBox(height: 10),
                  SecondaryButton(
                    label: 'Pilih dari Galeri',
                    icon: Icons.image_outlined,
                    onPressed: () => _pick(context, ImageSource.gallery),
                  ),
                  const SizedBox(height: 14),
                  const Center(
                    child: Text('Format gambar: JPG atau PNG',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                  ),
                ],
              ),
            ),
    );
  }
}

class _GuideLine extends StatelessWidget {
  final String text;
  const _GuideLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}
