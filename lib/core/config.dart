import 'package:flutter/foundation.dart';

/// Kesalahan konfigurasi alamat server.
class ConfigError implements Exception {
  ConfigError(this.message);
  final String message;
  @override
  String toString() => message;
}

const _localHosts = {'localhost', '127.0.0.1', '10.0.2.2'};

/// Build demo (`--dart-define=DEMO=true`): alamat server bisa diatur di layar masuk.
const demoBuild = bool.fromEnvironment('DEMO');

/// Build demo tanpa alamat server: semua data ada di HP, tidak perlu internet.
/// Beri `--dart-define=API_BASE_URL=...` untuk memakai server.
const offlineBuild = demoBuild && String.fromEnvironment('API_BASE_URL') == '';

/// Harus sama dengan `version` di pubspec.yaml (diuji di test/queue_test.dart).
const appVersion = '0.4.0+10';

/// Alamat jaringan rumah/kantor: 10.x.x.x, 172.16-31.x.x, 192.168.x.x.
bool isPrivateLan(String host) {
  final p = host.split('.').map(int.tryParse).toList();
  if (p.length != 4 || p.any((e) => e == null || e < 0 || e > 255)) return false;
  return p[0] == 10 || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) || (p[0] == 192 && p[1] == 168);
}

/// Memeriksa alamat server.
/// - https selalu boleh.
/// - Rilis biasa: hanya https.
/// - Debug: http hanya untuk mesin sendiri (localhost, 10.0.2.2).
/// - Build demo: http juga boleh ke alamat Wi-Fi lokal, tidak pernah ke internet.
Uri validateBaseUrl(String url, {required bool release, bool demo = false}) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) {
    throw ConfigError('Alamat server tidak sah. Contoh: http://192.168.1.10:4000/v1');
  }
  if (uri.scheme == 'https') return uri;
  if (uri.scheme == 'http') {
    if (_localHosts.contains(uri.host) && (!release || demo)) return uri;
    if (demo && isPrivateLan(uri.host)) return uri;
  }
  throw ConfigError(
    demo
        ? 'Alamat http hanya boleh untuk komputer di Wi-Fi yang sama (misalnya 192.168.x.x). Server di internet harus https.'
        : release
            ? 'Aplikasi rilis hanya boleh memakai alamat server https.'
            : 'Alamat http hanya boleh untuk localhost atau 10.0.2.2. Pakai https untuk server lain.',
  );
}

/// Merapikan ketikan pengguna: "192.168.1.10:4000" menjadi "http://192.168.1.10:4000/v1".
String normalizeServerInput(String input) {
  var t = input.trim();
  if (t.isEmpty) return t;
  if (!t.contains('://')) t = 'http://$t';
  final u = Uri.tryParse(t);
  if (u == null || u.host.isEmpty) return t;
  if (u.path.isEmpty || u.path == '/') return u.replace(path: '/v1').toString();
  return t.endsWith('/') ? t.substring(0, t.length - 1) : t;
}

/// Alamat bawaan saat debug. Emulator Android menjangkau komputer lewat 10.0.2.2.
String debugDefaultBaseUrl({required bool web, required TargetPlatform platform}) {
  if (!web && platform == TargetPlatform.android) return 'http://10.0.2.2:4000/v1';
  return 'http://localhost:4000/v1';
}

Uri resolveBaseUri({
  String env = const String.fromEnvironment('API_BASE_URL'),
  bool release = kReleaseMode,
  bool demo = demoBuild,
  bool web = kIsWeb,
  TargetPlatform? platform,
}) {
  if (env.isEmpty) {
    if (release && !demo) {
      throw ConfigError('Alamat server belum diisi. Bangun aplikasi dengan --dart-define=API_BASE_URL=https://...');
    }
    env = debugDefaultBaseUrl(web: web, platform: platform ?? defaultTargetPlatform);
  }
  return validateBaseUrl(env, release: release, demo: demo);
}
