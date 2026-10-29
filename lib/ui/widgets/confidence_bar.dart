import 'package:flutter/material.dart';

import '../../core/constants.dart';

/// Bilah visual tingkat keyakinan hasil deteksi, dipakai pada halaman
/// Hasil Deteksi dan Keyakinan Rendah.
class ConfidenceBar extends StatelessWidget {
  final double confidence; // 0.0 - 1.0

  const ConfidenceBar({super.key, required this.confidence});

  @override
  Widget build(BuildContext context) {
    final pct = (confidence * 100).toStringAsFixed(0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tingkat keyakinan $pct%', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: confidence.clamp(0, 1),
            minHeight: 12,
            backgroundColor: const Color(0xFFE3EBE3),
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
          ),
        ),
      ],
    );
  }
}
