import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../core/constants.dart';
import '../core/exceptions.dart';

/// Data gambar lintas platform. Bytes dapat dipakai di Flutter Web, Android, dan iOS.
class ProcessedImage {
  final Uint8List bytes;
  final String mimeType;
  final String fileName;

  const ProcessedImage({
    required this.bytes,
    required this.mimeType,
    required this.fileName,
  });

  /// Disimpan sebagai data URI agar foto tetap dapat ditampilkan dari riwayat lokal.
  String get dataUri => 'data:$mimeType;base64,${base64Encode(bytes)}';
}

class ImageService {
  final ImagePicker _picker = ImagePicker();
  static const _allowedExtensions = ['jpg', 'jpeg', 'png'];

  Future<XFile?> pickImage(ImageSource source) async {
    return _picker.pickImage(source: source, imageQuality: 90);
  }

  Future<ProcessedImage> validateAndCompress(XFile picked) async {
    final name = picked.name.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      throw const InvalidImageException('Berkas gambar tidak dapat dibaca.');
    }

    final detectedPng = bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final detectedJpeg = bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;

    if (!(detectedPng || detectedJpeg) && !_allowedExtensions.contains(ext)) {
      throw const InvalidImageException(
        'Format gambar tidak didukung. Gunakan JPG atau PNG.',
      );
    }

    img.Image? decoded;
    try {
      decoded = detectedPng
          ? img.decodePng(bytes)
          : (detectedJpeg ? img.decodeJpg(bytes) : img.decodeImage(bytes));
    } catch (_) {
      throw const InvalidImageException(
        'File bukan gambar yang valid. Gunakan JPG atau PNG.',
      );
    }

    if (decoded == null) {
      throw const InvalidImageException(
        'File bukan gambar yang valid. Gunakan JPG atau PNG.',
      );
    }

    final resized = decoded.width >= decoded.height
        ? img.copyResize(
            decoded,
            width: decoded.width > AppConfig.maxImageDimension
                ? AppConfig.maxImageDimension
                : decoded.width,
          )
        : img.copyResize(
            decoded,
            height: decoded.height > AppConfig.maxImageDimension
                ? AppConfig.maxImageDimension
                : decoded.height,
          );
    final jpg = Uint8List.fromList(img.encodeJpg(resized, quality: 80));
    return ProcessedImage(
      bytes: jpg,
      mimeType: 'image/jpeg',
      fileName: 'daunsehat_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
  }
}
