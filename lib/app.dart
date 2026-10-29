import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/history_provider.dart';
import 'providers/scan_provider.dart';
import 'routes.dart';
import 'ui/screens/auth/login_screen.dart';
import 'ui/screens/auth/register_screen.dart';
import 'ui/screens/main_shell.dart';
import 'ui/screens/splash_screen.dart';

/// Widget akar aplikasi. Menyediakan seluruh provider (lapisan logika)
/// kepada pohon widget, lalu mendefinisikan `MaterialApp` dengan rute
/// bernama sesuai `lib/routes.dart`.
///
/// Pemisahan tanggung jawab yang diterapkan pada proyek ini:
/// - `ui/`       -> antarmuka (widget, hanya membaca/memanggil provider)
/// - `providers/`-> logika aplikasi (ChangeNotifier, state, aturan alur)
/// - `data/`     -> pengelolaan data (repository: lokal/SharedPreferences)
/// - `services/` -> layanan eksternal (ML API, kamera/galeri, autentikasi)
class DaunSehatApp extends StatelessWidget {
  const DaunSehatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ScanProvider()),
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ],
      child: MaterialApp(
        title: 'DaunSehat',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        initialRoute: Routes.splash,
        routes: {
          Routes.splash: (_) => const SplashScreen(),
          Routes.login: (_) => const LoginScreen(),
          Routes.register: (_) => const RegisterScreen(),
          Routes.main: (_) => const MainShell(),
        },
      ),
    );
  }
}
