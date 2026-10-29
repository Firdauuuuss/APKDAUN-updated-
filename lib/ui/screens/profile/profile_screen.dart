import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/history_provider.dart';
import '../../../routes.dart';
import '../../widgets/app_buttons.dart';

/// Halaman Profil (F-13, UC-11, UC-12): menampilkan data akun dan
/// menyediakan aksi keluar (logout).
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(Routes.login, (route) => false);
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
                Text(user?.name ?? '-', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Text(user?.email ?? '-', style: const TextStyle(color: AppColors.textMuted)),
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
              title: const Text('Tentang aplikasi & penafian'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Tentang DaunSehat'),
                  content: const Text(
                    'DaunSehat membantu mendeteksi penyakit daun tanaman secara awal '
                    'melalui foto. Hasil deteksi bersifat bantuan awal, bukan diagnosis '
                    'ahli - untuk kasus serius, konsultasikan dengan penyuluh pertanian.',
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup')),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SecondaryButton(label: 'Keluar', icon: Icons.logout, onPressed: () => _logout(context)),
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
