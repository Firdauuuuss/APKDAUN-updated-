import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../data/api_config_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/history_provider.dart';
import '../../../routes.dart';
import '../../../services/ml_api_service.dart';
import '../../widgets/app_buttons.dart';

/// Halaman Profil (F-13, UC-11, UC-12): menampilkan data akun, pengaturan
/// alamat server REST ML (memudahkan pengujian lintas perangkat Android fisik),
/// dan aksi keluar (logout).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _apiConfig = ApiConfigRepository();
  String _currentApiUrl = AppConfig.mlApiBaseUrl;

  @override
  void initState() {
    super.initState();
    _loadApiUrl();
  }

  Future<void> _loadApiUrl() async {
    final url = await _apiConfig.getBaseUrl();
    if (mounted) {
      setState(() => _currentApiUrl = url);
    }
  }

  Future<void> _logout(BuildContext context) async {
    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(Routes.login, (route) => false);
  }

  Future<void> _showServerConfigDialog(BuildContext context) async {
    final controller = TextEditingController(text: _currentApiUrl);
    String? healthMessage;
    bool checking = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Pengaturan Server ML'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Masukkan alamat server REST ML (/api/v1/predict).\n'
                    '• Lokal/Web: http://127.0.0.1:8000\n'
                    '• Emulator Android: http://10.0.2.2:8000\n'
                    '• HP Fisik (Wi-Fi): http://<IP-Laptop>:8000',
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      labelText: 'Base URL Server ML',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (healthMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      healthMessage!,
                      style: TextStyle(
                        fontSize: 13,
                        color: healthMessage!.startsWith('Terhubung')
                            ? AppColors.primary
                            : AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: checking
                      ? null
                      : () async {
                          setDialogState(() {
                            checking = true;
                            healthMessage = 'Memeriksa koneksi...';
                          });
                          try {
                            final svc = RestMlApiService(
                              baseUrl: controller.text.trim(),
                            );
                            final health = await svc.checkHealth();
                            setDialogState(() {
                              checking = false;
                              healthMessage =
                                  'Terhubung! Model: ${health['model_version']}';
                            });
                          } catch (e) {
                            setDialogState(() {
                              checking = false;
                              healthMessage = 'Gagal: $e';
                            });
                          }
                        },
                  child: const Text('Tes Koneksi'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    await _apiConfig.setBaseUrl(controller.text);
                    await _loadApiUrl();
                    if (dialogCtx.mounted) {
                      Navigator.of(dialogCtx).pop();
                    }
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final history = context.watch<HistoryProvider>();
    final user = auth.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 6),
          Center(
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 44,
                  backgroundColor: AppColors.primaryLight,
                  child: Icon(Icons.person, color: AppColors.primary, size: 44),
                ),
                const SizedBox(height: 10),
                Text(
                  user?.name ?? '-',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  user?.email ?? '-',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _kv('Nama', user?.name ?? '-'),
                  const Divider(height: 18),
                  _kv('Email', user?.email ?? '-'),
                  const Divider(height: 18),
                  _kv('Deteksi tersimpan', '${history.items.length}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.dns_outlined, color: AppColors.primary),
              title: const Text('Pengaturan Server ML'),
              subtitle: Text(
                _currentApiUrl,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showServerConfigDialog(context),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              title: const Text('Tentang aplikasi & penafian'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Tentang DaunSehat'),
                  content: const Text(
                    'DaunSehat membantu mendeteksi penyakit daun tanaman secara awal '
                    'melalui foto menggunakan REST Machine Learning API. Hasil deteksi '
                    'bersifat bantuan awal, bukan diagnosis ahli - untuk kasus serius, '
                    'konsultasikan dengan penyuluh pertanian.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SecondaryButton(
            label: 'Keluar',
            icon: Icons.logout,
            onPressed: () => _logout(context),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }
}
