import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';

enum SessionState { loading, signedOut, signedIn }

/// Siapa yang sedang masuk. Dipulihkan dari penyimpanan aman tanpa menunggu jaringan.
class Session extends ChangeNotifier {
  Session(this.api) {
    api.onSessionExpired = _expired;
  }

  final ApiClient api;
  SessionState state = SessionState.loading;
  User? user;

  /// Pesan untuk layar masuk, misalnya setelah sesi habis.
  String? notice;

  /// Tidak pernah menunggu jaringan: data pengguna terakhir dipakai dulu,
  /// lalu diperbarui di belakang.
  Future<void> restore() async {
    final t = await api.loadTokens();
    if (t == null || t.userId.isEmpty) {
      state = SessionState.signedOut;
    } else {
      user = User(t.userJson);
      state = SessionState.signedIn;
      _refreshProfile();
    }
    notifyListeners();
  }

  /// Ambil ulang data akun (misalnya setelah verifikasi diajukan).
  Future<void> refreshProfile() => _refreshProfile();

  Future<void> _refreshProfile() async {
    try {
      final me = await api.get('/me');
      final t = api.tokens;
      if (me is Map && t != null && '${me['id']}' == t.userId) {
        final j = Map<String, dynamic>.from(me);
        await api.setTokens(Tokens(access: t.access, refresh: t.refresh, userJson: j));
        user = User(j);
        notifyListeners();
      }
    } on ApiException {
      // Tanpa sinyal: tetap pakai data terakhir.
    }
  }

  Future<void> login(String email, String password) =>
      _enter('/auth/login', {'email': email.trim(), 'password': password}, auth: false);

  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) =>
      _enter(
          '/auth/register',
          {'name': name.trim(), 'email': email.trim(), 'phone': phone.trim(), 'password': password, 'role': role},
          auth: false);

  /// Akun demo: pindah ke pengguna demo dengan peran lain. Token ditukar,
  /// jadi antrean laporan ikut berpindah ke akun peran itu.
  Future<void> switchDemoRole(String role) => _enter('/demo/switch-role', {'role': role}, auth: true);

  Future<void> _enter(String path, Map<String, dynamic> body, {required bool auth}) async {
    final data = await api.post(path, body: body, auth: auth);
    if (data is! Map || data['user'] is! Map || data['accessToken'] is! String || data['refreshToken'] is! String) {
      throw ApiException(502, 'BAD_RESPONSE', 'Jawaban server tidak dikenali. Coba lagi.');
    }
    final j = Map<String, dynamic>.from(data['user']);
    await api.setTokens(Tokens(access: data['accessToken'], refresh: data['refreshToken'], userJson: j));
    user = User(j);
    notice = null;
    state = SessionState.signedIn;
    notifyListeners();
  }

  Future<void> logout() async {
    final t = api.tokens;
    await api.clearTokens();
    user = null;
    state = SessionState.signedOut;
    notifyListeners();
    if (t != null) {
      try {
        await api.post('/auth/logout', body: {'refreshToken': t.refresh}, auth: false);
      } on ApiException {
        // Keluar tetap berlaku di perangkat ini walau server tidak terjangkau.
      }
    }
  }

  void _expired() {
    user = null;
    notice = 'Sesi Anda habis. Masuk lagi untuk melanjutkan. Laporan yang belum terkirim tetap aman di HP ini.';
    state = SessionState.signedOut;
    notifyListeners();
  }
}
