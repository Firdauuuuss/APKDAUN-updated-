import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';

/// Menampilkan foto daun dari [imagePath] bila tersedia, atau ikon
/// placeholder bila berkas tidak ada (misalnya data contoh/seed).
/// Dipakai berulang pada kartu Beranda, Riwayat, dan halaman Hasil.
class LeafPhoto extends StatelessWidget {
  final String? imagePath;
  final double size;
  final double borderRadius;

  const LeafPhoto({super.key, required this.imagePath, this.size = 56, this.borderRadius = 8});

  @override
  Widget build(BuildContext context) {
    Widget photo = Icon(Icons.eco, color: const Color(0xFF2E7D32), size: size * 0.5);
    if (imagePath != null && imagePath!.startsWith('data:image/')) {
      try {
        final comma = imagePath!.indexOf(',');
        final bytes = base64Decode(imagePath!.substring(comma + 1));
        photo = Image.memory(Uint8List.fromList(bytes), fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Icon(Icons.eco, color: const Color(0xFF2E7D32), size: size * 0.5));
      } catch (_) {
        // Gunakan ikon placeholder jika data gambar riwayat tidak valid.
      }
    } else if (imagePath != null && !kIsWeb) {
      final file = File(imagePath!);
      if (file.existsSync()) {
        photo = Image.file(file, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Icon(Icons.eco, color: const Color(0xFF2E7D32), size: size * 0.5));
      }
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(width: size, height: size, color: const Color(0xFFE3F1E1), child: photo),
    );
  }
}
