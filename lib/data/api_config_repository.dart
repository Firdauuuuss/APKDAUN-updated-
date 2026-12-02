import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';

/// Menyimpan alamat dasar ML API secara lokal agar penguji dapat mengarahkan
/// aplikasi ke server lokal/LAN/cloud pada perangkat Android fisik (uji
/// kompatibilitas multi-perangkat & UAT) tanpa perlu mem-build ulang APK.
class ApiConfigRepository {
  static const _kMlBaseUrl = 'ml_api_base_url';

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString(_kMlBaseUrl)?.trim();
    if (custom != null && custom.isNotEmpty) {
      return custom.endsWith('/') ? custom.substring(0, custom.length - 1) : custom;
    }
    return AppConfig.mlApiBaseUrl;
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final cleaned = url.trim();
    if (cleaned.isEmpty) {
      await prefs.remove(_kMlBaseUrl);
    } else {
      final normalized =
          cleaned.endsWith('/') ? cleaned.substring(0, cleaned.length - 1) : cleaned;
      await prefs.setString(_kMlBaseUrl, normalized);
    }
  }

  Future<void> resetToDefault() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kMlBaseUrl);
  }
}
