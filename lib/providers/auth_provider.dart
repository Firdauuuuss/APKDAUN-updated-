import 'package:flutter/foundation.dart';

import '../core/exceptions.dart';
import '../data/session_repository.dart';
import '../models/app_user.dart';
import '../services/auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Lapisan logika (bukan UI, bukan penyimpanan langsung) untuk
/// autentikasi: memeriksa sesi tersimpan saat aplikasi dibuka, serta
/// menjalankan proses login/registrasi/logout dan memberi tahu UI
/// melalui [ChangeNotifier] saat status berubah (F-01).
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;
  final SessionRepository _sessionRepository;

  AuthProvider({AuthService? authService, SessionRepository? sessionRepository})
      : _authService = authService ?? AuthService(),
        _sessionRepository = sessionRepository ?? SessionRepository();

  AuthStatus status = AuthStatus.unknown;
  AppUser? currentUser;
  String? errorMessage;
  bool isLoading = false;

  /// Dipanggil sekali saat Splash Screen aktif untuk memeriksa apakah
  /// sesi (token) sebelumnya masih tersimpan (diagram alur "Sesi (token)
  /// masih valid?", Laporan Tahap 2 Gambar 1).
  Future<void> restoreSession() async {
    final token = await _sessionRepository.getToken();
    final user = await _sessionRepository.getUser();
    if (token != null && user != null) {
      currentUser = user;
      status = AuthStatus.authenticated;
    } else {
      status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<bool> login({required String email, required String password}) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final user = await _authService.login(email: email, password: password);
      final token = _authService.generateToken(user);
      await _sessionRepository.saveSession(token: token, user: user);
      currentUser = user;
      status = AuthStatus.authenticated;
      return true;
    } on AuthException catch (e) {
      errorMessage = e.message;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final user = await _authService.register(name: name, email: email, password: password);
      final token = _authService.generateToken(user);
      await _sessionRepository.saveSession(token: token, user: user);
      currentUser = user;
      status = AuthStatus.authenticated;
      return true;
    } on AuthException catch (e) {
      errorMessage = e.message;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _sessionRepository.clear();
    currentUser = null;
    status = AuthStatus.unauthenticated;
    notifyListeners();
  }
}
